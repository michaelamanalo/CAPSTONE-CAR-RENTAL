const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { createApiServer } = require('./server');

const AUTH_ID = '123e4567-e89b-42d3-a456-426614174000';
const PROFILE_ID = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
const BOOKING_ID = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
let role = 'staff';
let rpcCalls = [];
let rpcReply = {};
let restCalls = [];
let routeBooking = null;
let telemetryRows = [];

const response = (status, body) => new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
async function mockFetch(url, options = {}) {
  const parsed = new URL(url);
  if (parsed.pathname === '/auth/v1/user') return response(200, { id: AUTH_ID });
  if (parsed.pathname === '/rest/v1/USERS') return response(200, [{ user_id: PROFILE_ID, auth_user_id: AUTH_ID, role, is_active: true }]);
  if (parsed.pathname === '/rest/v1/TELEMETRY_LOGS') {
    restCalls.push({ table: 'TELEMETRY_LOGS', params: parsed.searchParams });
    return response(200, telemetryRows);
  }
  if (parsed.pathname.startsWith('/rest/v1/rpc/')) {
    rpcCalls.push({ name: parsed.pathname.split('/').pop(), body: JSON.parse(options.body || '{}'), headers: options.headers });
    return response(200, rpcReply);
  }
  return response(404, {});
}

async function withServer(t, env = {}) {
  const server = createApiServer({ env: { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_ANON_KEY: 'public-key', BOOKING_ENGINE_ENABLED: 'true', ...env }, fetchImpl: mockFetch });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  return `http://127.0.0.1:${server.address().port}`;
}

