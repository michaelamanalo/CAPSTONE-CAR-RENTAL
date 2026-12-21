const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createApiServer } = require('./server');

const authId = '123e4567-e89b-42d3-a456-426614174000';
const profileId = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
const stagingServiceJwt = `header.${Buffer.from(JSON.stringify({ role: 'service_role' })).toString('base64url')}.signature`;
const vehicleId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const geofenceId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const geometry = { type: 'circle', kind: 'permitted', center: { latitude: 8.15, longitude: 125.12 }, radiusMeters: 100 };

function reply(status, data) { return new Response(JSON.stringify(data), { status, headers: { 'Content-Type': 'application/json' } }); }

async function fixture({ apiEnabled = true, boundaryEnabled = false, bookingEngineEnabled = false, mode = 'staging', role = 'staff', active = true, upstreamError = null, candidateRows = new Map() } = {}, callback) {
  const rpcCalls = [];
  const providerCalls = [];
  const env = {
    SUPABASE_URL: 'https://example.supabase.co',
    SUPABASE_ANON_KEY: 'public-key',
    GFLEET_GEOFENCE_API_ENABLED: apiEnabled ? 'true' : 'false',
    GFLEET_BOUNDARY_SEARCH_ENABLED: boundaryEnabled ? 'true' : 'false',
    GFLEET_BOUNDARY_SEARCH_URL: 'https://nominatim.openstreetmap.org/search',
    GFLEET_BOUNDARY_USER_AGENT: 'G-FLEET test boundary selector (contact: ops@example.test)',
    BOOKING_ENGINE_ENABLED: bookingEngineEnabled ? 'true' : 'false',
    GFLEET_ENV: mode,
    GFLEET_STAGING_PROJECT_REF: 'example',
    GFLEET_STAGING_SERVICE_ROLE_JWT: stagingServiceJwt,
  };
  const fetchImpl = async (url, options = {}) => {
    if (new URL(url).hostname === 'nominatim.openstreetmap.org') {
      providerCalls.push({ url: new URL(url), options });
      return reply(200, { type: 'FeatureCollection', features: [{
        type: 'Feature', geometry: { type: 'Polygon', coordinates: [[[124, 7], [125, 7], [125, 8], [124, 7]]] },
        properties: { osm_type: 'relation', osm_id: 48393, category: 'boundary', type: 'administrative', name: 'Bukidnon', display_name: 'Bukidnon, Northern Mindanao, Philippines', address: { province: 'Bukidnon', country: 'Philippines' }, extratags: { admin_level: '4' } },
      }] });
    }
    const pathname = new URL(url).pathname;
    if (pathname === '/auth/v1/user') {
      return options.headers.Authorization === 'Bearer valid' ? reply(200, { id: authId }) : reply(401, {});
    }
    if (pathname === '/rest/v1/USERS') {
      return reply(200, [{ user_id: profileId, auth_user_id: authId, is_active: active, role }]);
    }
    if (pathname.startsWith('/rest/v1/rpc/')) {
      rpcCalls.push({ name: pathname.split('/').pop(), body: JSON.parse(options.body), headers: options.headers });
      if (upstreamError) return reply(400, upstreamError);
      if (pathname.endsWith('gfleet_booking_boundary_candidate_register')) {
        const input = JSON.parse(options.body);
        const candidateId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
        candidateRows.set(candidateId, { createdBy: input.p_created_by, candidate: input.p_candidate });
        return reply(200, { candidate_id: candidateId });
      }
      if (pathname.endsWith('gfleet_booking_geofence_assign')) {
        const input = JSON.parse(options.body);
        const candidate = candidateRows.get(input.p_candidate_id);
        if (!candidate || candidate.createdBy !== profileId) return reply(400, { message: 'GFLEET_BOUNDARY_CANDIDATE_INVALID' });
      }
      if (pathname.endsWith('gfleet_geofence_incident_list')) return reply(200, { alerts: [{
        alert_id: geofenceId, vehicle_id: vehicleId, geofence_id: geofenceId,
        alert_type: 'geofence', status: 'open', occurred_at: '2026-12-02T00:00:00Z',
      }] });
      if (pathname.endsWith('_list')) return reply(200, { geofences: [] });
      return reply(200, { id: geofenceId, vehicleId, name: 'Test', ...geometry });
    }
    if (pathname === '/rest/v1/EMERGENCY_ALERTS') return reply(200, []);
    return reply(404, {});
  };
  const server = createApiServer({ env, fetchImpl });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  const request = async (path, method = 'GET', body, token = 'valid') => {
    const headers = token ? { Authorization: `Bearer ${token}` } : {};
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    return fetch(base + path, { method, headers, ...(body !== undefined ? { body: JSON.stringify(body) } : {}) });
  };
  try { await callback({ request, rpcCalls, providerCalls }); }
  finally { await new Promise(resolve => server.close(resolve)); }
}

