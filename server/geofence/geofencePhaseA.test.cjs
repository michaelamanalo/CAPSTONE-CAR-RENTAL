const { test } = require('node:test');
const assert = require('node:assert/strict');
const { GeofenceEngine, contains, validateGeofence } = require('./geofenceEngine.cjs');
const { NotificationDispatcher } = require('./notificationDispatcher.cjs');
const { DEMO_GEOFENCE, DEMO_VEHICLE, GeofenceSimulator } = require('./simulator.cjs');
const { createApiServer } = require('../../server.js');

const square = { id: 'fence-1', name: 'Test', type: 'polygon', kind: 'permitted', coordinates: [[[0, 0], [1, 0], [1, 1], [0, 1], [0, 0]]] };
let clock = Date.parse('2026-11-30T08:00:00Z');
const point = (latitude, longitude, seconds = 0, extras = {}) => ({ latitude, longitude, timestamp: new Date(clock + seconds * 1000).toISOString(), ...extras });
const engine = () => new GeofenceEngine({ confirmationPoints: 2, staleAfterMs: 60_000, now: () => clock });

test('polygon containment uses GeoJSON longitude/latitude order', () => {
  assert.equal(contains(square, point(.5, .5)), true);
  assert.equal(contains(square, point(1.5, .5)), false);
});

test('MultiPolygon containment preserves disconnected areas and holes and covers polygon boundaries', () => {
  const separated = {
    id: 'multi-fence', name: 'Province', type: 'MultiPolygon', kind: 'permitted', coordinates: [
      [[[0, 0], [1, 0], [1, 1], [0, 1], [0, 0]], [[.2, .2], [.4, .2], [.4, .4], [.2, .4], [.2, .2]]],
      [[[2, 0], [3, 0], [3, 1], [2, 1], [2, 0]]],
    ],
  };
  assert.equal(contains(separated, point(.6, .6)), true);
  assert.equal(contains(separated, point(.3, .3)), false);
  assert.equal(contains(separated, point(.3, .2)), true);
  assert.equal(contains(separated, point(.5, 2)), true);
  assert.equal(contains(separated, point(.5, 1)), true);
  assert.equal(contains(separated, point(1.5, 1.5)), false);
  assert.equal(validateGeofence(separated).valid, true);
});

test('validates polygon geometry and rejects open rings and self-crossing shapes', () => {
  assert.deepEqual(validateGeofence(square), { valid: true });
  assert.equal(validateGeofence({ ...square, coordinates: [[[0, 0], [1, 0], [0, 1]]] }).valid, false);
  assert.equal(validateGeofence({ ...square, coordinates: [[[0, 0], [1, 1], [0, 1], [1, 0], [0, 0]]] }).valid, false);
});

test('overlapping permitted areas are combined as one allowed region for a vehicle', () => {
  const second = { ...square, id: 'fence-2', coordinates: [[[0.4, 0.4], [1.4, 0.4], [1.4, 1.4], [0.4, 1.4], [0.4, 0.4]]] };
  const instance = engine();
  instance.evaluateVehicle({ vehicleId: 'v-overlap', geofences: [square, second], point: point(.5, .5, 1) });
  const overlapPoint = instance.evaluateVehicle({ vehicleId: 'v-overlap', geofences: [square, second], point: point(.5, 1.2, 2) });
  assert.equal(overlapPoint.event, 'position.confirmed');
  assert.equal(overlapPoint.insidePermitted, true);
  instance.evaluateVehicle({ vehicleId: 'v-overlap', geofences: [square, second], point: point(1.8, 1.8, 3) });
  const breach = instance.evaluateVehicle({ vehicleId: 'v-overlap', geofences: [square, second], point: point(1.9, 1.9, 4) });
  assert.equal(breach.event, 'incident.created');
  assert.deepEqual(breach.incident.geofenceIds, ['fence-1', 'fence-2']);
});

test('circle containment and the boundary jitter buffer work in meters', () => {
  const circle = {
  id: 'circle-1',
  name: 'Test Circle Geofence',
  type: 'circle',
  center: { latitude: 0, longitude: 0 },
  radiusMeters: 100,
  kind: 'permitted'
};
  assert.equal(contains(circle, { latitude: 0, longitude: 0, timestamp: point(0, 0, 1).timestamp }), true);
  const instance = engine();
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, 1.00005, 1) }).ignored, 'boundary_jitter');
});

