'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createServiceRolePersistence } = require('./serviceRoleTransport.cjs');

const payload = value => Buffer.from(JSON.stringify(value)).toString('base64url');
const serviceJwt = `header.${payload({ role: 'service_role' })}.signature`;
const stagingEnv = {
  GFLEET_ENV: 'staging', GFLEET_STAGING_PROJECT_REF: 'stage-ref',
  SUPABASE_URL: 'https://stage-ref.supabase.co', GFLEET_STAGING_SERVICE_ROLE_JWT: serviceJwt,
};

test('worker transport only accepts a matching staging service-role JWT', () => {
  assert.throws(() => createServiceRolePersistence({ env: { ...stagingEnv, GFLEET_ENV: 'production' } }), /staging/);
  assert.throws(() => createServiceRolePersistence({ env: { ...stagingEnv, SUPABASE_URL: 'https://prod-ref.supabase.co' } }), /staging/);
  assert.throws(() => createServiceRolePersistence({ env: { ...stagingEnv, GFLEET_STAGING_SERVICE_ROLE_JWT: 'public-key' } }), /staging/);
});

test('worker transport sends the observation to the atomic worker-only RPC', async () => {
  const calls = [];
  const persist = createServiceRolePersistence({ env: stagingEnv, fetchImpl: async (url, options) => {
    calls.push({ url, options });
    return new Response(JSON.stringify({ event_ids: ['event'] }), { status: 200 });
  } });
  const observation = { vehicleId: 'vehicle', transitions: [] };
  assert.deepEqual(await persist(observation), { event_ids: ['event'] });
  assert.equal(calls[0].url, 'https://stage-ref.supabase.co/rest/v1/rpc/gfleet_geofence_process_observation');
  assert.equal(calls[0].options.headers.Authorization, `Bearer ${serviceJwt}`);
  assert.deepEqual(JSON.parse(calls[0].options.body), { p_observation: observation });
});

test('worker transport restores active database incidents before the processor resumes', async () => {
  const calls = [];
  const persist = createServiceRolePersistence({ env: stagingEnv, fetchImpl: async (url, options) => {
    calls.push({ url, options });
    return new Response(JSON.stringify({ incidents: [{ alert_id: 'saved' }] }), { status: 200 });
  } });
  assert.deepEqual(await persist.loadActiveIncidents(), [{ alert_id: 'saved' }]);
  assert.ok(calls[0].url.endsWith('/rpc/gfleet_geofence_worker_active_incidents'));
});

test('trusted staging transport registers canonical boundary candidates under the authenticated staff profile', async () => {
  const calls = [];
  const persist = createServiceRolePersistence({ env: stagingEnv, fetchImpl: async (url, options) => {
    calls.push({ url, options });
    return new Response(JSON.stringify({ candidate_id: 'candidate-1' }), { status: 200 });
  } });
  const candidate = { area_name: 'Bukidnon', display_name: 'Bukidnon, Philippines', source_provider: 'nominatim', source_id: 'relation/48393', country: 'Philippines', administrative_level: '4', boundary_snapshot: { type: 'Polygon', coordinates: [[[124, 7], [125, 7], [125, 8], [124, 7]]] } };

  assert.equal(await persist.registerBookingBoundaryCandidate(candidate, 'staff-profile-1'), 'candidate-1');
  assert.equal(calls[0].url, 'https://stage-ref.supabase.co/rest/v1/rpc/gfleet_booking_boundary_candidate_register');
  assert.deepEqual(JSON.parse(calls[0].options.body), { p_candidate: candidate, p_created_by: 'staff-profile-1' });
});

test('worker transport loads only active booking boundary snapshots', async () => {
  const calls = [];
  const persist = createServiceRolePersistence({ env: stagingEnv, fetchImpl: async (url, options) => {
    calls.push({ url, options });
    return new Response(JSON.stringify({ assignments: [{ assignment_id: 'a', booking_id: 'b', vehicle_id: 'v', boundary_snapshot: { type: 'Polygon' } }] }), { status: 200 });
  } });
  assert.deepEqual(await persist.loadActiveBookingGeofenceAssignments(), [{ assignment_id: 'a', booking_id: 'b', vehicle_id: 'v', boundary_snapshot: { type: 'Polygon' } }]);
  assert.ok(calls[0].url.endsWith('/rpc/gfleet_booking_geofence_worker_active_assignments'));
});

test('worker transport records a booking event through the vehicle-checking RPC', async () => {
  const calls = [];
  const persist = createServiceRolePersistence({ env: stagingEnv, fetchImpl: async (url, options) => {
    calls.push({ url, options });
    return new Response(JSON.stringify({ event_id: 'event', booking_id: 'b', vehicle_id: 'v' }), { status: 200 });
  } });
  const event = { event_type: 'entry', latitude: 8, longitude: 125, occurred_at: '2026-12-05T00:00:00Z', idempotency_key: 'gps-event-0001' };
  assert.equal((await persist.recordBookingGeofenceEvent('assignment', event)).event_id, 'event');
  assert.ok(calls[0].url.endsWith('/rpc/gfleet_booking_geofence_record_event'));
  assert.deepEqual(JSON.parse(calls[0].options.body), { p_assignment_id: 'assignment', p_event: event });
});

test('worker readiness heartbeat is explicit about the GPS source state', async () => {
  const calls = [];
  const persist = createServiceRolePersistence({ env: stagingEnv, fetchImpl: async (url, options) => {
    calls.push({ url, options });
    return new Response(JSON.stringify({ accepted: true }), { status: 200 });
  } });
  await persist.heartbeatBookingGeofenceWorker(false);
  assert.ok(calls[0].url.endsWith('/rpc/gfleet_booking_geofence_worker_heartbeat'));
  assert.deepEqual(JSON.parse(calls[0].options.body), { p_source_ready: false });
});