test('boundary search is staff-only, submit-driven, and requests full OSM administrative geometry', async () => {
  await fixture({ boundaryEnabled: true }, async ({ request, providerCalls }) => {
    const response = await request('/api/geofence-boundaries/search?q=Bukidnon%2C%20Philippines');
    assert.equal(response.status, 200);
    const payload = await response.json();
    assert.equal(payload.data.results[0].sourceId, 'relation/48393');
    assert.equal(payload.data.results[0].candidateId, 'cccccccc-cccc-4ccc-8ccc-cccccccccccc');
    assert.equal(payload.data.results[0].geometry.type, 'Polygon');
    assert.equal(providerCalls[0].url.searchParams.get('polygon_geojson'), '1');
    assert.equal(providerCalls[0].url.searchParams.has('limit'), true);
    assert.equal(providerCalls[0].options.headers['User-Agent'], 'G-FLEET test boundary selector (contact: ops@example.test)');
    assert.equal((await request('/api/geofence-boundaries/search?q=Bukidnon', 'GET', undefined, null)).status, 401);
    assert.equal(providerCalls.length, 1);
  });
});

test('customer users cannot search or assign booking geofences and disabled boundary search stays closed', async () => {
  await fixture({ boundaryEnabled: true, role: 'customer' }, async ({ request, providerCalls, rpcCalls }) => {
    assert.equal((await request('/api/geofence-boundaries/search?q=Bukidnon')).status, 403);
    assert.equal((await request(`/api/bookings/${vehicleId}/geofence-assignment`, 'POST', { area_name: 'Bukidnon' })).status, 403);
    assert.equal(providerCalls.length, 0);
    assert.equal(rpcCalls.length, 0);
  });
  await fixture({ boundaryEnabled: false }, async ({ request, providerCalls }) => {
    assert.equal((await request('/api/geofence-boundaries/search?q=Bukidnon')).status, 503);
    assert.equal(providerCalls.length, 0);
  });
});

