'use strict';

function jwtRole(token) {
  const part = String(token || '').split('.')[1];
  if (!part) return null;
  try { return JSON.parse(Buffer.from(part.replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString('utf8')).role || null; }
  catch { return null; }
}

// Staging-only server transport for trusted geofence ingestion and boundary
// candidate registration. Never bundle this module into the browser app.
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
  persistObservation.registerBookingBoundaryCandidate = async (candidate, createdBy) => {
    const result = await callWorkerRpc('gfleet_booking_boundary_candidate_register', {
      p_candidate: candidate,
      p_created_by: createdBy,
    });
    if (typeof result?.candidate_id !== 'string') throw new Error('Boundary candidate registration failed.');
    return result.candidate_id;
  };
  persistObservation.loadActiveIncidents = async () => {
    const result = await callWorkerRpc('gfleet_geofence_worker_active_incidents', {});
    if (!Array.isArray(result.incidents)) throw new Error('Persisted geofence incident recovery failed.');
    return result.incidents;
  };
  persistObservation.loadActiveBookingGeofenceAssignments = async () => {
    const result = await callWorkerRpc('gfleet_booking_geofence_worker_active_assignments', {});
    if (!Array.isArray(result.assignments)) throw new Error('Active booking geofence assignment recovery failed.');
    return result.assignments;
  };
  persistObservation.recordBookingGeofenceEvent = async (assignmentId, event) => {
    return callWorkerRpc('gfleet_booking_geofence_record_event', { p_assignment_id: assignmentId, p_event: event });
  };
  persistObservation.heartbeatBookingGeofenceWorker = async sourceReady => {
    if (typeof sourceReady !== 'boolean') throw new Error('GPS source readiness must be explicit.');
    return callWorkerRpc('gfleet_booking_geofence_worker_heartbeat', { p_source_ready: sourceReady });
  };
  return persistObservation;
}

module.exports = { createServiceRolePersistence };
