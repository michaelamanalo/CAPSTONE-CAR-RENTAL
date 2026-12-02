const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { createApiServer } = require('./server');

const AUTH_ID = '123e4567-e89b-42d3-a456-426614174000';
const PROFILE_ID = 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee';
const VEHICLE_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const BOOKING_ID = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
let role = 'customer';
let active = true;
let calls = [];
let rpcError;
let server;
let baseUrl;

const booking = {
  booking_id: BOOKING_ID, customer_id: PROFILE_ID, vehicle_id: VEHICLE_ID,
  start_date: '2027-01-01T09:00:00', end_date: '2027-01-02T09:00:00',
  total_amount: 1200, booking_status: 'Pending', created_at: '2026-11-11T12:00:00',
};

function response(status, body) {
  return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
}

async function mockFetch(url, options = {}) {
  const parsed = new URL(url);
  if (parsed.pathname === '/auth/v1/user') {
    if (options.headers.Authorization !== 'Bearer valid') return response(401, {});
    return response(200, { id: AUTH_ID });
  }
  if (parsed.pathname === '/rest/v1/USERS') {
    return response(200, [{ user_id: PROFILE_ID, auth_user_id: AUTH_ID, role, is_active: active }]);
  }
  if (parsed.pathname.startsWith('/rest/v1/rpc/')) {
    calls.push({ name: parsed.pathname.split('/').pop(), body: JSON.parse(options.body), headers: options.headers });
    if (rpcError) return response(400, rpcError);
    const isCreate = parsed.pathname.endsWith('/gfleet_booking_create');
    if (parsed.pathname.endsWith('/gfleet_booking_availability')) return response(200, { available: true });
    return response(200, isCreate ? { replayed: false, booking } : { booking });
  }
  return response(404, {});
}

