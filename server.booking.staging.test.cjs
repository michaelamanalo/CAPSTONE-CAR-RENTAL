const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
// This opt-in harness reads only the dedicated staging file; it never loads
// .env.server or .env.local. Only explicitly staging-prefixed process
// overrides are accepted for test credentials and staging connection details.
let stagingFileEnv = {};
try {
  stagingFileEnv = require('dotenv').parse(fs.readFileSync(path.join(__dirname, '.env.staging.local')));
} catch {
  // Missing staging setup causes the suite to skip below; no other env file is tried.
}
const { createApiServer } = require('./server');

// This suite creates persistent disposable-stage bookings. The explicit project
// marker, URL/ref match, and dedicated GFLEET_STAGING_* variables are required.
// It never reads or uses a service-role key.
const stage = {
  disposable: process.env.GFLEET_STAGING_DISPOSABLE || stagingFileEnv.GFLEET_STAGING_DISPOSABLE,
  url: process.env.GFLEET_STAGING_SUPABASE_URL || stagingFileEnv.SUPABASE_URL,
  projectRef: process.env.GFLEET_STAGING_PROJECT_REF || stagingFileEnv.GFLEET_STAGING_PROJECT_REF,
  apiKey: process.env.GFLEET_STAGING_PUBLISHABLE_KEY || process.env.GFLEET_STAGING_ANON_KEY || stagingFileEnv.SUPABASE_PUBLISHABLE_KEY || stagingFileEnv.SUPABASE_ANON_KEY,
  admin: process.env.GFLEET_STAGING_ADMIN_TOKEN || stagingFileEnv.GFLEET_STAGING_ADMIN_TOKEN,
  staff: process.env.GFLEET_STAGING_STAFF_TOKEN || stagingFileEnv.GFLEET_STAGING_STAFF_TOKEN,
  customerA: process.env.GFLEET_STAGING_CUSTOMER_A_TOKEN || stagingFileEnv.GFLEET_STAGING_CUSTOMER_A_TOKEN,
  customerB: process.env.GFLEET_STAGING_CUSTOMER_B_TOKEN || stagingFileEnv.GFLEET_STAGING_CUSTOMER_B_TOKEN,
  inactive: process.env.GFLEET_STAGING_INACTIVE_TOKEN || stagingFileEnv.GFLEET_STAGING_INACTIVE_TOKEN,
  unlinked: process.env.GFLEET_STAGING_UNLINKED_TOKEN || stagingFileEnv.GFLEET_STAGING_UNLINKED_TOKEN,
  vehicleId: process.env.GFLEET_STAGING_VEHICLE_ID || stagingFileEnv.GFLEET_STAGING_VEHICLE_ID,
};
const required = ['url','projectRef','apiKey','admin','staff','customerA','customerB','inactive','unlinked','vehicleId'];
const projectMatches = (() => {
  try { return new URL(stage.url).hostname.split('.')[0] === stage.projectRef; } catch { return false; }
})();
const enabled = stage.disposable === 'YES' && projectMatches && required.every((key) => Boolean(stage[key]));
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

