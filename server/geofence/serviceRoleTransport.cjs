'use strict';

function jwtRole(token) {
  const part = String(token || '').split('.')[1];
  if (!part) return null;
  try { return JSON.parse(Buffer.from(part.replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString('utf8')).role || null; }
  catch { return null; }
}

// Construct only inside a trusted ingestion worker. This module is not wired
// to an HTTP route and must never be bundled into the browser application.
function createServiceRolePersistence({ env = process.env, fetchImpl = fetch } = {}) {
  const base = String(env.SUPABASE_URL || '').replace(/\/+$/, '');
  const token = String(env.GFLEET_STAGING_SERVICE_ROLE_JWT || '');
  const ref = String(env.GFLEET_STAGING_PROJECT_REF || '');
  let parsed;
  try { parsed = new URL(base); } catch { throw new Error('A staging Supabase URL is required.'); }
  if (String(env.GFLEET_ENV || '').toLowerCase() !== 'staging'
    || parsed.protocol !== 'https:' || !ref || parsed.hostname !== `${ref}.supabase.co`
    || jwtRole(token) !== 'service_role') {
    throw new Error('A staging service-role JWT and matching staging project are required.');
  }
  const callWorkerRpc = async (name, body) => {
    const response = await fetchImpl(`${base}/rest/v1/rpc/${name}`, {
      method: 'POST',
      headers: { apikey: token, Authorization: `Bearer ${token}`, Accept: 'application/json', 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    if (!response.ok) throw new Error('Geofence worker RPC failed.');
    return response.json();
  };
  const persistObservation = async observation => {
    return callWorkerRpc('gfleet_geofence_process_observation', { p_observation: observation });
  };
  persistObservation.loadActiveIncidents = async () => {
    const result = await callWorkerRpc('gfleet_geofence_worker_active_incidents', {});
    if (!Array.isArray(result.incidents)) throw new Error('Persisted geofence incident recovery failed.');
    return result.incidents;
  };
  return persistObservation;
}

module.exports = { createServiceRolePersistence };
