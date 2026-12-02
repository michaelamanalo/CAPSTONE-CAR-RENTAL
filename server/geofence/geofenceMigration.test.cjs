const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const docs = path.join(__dirname, '..', '..', 'docs');
const migrationPath = path.join(docs, 'GFLEET_PHASE_B3_STAGING_MIGRATION.sql');
const preflightPath = path.join(docs, 'GFLEET_PHASE_B3_PREFLIGHT.sql');
const verificationPath = path.join(docs, 'GFLEET_PHASE_B3_POSTFLIGHT.sql');
const rollbackPath = path.join(docs, 'GFLEET_PHASE_B3_ROLLBACK.md');

test('review-only migration extends only geofence alert, event, and notification persistence', () => {
  const sql = fs.readFileSync(migrationPath, 'utf8');
  assert.match(sql, /BEGIN;/i);
  assert.match(sql, /ALTER TABLE public\."GEOFENCE_EVENTS"[\s\S]+?ADD COLUMN IF NOT EXISTS idempotency_key text/i);
  assert.match(sql, /ALTER TABLE public\."FLEET_ALERTS"[\s\S]+?ADD COLUMN IF NOT EXISTS geofence_id uuid/i);
  assert.match(sql, /ADD COLUMN IF NOT EXISTS source text/i);
  assert.match(sql, /ADD COLUMN IF NOT EXISTS is_provisional boolean/i);
  assert.match(sql, /ALTER TABLE public\."NOTIFICATIONS" ADD COLUMN IF NOT EXISTS idempotency_key text/i);
  assert.doesNotMatch(sql, /ALTER TABLE public\."BOOKINGS"/i);
  assert.match(sql, /GEOFENCE_EVENTS[^;]+event_type[^;]+IN\s*\('entry',\s*'exit'\)/is);
});

test('migration idempotency constraints suppress retries while allowing later resolved incidents', () => {
  const sql = fs.readFileSync(migrationPath, 'utf8');
  assert.match(sql, /UNIQUE INDEX[^;]+GEOFENCE_EVENTS[^;]+idempotency_key[^;]+WHERE idempotency_key IS NOT NULL/is);
  assert.match(sql, /UNIQUE INDEX[^;]+FLEET_ALERTS[^;]+idempotency_key[^;]+WHERE idempotency_key IS NOT NULL/is);
  assert.match(sql, /UNIQUE INDEX[^;]+FLEET_ALERTS[^;]+vehicle_id[^;]+status IN \('open', 'acknowledged'\)/is);
  assert.match(sql, /pg_advisory_xact_lock[^;]+v_vehicle_id/is);
  assert.match(sql, /UNIQUE INDEX[^;]+NOTIFICATIONS[^;]+idempotency_key[^;]+WHERE idempotency_key IS NOT NULL/is);
  assert.match(sql, /ON CONFLICT/i);
});

test('processing RPC is worker-only and staff RPCs derive actor from authenticated identity', () => {
  const sql = fs.readFileSync(migrationPath, 'utf8');
  assert.match(sql, /gfleet_geofence_process_observation[\s\S]+?SECURITY DEFINER[\s\S]+?SET search_path = ''[\s\S]+?SET row_security = off/i);
  assert.match(sql, /auth\.jwt\(\)->>'role'\s+IS DISTINCT FROM\s+'service_role'/i);
  assert.match(sql, /REVOKE ALL ON FUNCTION public\.gfleet_geofence_process_observation[\s\S]+?FROM PUBLIC, anon, authenticated/i);
  assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.gfleet_geofence_process_observation[\s\S]+?TO service_role/i);
  assert.match(sql, /gfleet_geofence_worker_active_incidents[\s\S]+?TO service_role/i);
  assert.match(sql, /status IN \('open', 'acknowledged'\) AND is_provisional IS FALSE/is);
  assert.match(sql, /GEOFENCE_INCIDENT_ACKNOWLEDGED/i);
  assert.match(sql, /auth\.uid\(\)/i);
  assert.match(sql, /gfleet_geofence_incident_acknowledge[\s\S]+?FROM PUBLIC, anon/i);
});

test('customer notifications fail closed on ambiguous active bookings and provisional phone samples', () => {
  const sql = fs.readFileSync(migrationPath, 'utf8');
  assert.match(sql, /booking_status::text\s*=\s*'Active'/i);
  assert.match(sql, /actual_return_at\s+IS\s+NULL/i);
  assert.match(sql, /v_booking_count\s*=\s*1/i);
  assert.match(sql, /NOT\s+v_is_provisional/i);
  assert.match(sql, /GEOFENCE_NOTIFICATION_OUTBOX/i);
});

test('preflight and postflight assert staging-only schema, grants, RLS, roles, RPCs, and default-off switch', () => {
  const preflight = fs.readFileSync(preflightPath, 'utf8');
  const verification = fs.readFileSync(verificationPath, 'utf8');
  assert.match(preflight, /current_database/i);
  assert.match(preflight, /GEOFENCE_EVENTS/i);
  assert.match(preflight, /FLEET_ALERTS/i);
  assert.match(preflight, /NOTIFICATIONS/i);
  assert.match(preflight, /rls/i);
  assert.match(verification, /idempotency_key/i);
  assert.match(verification, /GEOFENCE_NOTIFICATION_OUTBOX/i);
  assert.match(verification, /enabled IS FALSE/i);
  assert.match(fs.readFileSync(rollbackPath, 'utf8'), /feature switch/i);
});