test('authenticated booking engine staging acceptance (creates durable test bookings)', { skip: !enabled && 'requires explicit disposable staging marker, matching Supabase project ref, anon key, fixture tokens, and vehicle id' }, async (t) => {
  assert.match(stage.vehicleId, uuidPattern, 'staging vehicle ID must be UUID');
  const server = createApiServer({
    env: {
      GFLEET_ENV: 'staging',
      GFLEET_STAGING_PROJECT_REF: stage.projectRef,
      SUPABASE_URL: stage.url,
      ...(stage.apiKey.startsWith('sb_publishable_')
        ? { SUPABASE_PUBLISHABLE_KEY: stage.apiKey }
        : { SUPABASE_ANON_KEY: stage.apiKey }),
      BOOKING_ENGINE_ENABLED: 'true',
    },
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const api = `http://127.0.0.1:${server.address().port}`;
  const get = (path, token) => fetch(`${api}${path}`, { headers: { Authorization: `Bearer ${token}` } });
  const post = (path, token, body, key) => fetch(`${api}${path}`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
      ...(key ? { 'Idempotency-Key': key } : {}),
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  const result = async (response) => ({ status: response.status, body: await response.json().catch(() => ({})) });

  // Real access tokens validate Supabase Auth + linked profile resolution.
  for (const [token, expectedRole] of [[stage.admin,'admin'],[stage.staff,'staff'],[stage.customerA,'customer'],[stage.customerB,'customer']]) {
    const session = await result(await get('/api/session', token));
    assert.equal(session.status, 200);
    assert.equal(session.body.data.role, expectedRole);
  }
  for (const token of [stage.inactive,stage.unlinked]) {
    const session = await result(await get('/api/session', token));
    assert.equal(session.status, 403);
  }

  // Existing Phase 1 reads still work with authenticated admin/staff accounts.
  assert.equal((await get('/api/vehicles?limit=100',stage.admin)).status, 200);
  assert.equal((await get('/api/vehicles?limit=100',stage.staff)).status, 200);
  assert.equal((await get('/api/bookings?limit=100',stage.admin)).status, 200);
  assert.equal((await get('/api/bookings?limit=100',stage.staff)).status, 200);
  assert.equal((await get('/api/staff?limit=100',stage.admin)).status, 200);
  assert.equal((await get('/api/alerts?limit=100',stage.staff)).status, 200);
  assert.equal((await get('/api/fleet/locations?limit=100',stage.staff)).status, 200);
  assert.equal((await get('/api/vehicles?limit=100',stage.customerA)).status, 403);

  const vehicles = (await result(await get('/api/vehicles?limit=100',stage.staff))).body.data || [];
  const vehicle = vehicles.find((item) => item.vehicle_id === stage.vehicleId);
  assert.ok(vehicle, 'fixture vehicle must be visible to staff');
  const oneDay = 86_400_000;
  const addDays = (value, amount) => {
    const d = new Date(`${value.slice(0,10)}T00:00:00Z`);
    d.setUTCDate(d.getUTCDate()+amount);
    return `${d.toISOString().slice(0,10)}T10:00:00`;
  };
  const dateLabel = (dayOffset) => {
    const d = new Date(Date.now() + dayOffset * oneDay);
    return `${d.toISOString().slice(0,10)}T10:00:00`;
  };
  let start; let end;
  for (let day = 400; day <= 4000; day += 17) {
    start = dateLabel(day);
    end = dateLabel(day + 1);
    const q = new URLSearchParams({start_date:start,end_date:end});
    const availability = await result(await get(`/api/vehicles/${stage.vehicleId}/availability?${q}`,stage.customerA));
    if (availability.status === 200 && availability.body.data?.available === true) break;
    start = undefined;
  }
  assert.ok(start, 'could not find a free one-day test interval on fixture vehicle');
  const adjacentStart = addDays(start,1);
  const adjacentEnd = addDays(start,2);
  const newBooking = async (from, to) => {
    const key = `stage-${randomUUID()}`;
    const out = await result(await post('/api/bookings',stage.customerA,{vehicle_id:stage.vehicleId,start_date:from,end_date:to},key));
    assert.equal(out.status,201);
    return { id:out.body.data.booking_id, key, from, to, totalAmount:Number(out.body.data.total_amount) };
  };

  // Trusted price: exact one-day interval equals the DB vehicle rate.
  const first = await newBooking(start,end);
  assert.equal(first.totalAmount, Number(vehicle.rental_rate_per_day));
  const replay = await result(await post('/api/bookings',stage.customerA,{vehicle_id:stage.vehicleId,start_date:start,end_date:end},first.key));
  assert.equal(replay.status,200);
  assert.equal(replay.body.meta.replayed,true);
  assert.equal(replay.body.data.booking_id,first.id);
  const keyReuse = await result(await post('/api/bookings',stage.customerA,{vehicle_id:stage.vehicleId,start_date:adjacentStart,end_date:adjacentEnd},first.key));
  assert.equal(keyReuse.status,409);

  // Customer B's own booking list must not disclose customer A's booking.
  const customerBBookings = await result(await get('/api/bookings?limit=100',stage.customerB));
  assert.equal(customerBBookings.status,200);
  assert.equal((customerBBookings.body.data || []).some((row) => row.booking_id === first.id),false);
  assert.equal((await post(`/api/bookings/${first.id}/cancel`,stage.customerB,{reason:'not owner'})).status,404);
  assert.equal((await post(`/api/bookings/${first.id}/approve`,stage.customerA)).status,403);

  // Direct REST writes remain denied for a real customer JWT.
  for (const table of ['BOOKINGS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS','USERS','VEHICLE']) {
    const directWrite = await fetch(`${stage.url.replace(/\/+$/,'')}/rest/v1/${table}`,{
      method:'POST',
      headers:{apikey:stage.apiKey,Authorization:`Bearer ${stage.customerA}`,'Content-Type':'application/json',Prefer:'return=minimal'},
      body:JSON.stringify(table==='BOOKINGS'
        ? {customer_id:'00000000-0000-4000-8000-000000000001',vehicle_id:stage.vehicleId,start_date:start,end_date:end,total_amount:1,booking_status:'Approved',created_at:start}
        : {}),
    });
    assert.ok([401,403].includes(directWrite.status), `direct ${table} write must be denied by grants`);
  }

  // Two simultaneous overlapping approvals must have one winner only.
  const overlapA = await newBooking(start,end);
  const overlapB = await newBooking(start,end);
  const approvals = await Promise.all([overlapA,overlapB].map((b) => post(`/api/bookings/${b.id}/approve`,stage.staff)));
  const approvalStatuses = approvals.map((r) => r.status).sort((a,b) => a-b);
  assert.deepEqual(approvalStatuses,[200,409]);
  const winnerIndex = approvals[0].status === 200 ? 0 : 1;
  const winner = [overlapA,overlapB][winnerIndex];
  const loser = [overlapA,overlapB][1-winnerIndex];

  // A half-open adjacent interval is allowed by the exclusion constraint.
  const adjacent = await newBooking(adjacentStart,adjacentEnd);
  assert.equal((await post(`/api/bookings/${adjacent.id}/approve`,stage.staff)).status,200);
  assert.equal((await post(`/api/bookings/${winner.id}/pickup`,stage.staff)).status,200);
  assert.equal((await post(`/api/bookings/${winner.id}/return`,stage.admin)).status,200);
  assert.equal((await post(`/api/bookings/${winner.id}/cancel`,stage.staff,{reason:'terminal state'})).status,409);
  assert.equal((await post(`/api/bookings/${loser.id}/reject`,stage.staff,{reason:'Staging concurrency loser'})).status,200);
  assert.equal((await post(`/api/bookings/${first.id}/cancel`,stage.customerA,{reason:'Staging test cleanup'})).status,200);

  const adminCreate = await newBooking(addDays(start,2),addDays(start,3));
  assert.equal((await post(`/api/bookings/${adminCreate.id}/approve`,stage.admin)).status,200);
  assert.equal((await post(`/api/bookings/${adminCreate.id}/pickup`,stage.customerA)).status,403);
});
