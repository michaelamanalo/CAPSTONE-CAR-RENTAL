const { test } = require('node:test');
const assert = require('node:assert/strict');
const { normalizeTelemetryObservation, TrackingSourceSelector } = require('./telemetryContract.cjs');

const vehicleId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const now = Date.parse('2026-12-02T00:00:00.000Z');

test('telemetry contract trusts backend vehicle and source metadata, not client-supplied values', () => {
  const result = normalizeTelemetryObservation({
    vehicleId: 'spoofed', source: 'spoofed', sourceDeviceId: 'spoofed', sourceEventId: 'evt-1',
    latitude: 8.15, longitude: 125.12, speedKmh: 22, heading: 90, accuracyMeters: 8,
    observedAt: new Date(now - 1000).toISOString(), receivedAt: 'client-clock', simulation: true,
  }, {
    vehicleId, source: 'tracker', sourceDeviceId: 'provider-device', now: () => new Date(now),
  });
  assert.equal(result.vehicleId, vehicleId);
  assert.equal(result.provider, 'tracker');
  assert.equal(result.sourceDeviceId, 'provider-device');
  assert.equal(result.receivedAt, new Date(now).toISOString());
  assert.equal(result.simulation, false);
  assert.equal(result.speedKmh, 22);
});

test('telemetry validator rejects malformed coordinates, timestamps, and measurements', () => {
  const base = { sourceEventId: 'evt-1', latitude: 8, longitude: 125, observedAt: new Date(now).toISOString() };
  const context = { vehicleId, source: 'tracker', sourceDeviceId: 'device', now: () => now };
  assert.throws(() => normalizeTelemetryObservation({ ...base, latitude: 91 }, context), /coordinates/);
  assert.throws(() => normalizeTelemetryObservation({ ...base, observedAt: 'later' }, context), /time/);
  assert.throws(() => normalizeTelemetryObservation({ ...base, speedKmh: -1 }, context), /speedKmh/);
  assert.throws(() => normalizeTelemetryObservation(base, { ...context, vehicleId: 'untrusted' }), /vehicle UUID/);
});

test('source selector permits mobile fallback only for verified active booking and consent', () => {
  const mobileObservation = { observedAt: new Date(now - 1000).toISOString(), latitude: 8, longitude: 125, simulation: false };
  const selector = new TrackingSourceSelector();
  const denied = selector.select({ mobile: { observation: mobileObservation, assignmentVerified: true, bookingActive: true, sharingAuthorized: false }, now });
  assert.equal(denied.status, 'unavailable');
  const allowed = selector.select({ mobile: { observation: mobileObservation, assignmentVerified: true, bookingActive: true, sharingAuthorized: true }, now });
  assert.equal(allowed.source, 'mobile_fallback');
  assert.equal(allowed.provisional, true);
});

test('source selector prefers trackers and requires confirmed tracker resumption after fallback', () => {
  const selector = new TrackingSourceSelector({ trackerResumeConfirmations: 2 });
  const mobile = { observation: { observedAt: new Date(now - 1000).toISOString(), sourceEventId: 'm1' }, assignmentVerified: true, bookingActive: true, sharingAuthorized: true };
  assert.equal(selector.select({ mobile, now }).source, 'mobile_fallback');
  const tracker1 = { sourceEventId: 't1', observedAt: new Date(now - 1000).toISOString(), simulation: false };
  const tracker2 = { ...tracker1, sourceEventId: 't2' };
  assert.equal(selector.select({ tracker: tracker1, mobile, now }).source, 'mobile_fallback');
  const resumed = selector.select({ tracker: tracker2, mobile, now });
  assert.equal(resumed.source, 'tracker');
  assert.equal(resumed.provisional, false);
});

test('source selector reports stale or unavailable when no valid source is available', () => {
  const selector = new TrackingSourceSelector();
  assert.equal(selector.select({ now }).status, 'unavailable');
  const stale = { sourceEventId: 'old', observedAt: new Date(now - 500000).toISOString(), simulation: false };
  assert.equal(selector.select({ tracker: stale, now }).status, 'stale');
});