test('requires confirmed crossing, emits one active incident, and resolves only after return', () => {
  const instance = engine();
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, .5, 1) }).pending, true);
  const firstExit = instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, 1.2, 2) });
  assert.equal(firstExit.pending, true);
  const breach = instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, 1.3, 3) });
  assert.equal(breach.event, 'incident.created');
  assert.equal(breach.incident.status, 'active');
  assert.equal(breach.incident.violationType, 'permitted_area_exit');
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, 1.4, 4) }).incident.id, breach.incident.id);
  const returned = instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, .5, 5) });
  assert.equal(returned.pending, true);
  const resolved = instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.6, .5, 6) });
  assert.equal(resolved.event, 'vehicle.returned');
  assert.equal(resolved.incident.status, 'resolved');
  assert.equal(instance.incidents.length, 1);
});

test('jitter, repeated updates, invalid, missing, stale, and out-of-order points do not create incidents', () => {
  const instance = engine();
  const jitter = point(.5, 1.001, 1);
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: jitter, updateId: 'u1' }).pending, true);
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: jitter, updateId: 'u1' }).ignored, 'duplicate_update');
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, 1.2, 0) }).ignored, 'out_of_order_update');
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: { latitude: 91, longitude: 0, timestamp: point(0,0,2).timestamp } }).ignored, 'missing_or_invalid_gps');
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: null }).ignored, 'missing_or_invalid_gps');
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, 1.2, -100) }).ignored, 'stale_gps');
  assert.equal(instance.evaluate({ vehicleId: 'v1', geofence: square, point: point(.5, 1.2, 100) }).ignored, 'future_gps');
  assert.equal(instance.incidents.length, 0);
});

test('rejects poor accuracy and implausible tracker jumps; phone-derived incidents stay provisional', () => {
  const instance = engine();
  assert.equal(instance.evaluateVehicle({ vehicleId: 'quality', geofences: [square], point: point(.5, .5, 1, { source: 'tracker', accuracyMeters: 500 }) }).ignored, 'poor_gps_accuracy');
  instance.evaluateVehicle({ vehicleId: 'quality', geofences: [square], point: point(.5, .5, 2, { source: 'tracker' }) });
  assert.equal(instance.evaluateVehicle({ vehicleId: 'quality', geofences: [square], point: point(.5, 1.2, 3, { source: 'tracker' }) }).ignored, 'implausible_position_jump');
  const phone = engine();
  phone.evaluate({ vehicleId: 'phone', geofence: square, point: point(.5, 1.0002, 1, { source: 'mobile_fallback' }) });
  const violation = phone.evaluate({ vehicleId: 'phone', geofence: square, point: point(.5, 1.0003, 2, { source: 'mobile_fallback' }) });
  assert.equal(violation.event, 'incident.created');
  assert.equal(violation.incident.provisional, true);
});

test('emits confirmed per-fence exit and entry transitions while permitted areas remain a union', () => {
  const instance = engine();
  const second = { ...square, id: 'fence-2', coordinates: [[[.4, .4], [1.4, .4], [1.4, 1.4], [.4, 1.4], [.4, .4]]] };
  instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(.5, .5, 1, { sourceEventId: 'p1' }) });
  instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(.5, .5, 2, { sourceEventId: 'p2' }) });
  instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(.5, 1.2, 3, { sourceEventId: 'p3' }) });
  const leaveFirst = instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(.5, 1.2, 4, { sourceEventId: 'p4' }) });
  assert.deepEqual(leaveFirst.transitions.map(item => [item.geofenceId, item.eventType]), [['fence-1', 'exit']]);
  assert.equal(leaveFirst.event, 'position.confirmed');
  instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(1.8, 1.8, 5, { sourceEventId: 'p5' }) });
  const leaveUnion = instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(1.8, 1.8, 6, { sourceEventId: 'p6' }) });
  assert.deepEqual(leaveUnion.transitions.map(item => [item.geofenceId, item.eventType]), [['fence-2', 'exit']]);
  assert.equal(leaveUnion.event, 'incident.created');
  instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(.5, 1.2, 7, { sourceEventId: 'p7' }) });
  const returnUnion = instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(.5, 1.2, 8, { sourceEventId: 'p8' }) });
  assert.deepEqual(returnUnion.transitions.map(item => [item.geofenceId, item.eventType]), [['fence-2', 'entry']]);
  assert.equal(returnUnion.event, 'vehicle.returned');
  instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(1.8, 1.8, 9, { sourceEventId: 'p9' }) });
  const laterExit = instance.evaluateVehicle({ vehicleId: 'transition-v', geofences: [square, second], point: point(1.8, 1.8, 10, { sourceEventId: 'p10' }) });
  assert.equal(laterExit.transitions[0].eventType, 'exit');
  assert.equal(laterExit.transitions[0].sourceEventId, 'p10');
});

