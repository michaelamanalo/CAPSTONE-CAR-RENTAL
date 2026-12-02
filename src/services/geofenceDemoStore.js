const STORAGE_KEY = 'gfleet-geofence-demo-v1';
export const GEOFENCE_DEMO_EVENT = 'gfleet-geofence-demo-change';
const SEED_ASSIGNMENTS = {
  'SGT-001': [{
    id: 'demo-service-area', name: 'Demo permitted service area', kind: 'permitted', type: 'polygon', active: true,
    coordinates: [[[125.113, 8.143], [125.139, 8.143], [125.139, 8.169], [125.113, 8.169], [125.113, 8.143]]],
  }],
};

function read() {
  try {
    const saved = window.sessionStorage.getItem(STORAGE_KEY);
    if (!saved) return SEED_ASSIGNMENTS;
    const parsed = JSON.parse(saved);
    return parsed && typeof parsed === 'object' && !Array.isArray(parsed) ? parsed : {};
  } catch { return {}; }
}

export function getVehicleGeofences(vehicleId) {
  return (read()[String(vehicleId)] || []).map(fence => ({ ...fence }));
}

export function getAllVehicleGeofences() { return read(); }

export function setVehicleGeofences(vehicleId, fences) {
  if (!vehicleId || !Array.isArray(fences)) throw new Error('Vehicle and geofence assignments are required.');
  const next = read();
  next[String(vehicleId)] = fences.map(fence => ({ ...fence }));
  window.sessionStorage.setItem(STORAGE_KEY, JSON.stringify(next));
  window.dispatchEvent(new CustomEvent(GEOFENCE_DEMO_EVENT, { detail: { vehicleId: String(vehicleId) } }));
  return next[String(vehicleId)];
}

export function clearVehicleGeofences(vehicleId) {
  const next = read();
  delete next[String(vehicleId)];
  window.sessionStorage.setItem(STORAGE_KEY, JSON.stringify(next));
  window.dispatchEvent(new CustomEvent(GEOFENCE_DEMO_EVENT, { detail: { vehicleId: String(vehicleId) } }));
}
