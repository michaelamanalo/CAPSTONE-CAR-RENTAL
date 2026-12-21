const crypto = require('crypto');

function validPoint(point) {
  return Number.isFinite(point?.latitude) && Number.isFinite(point?.longitude)
    && Math.abs(point.latitude) <= 90 && Math.abs(point.longitude) <= 180;
}

function pointInRing(point, ring) {
  const [x, y] = [point.longitude, point.latitude];
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [xi, yi] = ring[i]; const [xj, yj] = ring[j];
    const cross = (x - xi) * (yj - yi) - (y - yi) * (xj - xi);
    if (Math.abs(cross) <= 1e-12 && x >= Math.min(xi, xj) - 1e-12 && x <= Math.max(xi, xj) + 1e-12
      && y >= Math.min(yi, yj) - 1e-12 && y <= Math.max(yi, yj) + 1e-12) return 'boundary';
    if (((yi > y) !== (yj > y)) && x < ((xj - xi) * (y - yi)) / ((yj - yi) || Number.EPSILON) + xi) inside = !inside;
  }
  return inside ? 'inside' : 'outside';
}

function polygonList(geofence) {
  if (geofence.type === 'MultiPolygon') return geofence.coordinates;
  if (geofence.type === 'Polygon' || geofence.type === 'polygon') return [geofence.coordinates];
  return null;
}

function distanceMeters(a, b) {
  const toRad = degrees => degrees * Math.PI / 180;
  const dLat = toRad(b.latitude - a.latitude);
  const dLng = toRad(b.longitude - a.longitude);
  const lat1 = toRad(a.latitude); const lat2 = toRad(b.latitude);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLng / 2) ** 2;
  return 6371000 * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
}

function distanceToSegmentMeters(point, start, end) {
  const radians = degrees => degrees * Math.PI / 180;
  const scaleX = 6371000 * Math.cos(radians(point.latitude));
  const scaleY = 6371000;
  const px = 0; const py = 0;
  const ax = (start[0] - point.longitude) * radians(1) * scaleX;
  const ay = (start[1] - point.latitude) * radians(1) * scaleY;
  const bx = (end[0] - point.longitude) * radians(1) * scaleX;
  const by = (end[1] - point.latitude) * radians(1) * scaleY;
  const dx = bx - ax; const dy = by - ay;
  const lengthSquared = dx * dx + dy * dy;
  const projection = lengthSquared ? Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / lengthSquared)) : 0;
  return Math.hypot(px - (ax + projection * dx), py - (ay + projection * dy));
}

function boundaryDistanceMeters(geofence, point) {
  if (geofence.type === 'circle') return Math.abs(distanceMeters(point, geofence.center) - geofence.radiusMeters);
  const polygons = polygonList(geofence) || [];
  return Math.min(...polygons.flatMap(rings => rings.flatMap(ring => ring.slice(0, -1).map((position, index) => distanceToSegmentMeters(point, position, ring[index + 1])))));
}