test('mobile fallback cannot corroborate an incident or resolve it without tracker evidence', () => {
  const instance = new GeofenceEngine({ confirmationPoints: 2, staleAfterMs: 300_000, now: () => clock + 300_000 });
  const smallFence = { id: 'small-fence', name: 'Small', type: 'polygon', kind: 'permitted', coordinates: [[[0, 0], [.01, 0], [.01, .01], [0, .01], [0, 0]]] };
  instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .005, 1, { source: 'mobile_fallback' }) });
  instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .005, 2, { source: 'mobile_fallback' }) });
  instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .0103, 32, { source: 'mobile_fallback' }) });
  const provisional = instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .0103, 62, { source: 'mobile_fallback' }) });
  assert.equal(provisional.event, 'incident.created');
  assert.equal(provisional.incident.provisional, true);
  instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .005, 92, { source: 'mobile_fallback' }) });
  const phoneReturn = instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .005, 122, { source: 'mobile_fallback' }) });
  assert.equal(phoneReturn.event, 'position.updated');
  assert.equal(phoneReturn.incident.status, 'active');
  instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .0103, 152, { source: 'tracker' }) });
  const corroborated = instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .0103, 182, { source: 'tracker' }) });
  assert.equal(corroborated.event, 'incident.confirmed');
  assert.equal(corroborated.incident.provisional, false);
  instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .005, 212, { source: 'tracker' }) });
  const resolved = instance.evaluateVehicle({ vehicleId: 'mobile-lifecycle', geofences: [smallFence], point: point(.005, .005, 242, { source: 'tracker' }) });
  assert.equal(resolved.event, 'vehicle.returned');
  assert.equal(resolved.incident.status, 'resolved');
});

test('restricted geofence entry is a violation and acknowledgement does not resolve it', () => {
  const instance = engine();
  const restricted = { ...square, kind: 'restricted' };
  instance.evaluate({ vehicleId: 'v2', geofence: restricted, point: point(1.5, 1.5, 1) });
  instance.evaluate({ vehicleId: 'v2', geofence: restricted, point: point(.5, .5, 2) });
  const breach = instance.evaluate({ vehicleId: 'v2', geofence: restricted, point: point(.6, .6, 3) });
  assert.equal(breach.incident.violationType, 'restricted_area_entry');
  const acknowledged = instance.acknowledge(breach.incident.id, { id: 'staff-1', role: 'staff' });
  const customerId = 'demo-customer-01';
  assert.equal(acknowledged.status, 'active');
  assert.throws(() => instance.acknowledge(breach.incident.id, { id: 'customer-1', role: 'customer' }), /authorized staff/);
});

test('notification dispatcher limits web and mobile targets and prevents duplicate sends', async () => {
  const dispatcher = new NotificationDispatcher();
  const incident = { id: 'incident-1', violationType: 'permitted_area_exit' };
  const event = { id: 'event-1', type: 'incident.created', incident };
  const context = {
    staffRecipients: [{ id: 'admin-1', role: 'admin' }, { id: 'staff-1', role: 'staff' }, { id: 'customer-2', role: 'customer' }, { id: 'inactive-staff', role: 'staff', active: false }],
    booking: { status: 'Active', customerId: 'customer-1' }, customer: { id: 'customer-1', role: 'customer', active: true }, vehicle: { label: 'Demo SUV', plate: 'DEMO-9' },
  };
  const first = await dispatcher.dispatch(event, context);
  assert.equal(first.filter(item => item.channel === 'web').length, 2);
  assert.equal(first.filter(item => item.channel === 'mobile').length, 1);
  assert.ok(first.every(item => item.demo && item.label === 'DEMO' && item.status === 'sent'));
  assert.equal(first.find(item => item.channel === 'mobile').recipientId, 'customer-1');
  assert.equal((await dispatcher.dispatch(event, context)).length, 0);
  assert.equal(dispatcher.queue.length, 3);
  const wrongBooking = await dispatcher.dispatch({ ...event, incident: { ...incident, id: 'incident-2' } }, { ...context, booking: { status: 'Completed', customerId: 'customer-1' } });
  assert.equal(wrongBooking.filter(item => item.channel === 'mobile').length, 0);
});

