const API_ROOT = (process.env.REACT_APP_API_URL || '').replace(/\/$/, '');

async function request(path, options = {}) {
  const response = await fetch(`${API_ROOT}/api/geofence-simulator${path}`, {
    ...options,
    headers: { 'Content-Type': 'application/json', ...(options.headers || {}) },
  });
  let payload;
  try { payload = await response.json(); } catch { payload = null; }
  if (!response.ok || payload?.success !== true) throw new Error(payload?.error?.message || 'The demo simulator is unavailable.');
  return payload.data;
}

export const getGeofenceSimulation = () => request('/state');
export const resetGeofenceSimulation = () => request('/reset', { method: 'POST', body: '{}' });
export const configureGeofenceSimulation = configuration => request('/configure', { method: 'POST', body: JSON.stringify(configuration) });
export const stepGeofenceSimulation = (action, vehicleId) => request('/step', { method: 'POST', body: JSON.stringify({ action, ...(vehicleId ? { vehicleId } : {}) }) });
