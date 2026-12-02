const crypto = require('crypto');
const { GeofenceEngine } = require('./geofenceEngine.cjs');

function transitionIdentity({ source, sourceDeviceId, vehicleId, geofenceId, eventType, sourceEventId }) {
  return crypto.createHash('sha256')
    .update([source, sourceDeviceId, vehicleId, geofenceId, eventType, sourceEventId].join('\u0000'))
    .digest('hex');
}

class DurableGeofenceProcessor {
  constructor({ engine = new GeofenceEngine(), persistObservation, loadActiveIncidents = null } = {}) {
    if (typeof persistObservation !== 'function') throw new Error('A privileged observation persistence transport is required.');
    this.engine = engine;
    this.persistObservation = persistObservation;
    this.loadActiveIncidents = loadActiveIncidents || persistObservation.loadActiveIncidents || null;
    this.hydrationPromise = null;
    this.pendingPersistence = new Map();
  }

  async process({ observation, geofences = [] } = {}) {
    if (!observation || !observation.vehicleId || !observation.sourceEventId) throw new Error('A trusted normalized observation is required.');
    if (observation.simulation === true || observation.provider === 'simulation') throw new Error('Simulation observations cannot be persisted.');
    if (!['tracker', 'mobile_fallback'].includes(observation.provider)) throw new Error('The observation source is not eligible for durable processing.');
    if (!Array.isArray(geofences)) throw new Error('Vehicle geofence assignments are invalid.');
    if (geofences.some(fence => String(fence.vehicleId || '') !== String(observation.vehicleId))) {
      throw new Error('A geofence assignment does not match the trusted vehicle.');
    }
    if (this.loadActiveIncidents) {
      this.hydrationPromise ||= Promise.resolve().then(() => this.loadActiveIncidents());
      let activeIncidents;
      try { activeIncidents = await this.hydrationPromise; }
      catch { this.hydrationPromise = null; throw new Error('Persisted geofence incident recovery failed.'); }
      this.engine.hydrateActiveIncidents(activeIncidents);
      this.loadActiveIncidents = null;
    }
    const processingKey = [observation.provider, observation.sourceDeviceId, observation.vehicleId, observation.sourceEventId].join('\u0000');
    const pending = this.pendingPersistence.get(processingKey);
    if (pending) {
      try {
        const persistence = await this.persistObservation(pending.payload);
        this.pendingPersistence.delete(processingKey);
        return { engineResult: pending.engineResult, persistence };
      } catch {
        throw new Error('Geofence observation persistence failed.');
      }
    }

    const point = {
      latitude: observation.latitude,
      longitude: observation.longitude,
      timestamp: observation.observedAt,
      source: observation.provider,
      sourceEventId: observation.sourceEventId,
      accuracyMeters: observation.accuracyMeters,
      speedKmh: observation.speedKmh,
      heading: observation.heading,
    };
    const engineResult = this.engine.evaluateVehicle({ vehicleId: observation.vehicleId, geofences, point });
    const transitions = (engineResult.transitions || []).map(transition => ({
      ...transition,
      idempotencyKey: transitionIdentity({
        source: observation.provider,
        sourceDeviceId: observation.sourceDeviceId,
        vehicleId: observation.vehicleId,
        geofenceId: transition.geofenceId,
        eventType: transition.eventType,
        sourceEventId: transition.sourceEventId,
      }),
    }));

    let incident = null;
    if (['incident.created', 'incident.confirmed', 'vehicle.returned'].includes(engineResult.event)) {
      const action = engineResult.event === 'incident.created' ? 'create'
        : engineResult.event === 'incident.confirmed' ? 'confirm' : 'resolve';
      const sourceIncident = engineResult.incident;
      incident = {
        action,
        vehicleId: sourceIncident.vehicleId,
        geofenceId: sourceIncident.geofenceId,
        geofenceIds: sourceIncident.geofenceIds || [sourceIncident.geofenceId].filter(Boolean),
        violationType: sourceIncident.violationType,
        status: sourceIncident.status,
        occurredAt: sourceIncident.createdAt,
        coordinates: sourceIncident.coordinates,
        returnedAt: sourceIncident.returnedAt || null,
        returnCoordinates: sourceIncident.returnCoordinates || null,
        source: sourceIncident.source,
        provisional: sourceIncident.provisional === true,
      };
      if (action === 'create') incident.idempotencyKey = transitionIdentity({
        source: observation.provider,
        sourceDeviceId: observation.sourceDeviceId,
        vehicleId: observation.vehicleId,
        geofenceId: incident.geofenceId || 'permitted-union',
        eventType: incident.violationType,
        sourceEventId: observation.sourceEventId,
      });
    }
    if (!transitions.length && !incident) return { engineResult, persistence: null };

    const payload = {
      vehicleId: observation.vehicleId,
      source: observation.provider,
      sourceDeviceId: observation.sourceDeviceId,
      sourceEventId: observation.sourceEventId,
      observedAt: observation.observedAt,
      receivedAt: observation.receivedAt,
      latitude: observation.latitude,
      longitude: observation.longitude,
      speedKmh: observation.speedKmh,
      heading: observation.heading,
      accuracyMeters: observation.accuracyMeters,
      transitions,
      incident,
    };
    let persistence;
    try {
      persistence = await this.persistObservation(payload);
    } catch {
      this.pendingPersistence.set(processingKey, { payload, engineResult });
      throw new Error('Geofence observation persistence failed.');
    }
    return { engineResult, persistence };
  }
}

module.exports = { DurableGeofenceProcessor, transitionIdentity };