test('dispatcher retries transient mock failures and exposes its reminder policy setting', async () => {
  let attempts = 0;
  const provider = { send: async notice => { attempts += 1; if (attempts < 3) throw new Error('temporary demo failure'); return { ...notice, status: 'sent', attempts, deliveryResult: 'mock_accepted' }; } };
  const dispatcher = new NotificationDispatcher({ webProvider: provider, maxAttempts: 3, escalationPolicy: { remindersEnabled: true, reminderAfterMs: 60_000 } });
  const incident = { id: 'retry-incident', violationType: 'permitted_area_exit' };
  const deliveries = await dispatcher.dispatch({ id: 'retry-event', type: 'incident.created', incident }, { staffRecipients: [{ id: 'staff', role: 'staff' }] });
  assert.equal(deliveries[0].attempts, 3);
  assert.equal(dispatcher.queue[0].status, 'sent');
  assert.equal(dispatcher.escalationPolicy.reminderAfterMs, 60_000);
});

test('simulator produces DEMO web and customer previews and return event', async () => {
  const simulator = new GeofenceSimulator();
  await simulator.step('exit');
  let state = simulator.state();
  assert.equal(state.incidents.length, 1);
  assert.equal(state.notifications.filter(item => item.channel === 'mobile').length, 1);
  assert.ok(state.notifications.every(item => item.demo && item.label === 'DEMO'));
  await simulator.step('acknowledge');
  assert.equal(simulator.state().incidents[0].status, 'active');
  await simulator.step('return');
  state = simulator.state();
  assert.equal(state.incidents[0].status, 'resolved');
  assert.ok(state.notifications.some(item => item.eventType === 'vehicle.returned'));
  assert.ok(state.notifications.every(item => item.channel !== 'mobile' || item.recipientId === 'demo-customer-01'));
  assert.deepEqual(state.events.filter(item => ['incident.created', 'incident.acknowledged', 'vehicle.returned', 'incident.resolved'].includes(item.type)).map(item => item.type), ['incident.created', 'incident.acknowledged', 'vehicle.returned', 'incident.resolved']);
  assert.ok(DEMO_GEOFENCE && DEMO_VEHICLE);
});

async function withServer(env, callback) {
  const server = createApiServer({ env, fetchImpl: async () => { throw new Error('Simulation must not call Supabase.'); } });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  try { await callback(`http://127.0.0.1:${server.address().port}`); }
  finally { await new Promise(resolve => server.close(resolve)); }
}

test('simulator API is disabled by default and always locked out of production', async () => {
  await withServer({ GFLEET_ENV: 'staging' }, async base => {
    const response = await fetch(`${base}/api/geofence-simulator/state`);
    assert.equal(response.status, 404);
  });
  await withServer({ GFLEET_ENV: 'production', NODE_ENV: 'production', GFLEET_GEOFENCE_SIMULATION_ENABLED: 'true' }, async base => {
    const response = await fetch(`${base}/api/geofence-simulator/state`);
    assert.equal(response.status, 404);
  });
});

test('enabled simulator API is ephemeral and returns the full simulated notification flow', async () => {
  await withServer({ GFLEET_ENV: 'staging', NODE_ENV: 'test', GFLEET_GEOFENCE_SIMULATION_ENABLED: 'true' }, async base => {
    const step = await fetch(`${base}/api/geofence-simulator/step`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ action: 'exit' }) });
    assert.equal(step.status, 200);
    const data = (await step.json()).data;
    assert.equal(data.incidents[0].demo, true);
    assert.equal(data.notifications.find(item => item.channel === 'mobile').label, 'DEMO');
    const reset = await fetch(`${base}/api/geofence-simulator/reset`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    assert.equal((await reset.json()).data.incidents.length, 0);
  });
});
