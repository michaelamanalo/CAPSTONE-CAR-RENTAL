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
    if (((yi > y) !== (yj > y)) && x < ((xj - xi) * (y - yi)) / ((yj - yi) || Number.EPSILON) + xi) inside = !inside;
  }
  return inside;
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
  return Math.min(...geofence.coordinates.flatMap(ring => ring.slice(0, -1).map((position, index) => distanceToSegmentMeters(point, position, ring[index + 1]))));
}

function validateGeofence(geofence) {
  if (!geofence || typeof geofence !== 'object' || !String(geofence.name || '').trim()) return { valid: false, error: 'A geofence name is required.' };
  if (!['permitted', 'restricted'].includes(geofence.kind)) return { valid: false, error: 'Choose a permitted or restricted area.' };
  if (geofence.type === 'circle') {
    const center = geofence.center;
    if (!validPoint(center) || !Number.isFinite(geofence.radiusMeters) || geofence.radiusMeters <= 0 || geofence.radiusMeters > 200_000) return { valid: false, error: 'Circle needs a valid center and a radius from 1 to 200,000 meters.' };
    return { valid: true };
  }
  if (geofence.type !== 'polygon' || !Array.isArray(geofence.coordinates) || geofence.coordinates.length !== 1) return { valid: false, error: 'Polygon must have one valid outer ring.' };
  const ring = geofence.coordinates[0];
  if (!Array.isArray(ring) || ring.length < 4 || ring.length > 200 || !ring.every(pair => Array.isArray(pair) && pair.length === 2 && Number.isFinite(pair[0]) && Number.isFinite(pair[1]) && Math.abs(pair[0]) <= 180 && Math.abs(pair[1]) <= 90)) return { valid: false, error: 'Polygon needs at least three valid vertices and no more than 199.' };
  if (ring[0][0] !== ring[ring.length - 1][0] || ring[0][1] !== ring[ring.length - 1][1]) return { valid: false, error: 'Close the polygon by completing it at the first vertex.' };
  const area = Math.abs(ring.slice(0, -1).reduce((sum, [x, y], index, points) => { const [nextX, nextY] = points[(index + 1) % points.length]; return sum + x * nextY - nextX * y; }, 0));
  if (area < 1e-10) return { valid: false, error: 'Polygon area must be greater than zero.' };
  const orientation = (a, b, c) => (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
  const segmentsIntersect = (a, b, c, d) => orientation(a, b, c) * orientation(a, b, d) < 0 && orientation(c, d, a) * orientation(c, d, b) < 0;
  for (let a = 0; a < ring.length - 1; a += 1) for (let b = a + 1; b < ring.length - 1; b += 1) {
    if (Math.abs(a - b) <= 1 || (a === 0 && b === ring.length - 2)) continue;
    if (segmentsIntersect(ring[a], ring[a + 1], ring[b], ring[b + 1])) return { valid: false, error: 'Polygon edges cannot cross each other.' };
  }
  return { valid: true };
}

function contains(geofence, point) {
  if (!validPoint(point)) return null;
  const validation = validateGeofence(geofence);
  if (!validation.valid) throw new Error(validation.error);
  if (geofence.type === 'circle') return distanceMeters(point, geofence.center) <= geofence.radiusMeters;
  if (geofence.type !== 'polygon' || !Array.isArray(geofence.coordinates?.[0])) throw new Error('Invalid geofence geometry.');
  const [outer, ...holes] = geofence.coordinates;
  return pointInRing(point, outer) && !holes.some(ring => pointInRing(point, ring));
}

class GeofenceEngine {
  constructor({ confirmationPoints = 2, staleAfterMs = 5 * 60 * 1000, jitterToleranceMeters = 15, futureToleranceMs = 30_000, now = () => Date.now() } = {}) {
    this.confirmationPoints = confirmationPoints;
    this.staleAfterMs = staleAfterMs;
    this.jitterToleranceMeters = jitterToleranceMeters;
    this.futureToleranceMs = futureToleranceMs;
    this.now = now;
    this.lastTimestamp = new Map();
    this.candidates = new Map();
    this.incidents = [];
    this.seenUpdates = new Set();
    this.vehicleStates = new Map();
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
    const activeFences = geofences.filter(fence => fence.active !== false);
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
    if (!insideRestricted && !insidePermitted && (restrictedBoundaryJitter || permittedBoundaryJitter)) return { ignored: 'boundary_jitter' };
    const permittedExit = permitted.length > 0 && !insidePermitted;
    const violation = insideRestricted || permittedExit;
    const violationType = insideRestricted && permittedExit ? 'restricted_area_entry_and_permitted_area_exit'
      : insideRestricted ? 'restricted_area_entry' : 'permitted_area_exit';
    const relevantFenceIds = insideRestricted ? [restrictedFence.id] : permitted.map(fence => fence.id);
    const active = this.incidents.find(item => item.vehicleId === vehicleId && item.status === 'active');
    const candidate = this.vehicleStates.get(key);
    if (active) {
      if (violation) { this.vehicleStates.set(key, { violation: true, count: 0 }); return { event: 'position.updated', incident: { ...active } }; }
      const next = candidate?.violation === false ? { ...candidate, count: candidate.count + 1 } : { violation: false, count: 1 };
      this.vehicleStates.set(key, next);
      if (next.count < this.confirmationPoints) return { pending: true, insidePermitted, insideRestricted };
      this.vehicleStates.delete(key);
      active.status = 'resolved'; active.returnedAt = point.timestamp; active.returnCoordinates = { latitude: point.latitude, longitude: point.longitude };
      return { event: 'vehicle.returned', incident: { ...active } };
    }
    const next = candidate?.violation === violation ? { ...candidate, count: candidate.count + 1 } : { violation, count: 1 };
    this.vehicleStates.set(key, next);
    if (next.count < this.confirmationPoints) return { pending: true, insidePermitted, insideRestricted };
    this.vehicleStates.delete(key);
    if (!violation) return { event: 'position.confirmed', insidePermitted, insideRestricted };
    const incident = {
      id: `demo-gf-${crypto.randomUUID()}`, vehicleId, geofenceId: relevantFenceIds[0] || null, geofenceIds: relevantFenceIds,
      violationType, status: 'active', createdAt: point.timestamp, coordinates: { latitude: point.latitude, longitude: point.longitude },
      source: point.source || 'simulation', demo: point.demo === true, acknowledgedAt: null,
    };
    this.incidents.push(incident);
    this.vehicleStates.set(key, { violation: true, count: 0 });
    return { event: 'incident.created', incident: { ...incident } };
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
