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