test('staff assignment uses a trusted candidate ID and rejects client-supplied geometry', async () => {
  await fixture({ bookingEngineEnabled: true, boundaryEnabled: true }, async ({ request, rpcCalls }) => {
    await request('/api/geofence-boundaries/search?q=Bukidnon');
    const response = await request(`/api/bookings/${vehicleId}/geofence-assignment`, 'POST', {
      candidate_id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
    });
    assert.equal(response.status, 201);
    assert.deepEqual(rpcCalls.find(call => call.name === 'gfleet_booking_geofence_assign').body, { p_booking_id: vehicleId, p_candidate_id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc' });
    const candidateRegistration = rpcCalls.find(call => call.name === 'gfleet_booking_boundary_candidate_register');
    assert.equal(candidateRegistration.headers.Authorization, `Bearer ${stagingServiceJwt}`);
    assert.equal(candidateRegistration.body.p_created_by, profileId);
    assert.equal((await request(`/api/bookings/${vehicleId}/geofence-assignment`, 'POST', {
      candidate_id: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', geometry: { type: 'Polygon', coordinates: [] },
    })).status, 400);
  });
});

test('database-verified candidate IDs remain assignable across API instances', async () => {
  let candidateId;
  const sharedDatabaseCandidates = new Map();
  await fixture({ bookingEngineEnabled: true, boundaryEnabled: true, candidateRows: sharedDatabaseCandidates }, async ({ request }) => {
    const response = await request('/api/geofence-boundaries/search?q=Bukidnon');
    assert.equal(response.status, 200);
    candidateId = (await response.json()).data.results[0].candidateId;
  });
  await fixture({ bookingEngineEnabled: true, candidateRows: sharedDatabaseCandidates }, async ({ request, rpcCalls }) => {
    const response = await request(`/api/bookings/${vehicleId}/geofence-assignment`, 'POST', { candidate_id: candidateId });
    assert.equal(response.status, 201);
    assert.deepEqual(rpcCalls.find(call => call.name === 'gfleet_booking_geofence_assign').body,
      { p_booking_id: vehicleId, p_candidate_id: candidateId });
  });
});

test('geofence API remains disabled by default even with valid staff token', async () => {
  await fixture({ apiEnabled: false }, async ({ request, rpcCalls }) => {
    assert.equal((await request(`/api/geofences?vehicle_id=${vehicleId}`)).status, 503);
    assert.equal(rpcCalls.length, 0);
  });
});

test('geofence API cannot be enabled in production mode', async () => {
  await fixture({ mode: 'production' }, async ({ request, rpcCalls }) => {
    assert.equal((await request(`/api/geofences?vehicle_id=${vehicleId}`)).status, 503);
    assert.equal(rpcCalls.length, 0);
  });
});

test('anonymous and customer cannot invoke geofence operations', async () => {
  await fixture({ role: 'customer' }, async ({ request, rpcCalls }) => {
    assert.equal((await request(`/api/geofences?vehicle_id=${vehicleId}`, 'GET', undefined, null)).status, 401);
    assert.equal((await request(`/api/geofences?vehicle_id=${vehicleId}`)).status, 403);
    assert.equal((await request('/api/geofences', 'POST', { vehicle_id: vehicleId, name: 'Test', geometry })).status, 403);
    assert.equal(rpcCalls.length, 0);
  });
});

test('inactive staff cannot access geofence operations', async () => {
  await fixture({ role: 'staff', active: false }, async ({ request, rpcCalls }) => {
    assert.equal((await request(`/api/geofences?vehicle_id=${vehicleId}`)).status, 403);
    assert.equal(rpcCalls.length, 0);
  });
});

test('staff list geofences using verified caller JWT', async () => {
  await fixture({}, async ({ request, rpcCalls }) => {
    const res = await request(`/api/geofences?vehicle_id=${vehicleId}`);
    assert.equal(res.status, 200);
    assert.deepEqual((await res.json()).data, []);
    assert.deepEqual(rpcCalls[0].body, { p_vehicle_id: vehicleId });
    assert.equal(rpcCalls[0].name, 'gfleet_geofence_list');
    assert.equal(rpcCalls[0].headers.Authorization, 'Bearer valid');
    assert.equal(rpcCalls[0].headers.apikey, 'public-key');
  });
});

test('staff create geofence through allowlisted atomic RPC', async () => {
  await fixture({ role: 'admin' }, async ({ request, rpcCalls }) => {
    const res = await request('/api/geofences', 'POST', { vehicle_id: vehicleId, name: ' Test ', geometry, active: true });
    assert.equal(res.status, 201);
    assert.equal(rpcCalls[0].name, 'gfleet_geofence_create');
    assert.deepEqual(rpcCalls[0].body, {
      p_vehicle_id: vehicleId, p_name: 'Test', p_geometry: geometry, p_description: null, p_active: true,
    });
  });
});

test('rejects ID spoofing and malformed geofence before RPC', async () => {
  await fixture({}, async ({ request, rpcCalls }) => {
    assert.equal((await request('/api/geofences', 'POST', { vehicle_id: vehicleId, name: 'Test', geometry, actor_id: profileId })).status, 400);
    assert.equal((await request('/api/geofences', 'POST', { vehicle_id: 'not-uuid', name: 'Test', geometry })).status, 400);
    assert.equal((await request('/api/geofences', 'POST', { vehicle_id: vehicleId, name: 'Test', geometry: { type: 'point', kind: 'permitted' } })).status, 400);
    assert.equal((await request('/api/geofences?vehicle_id=not-uuid')).status, 400);
    assert.equal(rpcCalls.length, 0);
  });
});

test('server rejects invalid geometry and unsupported geometry fields before RPC', async () => {
  const crossed = {
    type: 'polygon', kind: 'permitted',
    coordinates: [[[125.12, 8.15], [125.16, 8.18], [125.12, 8.19], [125.15, 8.15], [125.12, 8.15]]],
  };
  await fixture({}, async ({ request, rpcCalls }) => {
    assert.equal((await request('/api/geofences', 'POST', { vehicle_id: vehicleId, name: 'Crossed', geometry: crossed })).status, 400);
    assert.equal((await request('/api/geofences', 'POST', { vehicle_id: vehicleId, name: 'Bad radius', geometry: { ...geometry, radiusMeters: 0 } })).status, 400);
    assert.equal((await request('/api/geofences', 'POST', { vehicle_id: vehicleId, name: 'Spoofed geometry', geometry: { ...geometry, vehicle_id: 'other' } })).status, 400);
    assert.equal(rpcCalls.length, 0);
  });
});

test('staff update and archive use geofence RPC IDs, not caller-provided identity', async () => {
  await fixture({}, async ({ request, rpcCalls }) => {
    const res = await request(`/api/geofences/${geofenceId}`, 'PUT', { name: 'Revised', geometry, active: false });
    assert.equal(res.status, 200);
    assert.equal(rpcCalls[0].name, 'gfleet_geofence_update');
    assert.deepEqual(rpcCalls[0].body, {
      p_geofence_id: geofenceId, p_name: 'Revised', p_geometry: geometry, p_description: null, p_active: false,
    });
    const archived = await request(`/api/geofences/${geofenceId}/archive`, 'POST');
    assert.equal(archived.status, 200);
    assert.equal(rpcCalls[1].name, 'gfleet_geofence_archive');
    assert.deepEqual(rpcCalls[1].body, { p_geofence_id: geofenceId });
  });
});

test('database disabled errors fail closed without exposing internal SQL', async () => {
  await fixture({ upstreamError: { code: 'P0001', message: 'GFLEET_GEOFENCE_DISABLED' } }, async ({ request }) => {
    const response = await request(`/api/geofences?vehicle_id=${vehicleId}`);
    assert.equal(response.status, 503);
    assert.equal((await response.json()).error.code, 'GEOFENCE_DISABLED');
  });
});

test('unexpected upstream RPC error is sanitized', async () => {
  await fixture({ upstreamError: { code: '42601', message: 'sensitive details about database' } }, async ({ request }) => {
    const response = await request(`/api/geofences?vehicle_id=${vehicleId}`);
    assert.equal(response.status, 502);
    const payload = await response.json();
    assert.equal(JSON.stringify(payload).includes('sensitive'), false);
  });
});

test('staff Alerts response includes durable geofence incidents through the protected list RPC', async () => {
  await fixture({}, async ({ request, rpcCalls }) => {
    const response = await request('/api/alerts?limit=100');
    assert.equal(response.status, 200);
    const payload = await response.json();
    assert.equal(payload.data[0].alert_type, 'geofence');
    const rpc = rpcCalls.find(call => call.name === 'gfleet_geofence_incident_list');
    assert.deepEqual(rpc.body, { p_status: null });
    assert.equal(rpc.headers.Authorization, 'Bearer valid');
  });
});

test('only staff can persistently acknowledge an incident', async () => {
  await fixture({}, async ({ request, rpcCalls }) => {
    const response = await request(`/api/geofence-incidents/${geofenceId}/acknowledge`, 'POST', {});
    assert.equal(response.status, 200);
    assert.equal(rpcCalls[0].name, 'gfleet_geofence_incident_acknowledge');
    assert.deepEqual(rpcCalls[0].body, { p_alert_id: geofenceId });
  });
  await fixture({ role: 'customer' }, async ({ request, rpcCalls }) => {
    assert.equal((await request(`/api/geofence-incidents/${geofenceId}/acknowledge`, 'POST', {})).status, 403);
    assert.equal(rpcCalls.length, 0);
  });
  await fixture({}, async ({ request, rpcCalls }) => {
    assert.equal((await request(`/api/geofence-incidents/${geofenceId}/acknowledge`, 'POST', {}, null)).status, 401);
    assert.equal(rpcCalls.length, 0);
  });
});