function validateGeofence(geofence) {
  if (!geofence || typeof geofence !== 'object' || !String(geofence.name || '').trim()) return { valid: false, error: 'A geofence name is required.' };
  if (!['permitted', 'restricted'].includes(geofence.kind)) return { valid: false, error: 'Choose a permitted or restricted area.' };
  if (geofence.type === 'circle') {
    const center = geofence.center;
    if (!validPoint(center) || !Number.isFinite(geofence.radiusMeters) || geofence.radiusMeters <= 0 || geofence.radiusMeters > 200_000) return { valid: false, error: 'Circle needs a valid center and a radius from 1 to 200,000 meters.' };
    return { valid: true };
  }
  const polygons = polygonList(geofence);
  if (!polygons?.length || polygons.some(rings => !Array.isArray(rings) || !rings.length)) return { valid: false, error: 'Polygon must have at least one valid outer ring.' };
  const totalPositions = polygons.reduce((total, rings) => total + rings.reduce((sum, ring) => sum + (Array.isArray(ring) ? ring.length : 0), 0), 0);
  if (totalPositions > 100_000) return { valid: false, error: 'Polygon geometry exceeds the supported coordinate limit.' };
  const orientation = (a, b, c) => (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
  const onSegment = (a, b, point) => point[0] >= Math.min(a[0], b[0]) - 1e-12 && point[0] <= Math.max(a[0], b[0]) + 1e-12
    && point[1] >= Math.min(a[1], b[1]) - 1e-12 && point[1] <= Math.max(a[1], b[1]) + 1e-12;
  const segmentsIntersect = (a, b, c, d) => {
    const abC = orientation(a, b, c); const abD = orientation(a, b, d);
    const cdA = orientation(c, d, a); const cdB = orientation(c, d, b);
    if (abC * abD < 0 && cdA * cdB < 0) return true;
    return (Math.abs(abC) <= 1e-12 && onSegment(a, b, c))
      || (Math.abs(abD) <= 1e-12 && onSegment(a, b, d))
      || (Math.abs(cdA) <= 1e-12 && onSegment(c, d, a))
      || (Math.abs(cdB) <= 1e-12 && onSegment(c, d, b));
  };
  for (const rings of polygons) for (const ring of rings) {
    if (!Array.isArray(ring) || ring.length < 4 || ring.length > 20_000 || !ring.every(pair => Array.isArray(pair) && pair.length >= 2 && Number.isFinite(pair[0]) && Number.isFinite(pair[1]) && Math.abs(pair[0]) <= 180 && Math.abs(pair[1]) <= 90)) return { valid: false, error: 'Polygon rings need at least three valid vertices.' };
    if (ring[0][0] !== ring[ring.length - 1][0] || ring[0][1] !== ring[ring.length - 1][1]) return { valid: false, error: 'Close the polygon by completing it at the first vertex.' };
    if (ring.slice(0, -1).some((position, index, points) => position[0] === points[(index + 1) % points.length][0] && position[1] === points[(index + 1) % points.length][1])) return { valid: false, error: 'Polygon edges must have distinct endpoints.' };
    const area = Math.abs(ring.slice(0, -1).reduce((sum, [x, y], index, points) => { const [nextX, nextY] = points[(index + 1) % points.length]; return sum + x * nextY - nextX * y; }, 0));
    if (area < 1e-10) return { valid: false, error: 'Polygon area must be greater than zero.' };
    // Imported administrative boundaries can have thousands of vertices.
    // Keep the exact self-crossing check for hand-drawn-sized shapes without
    // letting a large provider polygon trigger quadratic validation work.
    if (ring.length <= 1_000) for (let a = 0; a < ring.length - 1; a += 1) for (let b = a + 1; b < ring.length - 1; b += 1) {
      if (Math.abs(a - b) <= 1 || (a === 0 && b === ring.length - 2)) continue;
      if (segmentsIntersect(ring[a], ring[a + 1], ring[b], ring[b + 1])) return { valid: false, error: 'Polygon edges cannot cross each other.' };
    }
  }
  return { valid: true };
}

function contains(geofence, point) {
  if (!validPoint(point)) return null;
  const validation = validateGeofence(geofence);
  if (!validation.valid) throw new Error(validation.error);
  if (geofence.type === 'circle') return distanceMeters(point, geofence.center) <= geofence.radiusMeters;
  const polygons = polygonList(geofence);
  if (!polygons?.length) throw new Error('Invalid geofence geometry.');
  return polygons.some(rings => {
    const [outer, ...holes] = rings;
    const outerResult = pointInRing(point, outer);
    if (outerResult === 'outside') return false;
    return holes.every(ring => pointInRing(point, ring) !== 'inside');
  });
}

class GeofenceEngine {
  constructor({ confirmationPoints = 2, staleAfterMs = 5 * 60 * 1000, jitterToleranceMeters = 15, futureToleranceMs = 30_000, maxAccuracyMeters = 100, maxImpliedSpeedKmh = 220, now = () => Date.now() } = {}) {
    this.confirmationPoints = confirmationPoints;
    this.staleAfterMs = staleAfterMs;
    this.jitterToleranceMeters = jitterToleranceMeters;
    this.futureToleranceMs = futureToleranceMs;
    this.maxAccuracyMeters = maxAccuracyMeters;
    this.maxImpliedSpeedKmh = maxImpliedSpeedKmh;
    this.now = now;
    this.lastTimestamp = new Map();
    this.candidates = new Map();
    this.incidents = [];
    this.seenUpdates = new Set();
    this.vehicleStates = new Map();
    this.lastPoints = new Map();
    this.boundaryStates = new Map();
  }

  evaluate({ vehicleId, geofence, point, updateId }) {
    if (!vehicleId || !geofence?.id) throw new Error('Vehicle and geofence IDs are required.');
    if (!point || !validPoint(point) || !Number.isFinite(new Date(point.timestamp).getTime())) return { ignored: 'missing_or_invalid_gps' };
    const instant = new Date(point.timestamp).getTime();
    if (this.now() - instant > this.staleAfterMs) return { ignored: 'stale_gps' };
    if (instant - this.now() > this.futureToleranceMs) return { ignored: 'future_gps' };
    const key = `${vehicleId}:${geofence.id}`;
    const updateKey = updateId || `${key}:${point.timestamp}:${point.latitude}:${point.longitude}`;
    if (this.seenUpdates.has(updateKey)) return { ignored: 'duplicate_update' };
    if (instant <= (this.lastTimestamp.get(key) || 0)) return { ignored: 'out_of_order_update' };
    this.seenUpdates.add(updateKey);
    this.lastTimestamp.set(key, instant);
    const accuracy = point.accuracyMeters ?? point.accuracy;
    if (accuracy !== undefined && accuracy !== null && (!Number.isFinite(accuracy) || accuracy < 0)) return { ignored: 'invalid_gps_accuracy' };
    if (Number.isFinite(accuracy) && accuracy > this.maxAccuracyMeters) return { ignored: 'poor_gps_accuracy' };
    const previous = this.lastPoints.get(key);
    if (previous && ['tracker', 'mobile_fallback'].includes(point.source)) {
      const elapsed = instant - previous.instant;
      if (elapsed > 0 && elapsed <= 5 * 60 * 1000
        && distanceMeters(previous.point, point) / 1000 / (elapsed / 3600000) > this.maxImpliedSpeedKmh) return { ignored: 'implausible_position_jump' };
    }
    this.lastPoints.set(key, { instant, point: { latitude: point.latitude, longitude: point.longitude } });
    if (boundaryDistanceMeters(geofence, point) <= this.jitterToleranceMeters) return { ignored: 'boundary_jitter' };
    const inside = contains(geofence, point);
    const violation = geofence.kind === 'restricted' ? inside : !inside;
    const active = this.incidents.find(item => item.vehicleId === vehicleId && item.geofenceId === geofence.id && item.status === 'active');
    if (active) {
      if (!violation) {
        const candidate = this.candidates.get(key);
        if (!candidate || candidate.violation !== false) {
          this.candidates.set(key, { violation: false, count: 1, point });
          return { pending: true, inside };
        }
        candidate.count += 1;
        candidate.point = point;
        if (candidate.count < this.confirmationPoints) return { pending: true, inside };
        this.candidates.delete(key);
        active.status = 'resolved'; active.returnedAt = point.timestamp; active.returnCoordinates = { latitude: point.latitude, longitude: point.longitude };
        return { event: 'vehicle.returned', incident: { ...active } };
      }
      this.candidates.delete(key);
      return { event: 'position.updated', incident: { ...active } };
    }
    const candidate = this.candidates.get(key);
    if (!candidate || candidate.violation !== violation) {
      this.candidates.set(key, { violation, count: 1, point });
      return { pending: true, inside };
    }
    candidate.count += 1; candidate.point = point;
    if (candidate.count < this.confirmationPoints) return { pending: true, inside };
    this.candidates.delete(key);
    if (!violation) return { event: 'position.confirmed', inside };
    const incident = {
      id: `demo-gf-${crypto.randomUUID()}`, vehicleId, geofenceId: geofence.id,
      violationType: geofence.kind === 'restricted' ? 'restricted_area_entry' : 'permitted_area_exit',
      status: 'active', createdAt: point.timestamp, coordinates: { latitude: point.latitude, longitude: point.longitude },
      source: point.source || 'simulation', demo: point.demo === true, acknowledgedAt: null,
      provisional: point.provisional === true || ['mobile', 'mobile_fallback'].includes(point.source),
    };
    this.incidents.push(incident);
    return { event: 'incident.created', incident: { ...incident } };
  }

  evaluateVehicle({ vehicleId, geofences = [], point, updateId }) {
    if (!vehicleId) throw new Error('Vehicle ID is required.');
    if (!point || !validPoint(point) || !Number.isFinite(new Date(point.timestamp).getTime())) return { ignored: 'missing_or_invalid_gps' };
    const instant = new Date(point.timestamp).getTime();
    if (this.now() - instant > this.staleAfterMs) return { ignored: 'stale_gps' };
    if (instant - this.now() > this.futureToleranceMs) return { ignored: 'future_gps' };
    const key = `vehicle:${vehicleId}`;
    const updateKey = updateId || `${key}:${point.timestamp}:${point.latitude}:${point.longitude}`;
    if (this.seenUpdates.has(updateKey)) return { ignored: 'duplicate_update' };
    if (instant <= (this.lastTimestamp.get(key) || 0)) return { ignored: 'out_of_order_update' };
    this.seenUpdates.add(updateKey);
    this.lastTimestamp.set(key, instant);
    const accuracy = point.accuracyMeters ?? point.accuracy;
    if (accuracy !== undefined && accuracy !== null && (!Number.isFinite(accuracy) || accuracy < 0)) return { ignored: 'invalid_gps_accuracy' };
    if (Number.isFinite(accuracy) && accuracy > this.maxAccuracyMeters) return { ignored: 'poor_gps_accuracy' };
    const previous = this.lastPoints.get(key);
    if (previous && ['tracker', 'mobile_fallback'].includes(point.source)) {
      const elapsed = instant - previous.instant;
      if (elapsed > 0 && elapsed <= 5 * 60 * 1000
        && distanceMeters(previous.point, point) / 1000 / (elapsed / 3600000) > this.maxImpliedSpeedKmh) return { ignored: 'implausible_position_jump' };
    }
    this.lastPoints.set(key, { instant, point: { latitude: point.latitude, longitude: point.longitude } });
    const activeFences = geofences.filter(fence => fence.active !== false);
    const transitions = [];
    for (const fence of activeFences) {
      const fenceKey = `${vehicleId}:${fence.id}`;
      const inside = contains(fence, point);
      if (boundaryDistanceMeters(fence, point) <= this.jitterToleranceMeters) continue;
      let boundary = this.boundaryStates.get(fenceKey);
      if (!boundary) {
        this.boundaryStates.set(fenceKey, { inside: null, candidateInside: inside, count: 1 });
        continue;
      }
      if (boundary.inside === null) {
        if (boundary.candidateInside === inside) boundary.count += 1;
        else { boundary.candidateInside = inside; boundary.count = 1; }
        if (boundary.count >= this.confirmationPoints) this.boundaryStates.set(fenceKey, { inside, candidateInside: null, count: 0 });
        continue;
      }
      if (boundary.inside === inside) {
        boundary.candidateInside = null;
        boundary.count = 0;
        continue;
      }
      if (boundary.candidateInside === inside) boundary.count += 1;
      else { boundary.candidateInside = inside; boundary.count = 1; }
      if (boundary.count >= this.confirmationPoints) {
        this.boundaryStates.set(fenceKey, { inside, candidateInside: null, count: 0 });
        transitions.push({
          geofenceId: fence.id,
          eventType: inside ? 'entry' : 'exit',
          sourceEventId: point.sourceEventId || updateId || `${point.timestamp}:${point.latitude}:${point.longitude}`,
          occurredAt: point.timestamp,
          latitude: point.latitude,
          longitude: point.longitude,
        });
      }
    }
    const restricted = activeFences.filter(fence => fence.kind === 'restricted');
    const permitted = activeFences.filter(fence => fence.kind !== 'restricted');
    let insideRestricted = false;
    let restrictedFence = null;
    let restrictedBoundaryJitter = false;
    for (const fence of restricted) {
      const nearBoundary = boundaryDistanceMeters(fence, point) <= this.jitterToleranceMeters;
      restrictedBoundaryJitter ||= nearBoundary;
      if (contains(fence, point)) { insideRestricted = true; restrictedFence = fence; }
    }
    let insidePermitted = permitted.length === 0;
    let permittedBoundaryJitter = false;
    for (const fence of permitted) {
      permittedBoundaryJitter ||= boundaryDistanceMeters(fence, point) <= this.jitterToleranceMeters;
      if (contains(fence, point)) insidePermitted = true;
    }
    if (!insideRestricted && !insidePermitted && (restrictedBoundaryJitter || permittedBoundaryJitter)) return { ignored: 'boundary_jitter', transitions };
    const permittedExit = permitted.length > 0 && !insidePermitted;
    const violation = insideRestricted || permittedExit;
    const violationType = insideRestricted && permittedExit ? 'restricted_area_entry_and_permitted_area_exit'
      : insideRestricted ? 'restricted_area_entry' : 'permitted_area_exit';
    // The incident should point to the fence whose confirmed boundary exit
    // closed the permitted-area union, not an arbitrary first configured area.
    const unionExit = transitions.find(item => item.eventType === 'exit'
      && permitted.some(fence => String(fence.id) === String(item.geofenceId)));
    const incidentGeofenceId = insideRestricted ? restrictedFence.id
      : unionExit?.geofenceId || permitted.find(fence => !contains(fence, point))?.id || null;
    const relevantFenceIds = insideRestricted ? [restrictedFence.id] : permitted.map(fence => fence.id);
    const active = this.incidents.find(item => item.vehicleId === vehicleId && item.status === 'active');
    const candidate = this.vehicleStates.get(key);
    if (active) {
      if (violation) {
        const next = candidate?.violation === true && candidate.source === point.source
          ? { ...candidate, count: candidate.count + 1 }
          : { violation: true, count: 1, source: point.source };
        this.vehicleStates.set(key, next);
        if (next.count < this.confirmationPoints) return { pending: true, insidePermitted, insideRestricted, transitions };
        if (active.provisional && point.source === 'tracker') {
          active.provisional = false;
          active.source = 'tracker';
          active.confirmedAt = point.timestamp;
          active.coordinates = { latitude: point.latitude, longitude: point.longitude };
          return { event: 'incident.confirmed', incident: { ...active }, transitions };
        }
        return { event: 'position.updated', incident: { ...active }, transitions };
      }
      if (['mobile', 'mobile_fallback'].includes(point.source)) {
        this.vehicleStates.delete(key);
        return { event: 'position.updated', incident: { ...active }, transitions, provisionalReturn: true };
      }
      const next = candidate?.violation === false ? { ...candidate, count: candidate.count + 1 } : { violation: false, count: 1 };
      this.vehicleStates.set(key, next);
      if (next.count < this.confirmationPoints) return { pending: true, insidePermitted, insideRestricted, transitions };
      this.vehicleStates.delete(key);
      active.status = 'resolved'; active.returnedAt = point.timestamp; active.returnCoordinates = { latitude: point.latitude, longitude: point.longitude };
      return { event: 'vehicle.returned', incident: { ...active }, transitions };
    }
    const next = candidate?.violation === violation ? { ...candidate, count: candidate.count + 1 } : { violation, count: 1 };
    this.vehicleStates.set(key, next);
    if (next.count < this.confirmationPoints) return { pending: true, insidePermitted, insideRestricted, transitions };
    this.vehicleStates.delete(key);
    if (!violation) return { event: 'position.confirmed', insidePermitted, insideRestricted, transitions };
    const incident = {
      id: `demo-gf-${crypto.randomUUID()}`, vehicleId, geofenceId: incidentGeofenceId, geofenceIds: relevantFenceIds,
      violationType, status: 'active', createdAt: point.timestamp, coordinates: { latitude: point.latitude, longitude: point.longitude },
      source: point.source || 'simulation', demo: point.demo === true, acknowledgedAt: null,
      provisional: point.provisional === true || ['mobile', 'mobile_fallback'].includes(point.source),
    };
    this.incidents.push(incident);
    this.vehicleStates.set(key, { violation: true, count: 0, source: point.source });
    return { event: 'incident.created', incident: { ...incident }, transitions };
  }

  hydrateActiveIncidents(rows = []) {
    if (!Array.isArray(rows)) throw new Error('Persisted incident state must be a list.');
    for (const row of rows) {
      const incidentId = row.id || row.alert_id;
      const vehicleId = row.vehicleId || row.vehicle_id;
      const geofenceId = row.geofenceId || row.geofence_id;
      if (!incidentId || !vehicleId || !geofenceId || !['open', 'acknowledged', 'active'].includes(String(row.status || '').toLowerCase())) continue;
      if (this.incidents.some(item => item.id === incidentId)) continue;
      this.incidents.push({
        id: incidentId, vehicleId, geofenceId,
        geofenceIds: row.geofenceIds || row.geofence_ids || [geofenceId],
        violationType: row.violationType || row.violation_type,
        status: 'active', createdAt: row.createdAt || row.occurred_at,
        coordinates: row.coordinates || { latitude: Number(row.latitude), longitude: Number(row.longitude) },
        source: row.source || 'tracker', provisional: row.provisional === true || row.is_provisional === true,
        acknowledgedAt: row.acknowledgedAt || row.acknowledged_at || null,
        acknowledgedBy: row.acknowledgedBy || row.acknowledged_by || null,
      });
    }
    return this.incidents.length;
  }

  acknowledge(incidentId, actor) {
    if (!['admin', 'staff'].includes(actor?.role)) throw new Error('Only authorized staff can acknowledge incidents.');
    const incident = this.incidents.find(item => item.id === incidentId && item.status === 'active');
    if (!incident) throw new Error('Active incident not found.');
    incident.acknowledgedAt = new Date(this.now()).toISOString();
    incident.acknowledgedBy = actor.id;
    return { ...incident };
  }
}

module.exports = { GeofenceEngine, contains, validPoint, distanceMeters, boundaryDistanceMeters, validateGeofence };