test('booking routes are disabled by default and preserve caller JWT on database requests', async (t) => {
  role = 'customer'; active = true; calls = []; rpcError = null;
  server = createApiServer({
    env: { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_ANON_KEY: 'public-key' },
    fetchImpl: mockFetch,
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const res = await fetch(`${baseUrl}/api/bookings`, { method: 'POST', headers: { Authorization: 'Bearer valid' } });
  assert.equal(res.status, 503);
  assert.equal(calls.length, 0);
});

test('create sends only allowlisted booking fields and returns the established projection', async (t) => {
  calls = []; rpcError = null;
  server = createApiServer({ env: { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_ANON_KEY: 'public-key', BOOKING_ENGINE_ENABLED: 'true' }, fetchImpl: mockFetch });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const res = await fetch(`${baseUrl}/api/bookings`, {
    method: 'POST',
    headers: { Authorization: 'Bearer valid', 'Content-Type': 'application/json', 'Idempotency-Key': 'request-key-001' },
    body: JSON.stringify({ vehicle_id: VEHICLE_ID, start_date: '2027-01-01T09:00:00', end_date: '2027-01-02T09:00:00' }),
  });
  assert.equal(res.status, 201);
  const body = await res.json();
  assert.equal(body.data.customer_id, PROFILE_ID);
  assert.equal(body.data.total_amount, 1200);
  assert.equal('user_id' in body.data, false);
  assert.equal(calls[0].name, 'gfleet_booking_create');
  assert.deepEqual(Object.keys(calls[0].body).sort(), ['p_end_date', 'p_idempotency_key', 'p_start_date', 'p_vehicle_id']);
  assert.equal(calls[0].headers.apikey, 'public-key');
  assert.equal(calls[0].headers.Authorization, 'Bearer valid');
});

test('create rejects forged identity, price, role fields and malformed/zero intervals before RPC', async (t) => {
  calls = [];
  server = createApiServer({ env: { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_ANON_KEY: 'public-key', BOOKING_ENGINE_ENABLED: 'true' }, fetchImpl: mockFetch });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const submit = (data) => fetch(`${baseUrl}/api/bookings`, { method: 'POST', headers: { Authorization: 'Bearer valid', 'Content-Type': 'application/json', 'Idempotency-Key': 'request-key-002' }, body: JSON.stringify(data) });
  assert.equal((await submit({ vehicle_id: VEHICLE_ID, start_date: '2027-01-01T09:00:00', end_date: '2027-01-02T09:00:00', total_amount: 1 })).status, 400);
  assert.equal((await submit({ vehicle_id: VEHICLE_ID, start_date: '2027-01-01T09:00:00.9', end_date: '2027-01-01T09:00:00.10' })).status, 400);
  assert.equal((await submit({ vehicle_id: VEHICLE_ID, start_date: '2027-01-01T09:00:00', end_date: '2027-01-01T10:00:00' })).status, 400);
  assert.equal(calls.length, 0);
});

test('customer is denied transitions; staff invokes each authorized transition RPC', async (t) => {
  calls = []; role = 'customer';
  server = createApiServer({ env: { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_ANON_KEY: 'public-key', BOOKING_ENGINE_ENABLED: 'true' }, fetchImpl: mockFetch });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const action = () => fetch(`${baseUrl}/api/bookings/${BOOKING_ID}/approve`, { method: 'POST', headers: { Authorization: 'Bearer valid' } });
  assert.equal((await action()).status, 403);
  assert.equal(calls.length, 0);
  role = 'staff';
  assert.equal((await action()).status, 200);
  assert.equal(calls[0].name, 'gfleet_booking_approve');
  const cases = [
    ['reject', { reason: 'Documents are incomplete.' }, 'gfleet_booking_reject'],
    ['cancel', {}, 'gfleet_booking_cancel'],
    ['pickup', undefined, 'gfleet_booking_pickup'],
    ['return', undefined, 'gfleet_booking_return'],
  ];
  for (const [actionName, body, rpcName] of cases) {
    const response = await fetch(`${baseUrl}/api/bookings/${BOOKING_ID}/${actionName}`, {
      method: 'POST', headers: { Authorization: 'Bearer valid', ...(body ? { 'Content-Type': 'application/json' } : {}) },
      ...(body ? { body: JSON.stringify(body) } : {}),
    });
    assert.equal(response.status, 200);
    assert.equal(calls.at(-1).name, rpcName);
  }
  role = 'customer';
});

test('inactive profiles and sanitized transactional conflicts fail closed', async (t) => {
  calls = []; active = false; rpcError = null;
  server = createApiServer({ env: { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_ANON_KEY: 'public-key', BOOKING_ENGINE_ENABLED: 'true' }, fetchImpl: mockFetch });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
  t.after(() => { active = true; return new Promise((resolve) => server.close(resolve)); });
  const res = await fetch(`${baseUrl}/api/vehicles/${VEHICLE_ID}/availability?start_date=2027-01-01T09%3A00%3A00&end_date=2027-01-02T09%3A00%3A00`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(res.status, 403);
  active = true;
  rpcError = { code: '23P01', message: 'duplicate key / private database detail' };
  const conflict = await fetch(`${baseUrl}/api/vehicles/${VEHICLE_ID}/availability?start_date=2027-01-01T09%3A00%3A00&end_date=2027-01-02T09%3A00%3A00`, { headers: { Authorization: 'Bearer valid' } });
  assert.equal(conflict.status, 409);
  assert.equal((await conflict.text()).includes('private database detail'), false);
  active = true; rpcError = null;
});

test('migration statically declares exclusion/idempotency/RPC security and atomic history/audit writes', () => {
  const sql = fs.readFileSync('supabase/migrations/202611110001_booking_transaction_engine.sql', 'utf8');
  assert.match(sql, /EXCLUDE USING gist[\s\S]*?\(tsrange\(start_date, end_date, '\[\)'\)\) WITH &&/);
  assert.match(sql, /CREATE UNIQUE INDEX bookings_customer_idempotency_key_uq/);
  assert.match(sql, /\('BOOKINGS','booking_status'\)[\s\S]*?\('AUDIT_LOGS','new_values'\)[\s\S]*?AS required_columns\(table_name,column_name\)/);
  assert.match(sql, /booking migration preflight: required application column missing/);
  assert.match(sql, /CREATE OR REPLACE FUNCTION public\.gfleet_booking_create/);
  for (const action of ['approve', 'reject', 'cancel', 'pickup', 'return']) assert.match(sql, new RegExp(`gfleet_booking_${action}`));
  assert.match(sql, /SECURITY DEFINER SET search_path=''/);
  assert.match(sql, /enabled boolean NOT NULL DEFAULT false/);
  assert.match(sql, /INSERT INTO public\."BOOKING_STATUS_HISTORY"/);
  assert.match(sql, /INSERT INTO public\."AUDIT_LOGS"/);
  assert.match(sql, /REVOKE ALL ON FUNCTION public\.gfleet_booking_create[\s\S]*?FROM PUBLIC, anon, authenticated/);
  assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.gfleet_booking_create[\s\S]*?TO authenticated/);
});
