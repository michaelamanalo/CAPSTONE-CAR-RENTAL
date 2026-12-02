const { GeofenceEngine, validateGeofence } = require('./geofenceEngine.cjs');
const { NotificationDispatcher } = require('./notificationDispatcher.cjs');

const DEMO_GEOFENCE = {
  id: 'demo-service-area', name: 'Demo permitted service area', kind: 'permitted', type: 'polygon', active: true,
  coordinates: [[[125.113, 8.143], [125.139, 8.143], [125.139, 8.169], [125.113, 8.169], [125.113, 8.143]]],
};
const DEMO_VEHICLE = { id: 'SGT-001', label: 'Demo Toyota Avanza', model: 'Toyota Avanza 1.5 G CVT', plate: 'KAF 2187', latitude: 8.15752, longitude: 125.12768 };

class GeofenceSimulator {
  constructor() {
    this.engine = new GeofenceEngine();
    this.dispatcher = new NotificationDispatcher();
    this.sequence = 0;
    this.vehicle = { ...DEMO_VEHICLE };
    this.assignments = { [DEMO_VEHICLE.id]: [{ ...DEMO_GEOFENCE }] };
    this.position = { latitude: DEMO_VEHICLE.latitude, longitude: DEMO_VEHICLE.longitude };
    this.events = [];
  }

  get selectedGeofences() { return (this.assignments[this.vehicle.id] || []).map(fence => ({ ...fence })); }

  state() {
    return { label: 'DEMO', geofence: this.selectedGeofences[0] || DEMO_GEOFENCE, geofences: this.selectedGeofences,
      assignments: Object.fromEntries(Object.entries(this.assignments).map(([id, fences]) => [id, fences.map(fence => ({ ...fence }))])),
      vehicle: { ...this.vehicle }, position: { ...this.position }, selectedVehicleId: this.vehicle.id,
      incidents: this.engine.incidents.map(item => ({ ...item })), notifications: this.dispatcher.queue.map(item => ({ ...item })),
      events: this.events.map(item => ({ ...item })), deliveries: [...this.dispatcher.webProvider.records, ...this.dispatcher.mobileProvider.records] };
  }

  configure({ vehicle, geofences }) {
    if (!vehicle || typeof vehicle.id !== 'string' || !vehicle.id || !Array.isArray(geofences)) throw new Error('A selected vehicle and its geofence list are required.');
    if (geofences.length > 20) throw new Error('A vehicle can have at most 20 demo geofences.');
    geofences.forEach((fence, index) => {
      const validation = validateGeofence(fence);
      if (!validation.valid) throw new Error(`Geofence ${index + 1}: ${validation.error}`);
    });
    this.vehicle = {
      id: vehicle.id, label: String(vehicle.label || vehicle.model || 'Demo vehicle').slice(0, 120),
      model: String(vehicle.model || vehicle.label || 'Demo vehicle').slice(0, 120), plate: String(vehicle.plate || 'DEMO').slice(0, 32),
      latitude: Number.isFinite(vehicle.latitude) && Math.abs(vehicle.latitude) <= 90 ? vehicle.latitude : 8.155,
      longitude: Number.isFinite(vehicle.longitude) && Math.abs(vehicle.longitude) <= 180 ? vehicle.longitude : 125.126,
    };
    this.assignments[this.vehicle.id] = geofences.map(fence => ({ ...fence, id: String(fence.id), name: String(fence.name).trim(), active: fence.active !== false }));
    this.position = { latitude: this.vehicle.latitude, longitude: this.vehicle.longitude };
    return this.state();
  }

  async notify(event, context) {
    this.events.push({ id: `demo-log-${++this.sequence}`, type: event.type, status: 'incident_event', incidentId: event.incident.id, at: new Date().toISOString(), demo: true });
    const before = this.dispatcher.queue.length;
    await this.dispatcher.dispatch(event, context);
    this.dispatcher.queue.slice(before).forEach(item => {
      this.events.push({ id: `demo-log-${++this.sequence}`, type: 'notification.queued', status: 'queued', notificationId: item.id, incidentId: item.incidentId, recipientId: item.recipientId, channel: item.channel, at: new Date().toISOString(), demo: true });
      this.events.push({ id: `demo-log-${++this.sequence}`, type: `notification.${item.status}`, status: item.status, notificationId: item.id, incidentId: item.incidentId, channel: item.channel, deliveryResult: item.status === 'sent' ? 'mock_accepted' : 'mock_failed', at: new Date().toISOString(), demo: true });
    });
  }

  async step(action, vehicleId = this.vehicle.id) {
    if (!['inside', 'exit', 'return', 'acknowledge', 'reset'].includes(action)) throw new Error('Unsupported simulation action.');
    if (String(vehicleId) !== String(this.vehicle.id)) throw new Error('Configure the selected vehicle before running its simulation.');
    if (action === 'reset') {
      this.engine = new GeofenceEngine(); this.dispatcher = new NotificationDispatcher(); this.sequence = 0; this.events = [];
      this.position = { latitude: this.vehicle.latitude, longitude: this.vehicle.longitude };
      return this.state();
    }
    if (action === 'acknowledge') {
      const active = this.engine.incidents.find(item => item.vehicleId === this.vehicle.id && item.status === 'active');
      if (!active) throw new Error('There is no active demo incident to acknowledge.');
      const incident = this.engine.acknowledge(active.id, { id: 'demo-staff-01', role: 'staff' });
      await this.notify({ id: `demo-event-${++this.sequence}`, type: 'incident.acknowledged', incident }, { staffRecipients: [{ id: 'demo-admin-01', role: 'admin' }, { id: 'demo-staff-01', role: 'staff' }] });
      return this.state();
    }
    const start = { latitude: this.vehicle.latitude, longitude: this.vehicle.longitude };
    const points = action === 'exit'
      ? [{ latitude: start.latitude, longitude: start.longitude + 0.05 }, { latitude: start.latitude + 0.002, longitude: start.longitude + 0.052 }]
      : [{ latitude: start.latitude, longitude: start.longitude }, { latitude: start.latitude + 0.0005, longitude: start.longitude + 0.0005 }];
    for (const coordinates of points) {
      const point = { ...coordinates, timestamp: new Date(Date.now() + this.sequence++ * 1000).toISOString(), source: 'simulation', demo: true };
      this.position = coordinates;
      const result = this.engine.evaluateVehicle({ vehicleId: this.vehicle.id, geofences: this.selectedGeofences, point, updateId: `demo-point-${this.sequence}` });
      if (result.event === 'incident.created') {
        const customerId = 'demo-customer-01';
        await this.notify({ id: `demo-event-${this.sequence}`, type: result.event, incident: result.incident }, {
          staffRecipients: [{ id: 'demo-admin-01', role: 'admin' }, { id: 'demo-staff-01', role: 'staff' }],
          booking: { status: 'Active', customerId }, customer: { id: customerId, role: 'customer', active: true }, vehicle: this.vehicle,
        });
      } else if (result.event === 'vehicle.returned') {
        await this.notify({ id: `demo-event-${this.sequence}`, type: 'vehicle.returned', incident: result.incident }, {
          staffRecipients: [{ id: 'demo-admin-01', role: 'admin' }, { id: 'demo-staff-01', role: 'staff' }],
        });
        this.events.push({ id: `demo-log-${++this.sequence}`, type: 'incident.resolved', status: 'resolved', incidentId: result.incident.id, at: result.incident.returnedAt, demo: true });
      }
    }
    return this.state();
  }
}

module.exports = { GeofenceSimulator, DEMO_GEOFENCE, DEMO_VEHICLE };
