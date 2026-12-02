const { test } = require('node:test');
const assert = require('node:assert/strict');
const { GeofenceEngine } = require('./geofenceEngine.cjs');
const { normalizeTelemetryObservation } = require('./telemetryContract.cjs');
const { DurableGeofenceProcessor } = require('./durableProcessor.cjs');

const vehicleId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const geofenceId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const fence = {
  id: geofenceId, vehicleId, name: 'Service area', type: 'polygon', kind: 'permitted', active: true,
  coordinates: [[[0, 0], [.01, 0], [.01, .01], [0, .01], [0, 0]]],
};
const origin = Date.parse('2026-12-02T00:00:00.000Z');

function observation(sourceEventId, seconds, longitude, source = 'tracker', simulation = false) {
  return normalizeTelemetryObservation({
    sourceEventId, latitude: .005, longitude,
    observedAt: new Date(origin + seconds * 1000).toISOString(), accuracyMeters: 5,
  }, { vehicleId, source, sourceDeviceId: 'trusted-device-1', now: () => new Date(origin), simulation });
}

test('persists confirmed crossing transitions and incident through one atomic RPC payload', async () => {
  const calls = [];
  const processor = new DurableGeofenceProcessor({
    engine: new GeofenceEngine({ now: () => origin + 300000, staleAfterMs: 300000 }),
    persistObservation: async input => { calls.push(input); return { eventIds: ['event-id'], alertId: 'alert-id' }; },
  });
  processor.process({ observation: observation('inside-1', 1, .005), geofences: [fence] });
  processor.process({ observation: observation('inside-2', 2, .005), geofences: [fence] });
  processor.process({ observation: observation('outside-1', 32, .0103), geofences: [fence] });
  const result = await processor.process({ observation: observation('outside-2', 62, .0103), geofences: [fence] });
  assert.equal(result.engineResult.event, 'incident.created');
  assert.equal(calls.length, 1);
  assert.equal(calls[0].vehicleId, vehicleId);
  assert.equal(calls[0].source, 'tracker');
  assert.equal(calls[0].transitions.length, 1);
  assert.equal(calls[0].transitions[0].eventType, 'exit');
  assert.match(calls[0].transitions[0].idempotencyKey, /^[a-f0-9]{64}$/);
  assert.equal(calls[0].incident.action, 'create');
});

test('derives distinct transition identities for separate crossings and returns', async () => {
  const calls = [];
  const processor = new DurableGeofenceProcessor({
    engine: new GeofenceEngine({ now: () => origin + 300000, staleAfterMs: 300000 }),
    persistObservation: async input => { calls.push(input); return {}; },
  });
  const points = [
    ['i1', 1, .005], ['i2', 2, .005], ['o1', 32, .0103], ['o2', 62, .0103],
    ['r1', 92, .005], ['r2', 122, .005], ['o3', 152, .0103], ['o4', 182, .0103],
  ];
  for (const [id, seconds, longitude] of points) await processor.process({ observation: observation(id, seconds, longitude), geofences: [fence] });
  const exitKeys = calls.flatMap(call => call.transitions.map(item => item.idempotencyKey)).filter((_, index) => index % 2 === 0);
  assert.ok(calls.some(call => call.incident?.action === 'resolve'));
  assert.notEqual(exitKeys[0], exitKeys[1]);
});

test('rejects simulated observations and mismatched vehicle assignments without persistence', async () => {
  let writes = 0;
  const processor = new DurableGeofenceProcessor({
    engine: new GeofenceEngine({ now: () => origin + 300000, staleAfterMs: 300000 }),
    persistObservation: async () => { writes += 1; return {}; },
  });
  await assert.rejects(processor.process({ observation: observation('sim-1', 1, .005, 'simulation', true), geofences: [fence] }), /Simulation/);
  await assert.rejects(processor.process({ observation: observation('mismatch-1', 1, .005), geofences: [{ ...fence, vehicleId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' }] }), /assignment/);
  assert.equal(writes, 0);
});

test('retries the same observation after a persistence failure instead of losing an in-memory crossing', async () => {
  let calls = 0;
  const processor = new DurableGeofenceProcessor({
    engine: new GeofenceEngine({ now: () => origin + 300000, staleAfterMs: 300000 }),
    persistObservation: async payload => {
      calls += 1;
      if (calls === 1) throw new Error('database unavailable');
      return { stored: payload.transitions.length };
    },
  });
  const points = [['retry-i1', 1, .005], ['retry-i2', 2, .005], ['retry-o1', 32, .0103], ['retry-o2', 62, .0103]];
  for (const [id, seconds, longitude] of points.slice(0, 3)) await processor.process({ observation: observation(id, seconds, longitude), geofences: [fence] });
  await assert.rejects(processor.process({ observation: observation(...points[3]), geofences: [fence] }), /persistence/);
  const retried = await processor.process({ observation: observation(...points[3]), geofences: [fence] });
  assert.equal(calls, 2);
  assert.equal(retried.persistence.stored, 1);
  assert.equal(retried.engineResult.event, 'incident.created');
});

test('restores database active incidents after a worker restart and resolves after confirmed tracker return', async () => {
  const persisted = [];
  const processor = new DurableGeofenceProcessor({
    engine: new GeofenceEngine({ now: () => origin + 300000, staleAfterMs: 300000 }),
    loadActiveIncidents: async () => [{
      alert_id: 'saved-incident', vehicle_id: vehicleId, geofence_id: geofenceId,
      violation_type: 'permitted_area_exit', status: 'acknowledged', source: 'tracker', is_provisional: false,
      occurred_at: new Date(origin).toISOString(), latitude: .005, longitude: .0103,
      acknowledged_by: 'staff-1', acknowledged_at: new Date(origin + 10000).toISOString(),
    }],
    persistObservation: async payload => { persisted.push(payload); return {}; },
  });
  await processor.process({ observation: observation('return-1', 220, .005), geofences: [fence] });
  await processor.process({ observation: observation('return-2', 250, .005), geofences: [fence] });
  assert.equal(persisted.length, 1);
  assert.equal(persisted[0].incident.action, 'resolve');
  assert.equal(persisted[0].incident.status, 'resolved');
});