test('review-only staff SQL proposal defines least-privilege RPCs without enabling the engine', () => {
  const sql = fs.readFileSync('docs/BOOKING_MANAGEMENT_STAFF_RPC_PROPOSAL.sql', 'utf8');
  const customerCreate = sql.match(/CREATE OR REPLACE FUNCTION public\.gfleet_booking_customer_create\([\s\S]*?\$fn\$;/)?.[0] || '';
  const staffCreate = sql.match(/CREATE OR REPLACE FUNCTION public\.gfleet_booking_create_staff\([\s\S]*?\$fn\$;/)?.[0] || '';
  assert.match(sql, /^BEGIN;[\s\S]*^COMMIT;\s*$/m);
  assert.match(customerCreate, /DECLARE[\s\S]*v_customer_id uuid[\s\S]*BEGIN/);
  assert.match(customerCreate, /INSERT INTO public\."USERS"[\s\S]*?created_at[\s\S]*?transaction_timestamp\(\) AT TIME ZONE 'Asia\/Manila'[\s\S]*?RETURNING user_id INTO STRICT v_customer_id;/);
  assert.match(staffCreate, /p_start_date IS NULL OR p_end_date IS NULL/);
  for (const name of ['gfleet_booking_engine_status', 'gfleet_booking_staff_list', 'gfleet_booking_staff_detail', 'gfleet_booking_customer_search', 'gfleet_booking_create_staff']) {
    assert.match(sql, new RegExp(`FUNCTION public\\.${name}`));
  }
  assert.match(sql, /FUNCTION public\.gfleet_booking_customer_create/);
  assert.match(customerCreate, /auth_user_id,created_at\)[\s\S]*VALUES\s*\([\s\S]*?true,[\s\S]*?NULL,[\s\S]*?transaction_timestamp\(\) AT TIME ZONE 'Asia\/Manila'/);
  assert.match(sql, /booking\.walkin_customer_create/);
  assert.match(sql, /SECURITY DEFINER[\s\S]*SET search_path = ''/i);
  assert.match(sql, /v_auth_id := auth\.uid\(\)/);
  assert.match(sql, /role::text IN \('admin','staff'\)/);
  assert.match(sql, /REVOKE ALL ON FUNCTION[\s\S]*FROM PUBLIC, anon, authenticated/i);
  assert.doesNotMatch(sql, /UPDATE private\.gfleet_booking_engine_settings/i);
  assert.match(sql, /p_idempotency_key text/);
  assert.match(sql, /rental_rate_per_day INTO v_rate/);
  assert.match(sql, /booking_status,created_at,idempotency_key\)[\s\S]*'Pending'/);
  assert.match(sql, /actual_pickup_at[\s\S]*actual_return_at/);
  assert.doesNotMatch(sql, /GRANT\s+(INSERT|UPDATE|DELETE)\s+ON\s+public\./i);
  assert.doesNotMatch(sql, /to_jsonb\(b\)/i);
});

test('staff list route requires staff and forwards bounded filters through caller JWT RPC', async t => {
  role = 'staff'; rpcCalls = []; rpcReply = { bookings: [], total_count: 0 };
  const base = await withServer(t);
  const response = await fetch(`${base}/api/staff/bookings?limit=25&offset=50&status=Active&search=June`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(response.status, 200);
  assert.equal(rpcCalls[0].name, 'gfleet_booking_staff_list');
  assert.equal(rpcCalls[0].body.p_limit, 25);
  assert.equal(rpcCalls[0].body.p_offset, 50);
  assert.equal(rpcCalls[0].body.p_status, 'Active');
  assert.equal(rpcCalls[0].headers.Authorization, 'Bearer valid');
});

test('staff create rejects extra fields and requires an idempotency key', async t => {
  role = 'staff'; rpcCalls = []; rpcReply = { replayed: false, booking: { booking_id: BOOKING_ID } };
  const base = await withServer(t);
  const headers = { Authorization: 'Bearer valid', 'Content-Type': 'application/json' };
  const invalid = await fetch(`${base}/api/staff/bookings`, { method: 'POST', headers, body: JSON.stringify({ customer_id: PROFILE_ID, vehicle_id: PROFILE_ID, start_date: '2027-01-01T09:00:00', end_date: '2027-01-02T09:00:00', total_amount: 1 }) });
  assert.equal(invalid.status, 400);
  assert.equal(rpcCalls.length, 0);
  const missingKey = await fetch(`${base}/api/staff/bookings`, { method: 'POST', headers, body: JSON.stringify({ customer_id: PROFILE_ID, vehicle_id: PROFILE_ID, start_date: '2027-01-01T09:00:00', end_date: '2027-01-02T09:00:00' }) });
  assert.equal(missingKey.status, 400);
});

test('customer cannot invoke the staff booking create route', async t => {
  role = 'customer'; rpcCalls = [];
  const base = await withServer(t);
  const response = await fetch(`${base}/api/staff/bookings`, {
    method: 'POST', headers: { Authorization: 'Bearer valid', 'Content-Type': 'application/json' }, body: JSON.stringify({}),
  });
  assert.equal(response.status, 403);
  assert.equal(rpcCalls.length, 0);
});

test('customer identity is denied by staff-only reads and detail is returned through its narrow RPC', async t => {
  rpcCalls = []; role = 'customer';
  const base = await withServer(t);
  const denied = await fetch(`${base}/api/staff/bookings?limit=20`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(denied.status, 403);
  assert.equal(rpcCalls.length, 0);
  role = 'staff';
  rpcReply = { booking: { booking_id: BOOKING_ID }, customer: { name: 'Verified Customer' }, vehicle: { name: 'Fleet vehicle' }, status_history: [] };
  const detail = await fetch(`${base}/api/staff/bookings/${BOOKING_ID}`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(detail.status, 200);
  assert.equal(rpcCalls[0].name, 'gfleet_booking_staff_detail');
  assert.equal(rpcCalls[0].headers.Authorization, 'Bearer valid');
  assert.equal((await detail.json()).data.customer.name, 'Verified Customer');
});

test('engine status uses a read-only RPC and reports both independent switches', async t => {
  rpcCalls = []; role = 'staff'; rpcReply = { enabled: false, staff_rpcs_ready: true };
  const base = await withServer(t, { BOOKING_ENGINE_ENABLED: 'false' });
  const response = await fetch(`${base}/api/booking-engine/status`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(response.status, 200);
  assert.equal(rpcCalls[0].name, 'gfleet_booking_engine_status');
  assert.deepEqual((await response.json()).data, { node_enabled: false, database_enabled: false, staff_rpcs_ready: true, customer_create_ready: false });
});

test('new walk-in customer creation is staff-only and calls the dedicated restricted RPC', async t => {
  role = 'customer'; rpcCalls = [];
  rpcReply = { customer_id: PROFILE_ID, name: 'Walk-in Customer', email: null, phone_number: '09170000000', auth_user_id: null };
  const base = await withServer(t);
  const options = { method: 'POST', headers: { Authorization: 'Bearer valid', 'Content-Type': 'application/json' }, body: JSON.stringify({ name: 'Walk-in Customer', phone_number: '09170000000' }) };
  const denied = await fetch(`${base}/api/staff/customers`, options);
  assert.equal(denied.status, 403);
  assert.equal(rpcCalls.length, 0);
  role = 'staff';
  const created = await fetch(`${base}/api/staff/customers`, options);
  assert.equal(created.status, 201);
  assert.equal(rpcCalls[0].name, 'gfleet_booking_customer_create');
  assert.equal(rpcCalls[0].body.p_phone_number, '09170000000');
  assert.equal((await created.json()).data.auth_user_id, null);
});

test('new walk-in customer writes remain blocked while the Node booking switch is off', async t => {
  role = 'staff'; rpcCalls = [];
  const base = await withServer(t, { BOOKING_ENGINE_ENABLED: 'false' });
  const response = await fetch(`${base}/api/staff/customers`, {
    method: 'POST', headers: { Authorization: 'Bearer valid', 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: 'Walk-in Customer', phone_number: '09170000000' }),
  });
  assert.equal(response.status, 503);
  assert.equal(rpcCalls.length, 0);
});

test('route history uses assigned vehicle and actual rental bounds, sorted by timestamp', async t => {
  role = 'staff'; rpcCalls = []; restCalls = [];
  routeBooking = { booking: { booking_id: BOOKING_ID, vehicle_id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', booking_status: 'Completed', actual_pickup_at: '2026-11-01T10:00:00Z', actual_return_at: '2026-11-01T12:00:00Z' }, customer: {}, vehicle: {}, status_history: [] };
  rpcReply = routeBooking;
  telemetryRows = [
    { vehicle_id: routeBooking.booking.vehicle_id, latitude: 14.6, longitude: 121.0, speed: 0, timestamp: '2026-11-01T11:00:00Z' },
    { vehicle_id: routeBooking.booking.vehicle_id, latitude: 14.5, longitude: 120.9, speed: 5, timestamp: '2026-11-01T10:30:00Z' },
  ];
  const base = await withServer(t);
  const result = await fetch(`${base}/api/bookings/${BOOKING_ID}/route-history?limit=100&offset=0`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(result.status, 200);
  const payload = await result.json();
  assert.deepEqual(payload.data.points.map(point => point.timestamp), ['2026-11-01T10:30:00Z', '2026-11-01T11:00:00Z']);
  assert.equal(payload.data.source, 'Not recorded');
  assert.equal(rpcCalls[0].name, 'gfleet_booking_staff_detail');
  assert.equal(restCalls[0].params.get('vehicle_id'), `eq.${routeBooking.booking.vehicle_id}`);
  assert.equal(restCalls[0].params.get('timestamp'), 'not.is.null');
  assert.match(restCalls[0].params.get('and'), /timestamp\.gte\.2026-11-01T10:00:00Z/);
  assert.match(restCalls[0].params.get('and'), /timestamp\.lte\.2026-11-01T12:00:00Z/);
});

test('route history rejects non-staff callers and returns empty history before pickup', async t => {
  role = 'customer'; rpcCalls = []; restCalls = [];
  const base = await withServer(t);
  const denied = await fetch(`${base}/api/bookings/${BOOKING_ID}/route-history`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(denied.status, 403);
  assert.equal(rpcCalls.length, 0);
  role = 'staff';
  rpcReply = { booking: { booking_id: BOOKING_ID, vehicle_id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', booking_status: 'Approved', actual_pickup_at: null }, customer: {}, vehicle: {}, status_history: [] };
  const empty = await fetch(`${base}/api/bookings/${BOOKING_ID}/route-history`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(empty.status, 200);
  assert.deepEqual((await empty.json()).data.points, []);
  assert.equal(restCalls.length, 0);
});

test('booking unavailable message is the agreed safe conflict copy', () => {
  const server = fs.readFileSync('server.js', 'utf8');
  assert.match(server, /This vehicle is no longer available for the selected rental period\./);
});
