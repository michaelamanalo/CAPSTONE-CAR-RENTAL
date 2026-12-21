'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const sql = fs.readFileSync(path.join(__dirname, '..', '..', 'docs', 'GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql'), 'utf8');
const dryRun = fs.readFileSync(path.join(__dirname, '..', '..', 'tools', 'run-gfleet-booking-geofence-dry-run.ps1'), 'utf8');
const integration = fs.readFileSync(path.join(__dirname, '..', '..', 'supabase', 'tests', 'gfleet_booking_geofence_integration.sql'), 'utf8');
const concurrency = fs.readFileSync(path.join(__dirname, '..', '..', 'tools', 'run-gfleet-booking-geofence-concurrency.ps1'), 'utf8');
const integrationRunner = fs.readFileSync(path.join(__dirname, '..', '..', 'tools', 'run-gfleet-booking-geofence-integration.ps1'), 'utf8');
const concurrencyRunner = fs.readFileSync(path.join(__dirname, '..', '..', 'tools', 'run-gfleet-booking-geofence-concurrency.ps1'), 'utf8');
const fixtureRunnerPath = path.join(__dirname, '..', '..', 'tools', 'prepare-gfleet-booking-geofence-fixtures.ps1');
const fixtureBoundaryHelperPath = path.join(__dirname, '..', '..', 'tools', 'get-gfleet-booking-geofence-fixture-boundaries.cjs');
const fixtureRunner = fs.existsSync(fixtureRunnerPath) ? fs.readFileSync(fixtureRunnerPath, 'utf8') : '';
const fixtureBoundaryHelper = fs.existsSync(fixtureBoundaryHelperPath) ? fs.readFileSync(fixtureBoundaryHelperPath, 'utf8') : '';
const serverGeofenceTests = fs.readFileSync(path.join(__dirname, '..', '..', 'server.geofence.test.cjs'), 'utf8');
const catalogExport = fs.readFileSync(path.join(__dirname, '..', '..', 'docs', 'migration-preparation', 'GFLEET_PHASE_2_STAGING_READ_ONLY_CATALOG_EXPORT.sql'), 'utf8');
const readinessReport = fs.readFileSync(path.join(__dirname, '..', '..', 'docs', 'GFLEET_PHASE_2_DEPLOYMENT_READINESS.md'), 'utf8');
const reconciliationReport = fs.readFileSync(path.join(__dirname, '..', '..', 'docs', 'GFLEET_PHASE_2_MIGRATION_RECONCILIATION.md'), 'utf8');
const liveFunctionCapture = fs.readFileSync(path.join(__dirname, '..', '..', 'docs', 'migration-preparation', 'GFLEET_OWNER_VERIFIED_LIVE_FUNCTION_SOURCE.md'), 'utf8');
const candidateHistoryPatchPath = path.join(__dirname, '..', '..', 'docs', 'migration-preparation', 'GFLEET_PRESERVE_BOUNDARY_CANDIDATE_HISTORY_DISPOSABLE_REVIEW_ONLY.sql');
const candidateHistoryRollbackPath = path.join(__dirname, '..', '..', 'docs', 'migration-preparation', 'GFLEET_PRESERVE_BOUNDARY_CANDIDATE_HISTORY_ROLLBACK_TEMPLATE.sql');
const candidateHistoryPatch = fs.existsSync(candidateHistoryPatchPath) ? fs.readFileSync(candidateHistoryPatchPath, 'utf8') : '';
const candidateHistoryRollback = fs.existsSync(candidateHistoryRollbackPath) ? fs.readFileSync(candidateHistoryRollbackPath, 'utf8') : '';

test('migration leaves pickup ungated while disabled and gates only the authorized pickup RPC when enabled', () => {
  assert.match(sql, /enabled boolean NOT NULL DEFAULT false/);
  assert.match(sql, /gfleet_booking_pickup[\s\S]*?IF coalesce\(v_enabled,false\) THEN[\s\S]*?GFLEET_GEOFENCE_ASSIGNMENT_MISSING[\s\S]*?gfleet_booking_transition\('pickup'/i);
  assert.match(sql, /REVOKE ALL ON FUNCTION public\.gfleet_booking_pickup\(uuid\) FROM PUBLIC,anon/i);
  assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.gfleet_booking_pickup\(uuid\) TO authenticated/i);
  assert.match(sql, /ELSE[\s\S]*?assignment_status='not_enforced'/i);
  assert.match(sql, /gfleet_booking_transition\(text,uuid,text\)[\s\S]*?FROM PUBLIC,\s*anon,\s*authenticated/i);
});

test('assignment RPC accepts only a trusted candidate ID and serializes assignment changes', () => {
  assert.match(sql, /gfleet_booking_boundary_candidate_register[\s\S]*?TO service_role/i);
  assert.match(sql, /gfleet_booking_geofence_assign\(p_booking_id uuid,p_candidate_id uuid\)/i);
  assert.doesNotMatch(sql, /gfleet_booking_geofence_assign\([^)]*p_assignment jsonb/i);
  assert.match(sql, /FOR UPDATE[\s\S]*?BOOKING_GEOFENCE_ASSIGNMENTS/i);
  assert.match(sql, /candidate_id[\s\S]*?expires_at/i);
  assert.match(sql, /DROP FUNCTION IF EXISTS public\.gfleet_booking_geofence_assign\(uuid,jsonb\)/i);
  assert.match(sql, /CREATE UNIQUE INDEX booking_geofence_one_current_per_booking[\s\S]*?assignment_status IN \('ready','active'\)/i);
});

test('candidate registration preserves expired history while candidate expiry and ownership still gate assignment', () => {
  const registration = sql.match(/CREATE OR REPLACE FUNCTION public\.gfleet_booking_boundary_candidate_register\([\s\S]*?\$fn\$;/i)?.[0];
  const assignment = sql.match(/CREATE OR REPLACE FUNCTION public\.gfleet_booking_geofence_assign\(p_booking_id uuid,p_candidate_id uuid\)[\s\S]*?\$fn\$;/i)?.[0];
  assert.ok(registration, 'review migration must define trusted candidate registration');
  assert.ok(assignment, 'review migration must define booking-specific candidate assignment');
  assert.doesNotMatch(registration, /\bDELETE\s+FROM\s+private\.gfleet_booking_boundary_candidates\b/i);
  assert.match(registration, /SECURITY DEFINER SET search_path='' SET row_security=off/i);
  assert.match(registration, /p_candidate->>'source_provider'<>'nominatim'/i);
  assert.match(registration, /u\.role::text IN \('admin','staff'\).*?u\.is_active IS TRUE/is);
  assert.match(sql, /CREATE TABLE private\.gfleet_booking_boundary_candidates[\s\S]*?expires_at timestamptz NOT NULL DEFAULT \(transaction_timestamp\(\)\+interval '15 minutes'\)/i);
  assert.match(assignment, /c\.candidate_id=p_candidate_id AND c\.created_by=v_actor\.profile_id AND c\.expires_at>transaction_timestamp\(\)/i);
  assert.match(sql, /REVOKE ALL ON FUNCTION public\.gfleet_booking_boundary_candidate_register\(jsonb,uuid\) FROM PUBLIC,anon,authenticated/i);
  assert.match(sql, /GRANT EXECUTE ON FUNCTION public\.gfleet_booking_boundary_candidate_register\(jsonb,uuid\) TO service_role/i);
});

test('disposable candidate-history change is identity/hash guarded and has an explicit reviewed rollback', () => {
  assert.ok(candidateHistoryPatch, 'review-only disposable preservation patch must exist');
  assert.ok(candidateHistoryRollback, 'paired rollback template must exist');
  assert.match(candidateHistoryPatch, /project_ref='nizsdtcedfzxkbllipzl'[\s\S]*?is_disposable IS TRUE/i);
  assert.match(candidateHistoryPatch, /__OWNER_VERIFIED_CURRENT_FUNCTION_MD5__/);
  assert.match(candidateHistoryPatch, /pg_get_functiondef\(p\.oid\)[\s\S]*?md5\(pg_get_functiondef\(p\.oid\)\)/i);
  const patchedRegistration = candidateHistoryPatch.match(/CREATE OR REPLACE FUNCTION public\.gfleet_booking_boundary_candidate_register\([\s\S]*?\$fn\$;/i)?.[0];
  assert.ok(patchedRegistration, 'patch must replace only the expected trusted registration function');
  assert.doesNotMatch(patchedRegistration, /\b(DELETE|UPDATE)\s+FROM\s+private\.gfleet_booking_boundary_candidates\b/i);
  assert.match(patchedRegistration, /SECURITY DEFINER SET search_path='' SET row_security=off/i);
  assert.match(patchedRegistration, /role::text IN \('admin','staff'\).*?is_active IS TRUE/is);
  assert.match(candidateHistoryPatch, /enabled IS FALSE AND gps_source_ready IS FALSE/i);
  assert.match(candidateHistoryPatch, /candidate rows changed while replacing registration function/i);
  assert.match(candidateHistoryRollback, /__OWNER_VERIFIED_POST_PATCH_FUNCTION_MD5__/);
  assert.match(candidateHistoryRollback, /DELETE FROM private\.gfleet_booking_boundary_candidates WHERE expires_at<=transaction_timestamp\(\)/i);
  assert.match(candidateHistoryRollback, /Do not use while history[\s\S]*?retention is required/i);
});

test('booking events use a parallel event table and enforce assignment booking and vehicle identity', () => {
  assert.match(sql, /CREATE TABLE public\."BOOKING_GEOFENCE_EVENTS"/i);
  assert.match(sql, /booking_id uuid NOT NULL[\s\S]*?vehicle_id uuid NOT NULL/i);
  assert.match(sql, /gfleet_booking_geofence_record_event[\s\S]*?assignment_status='active'[\s\S]*?booking_status::text<>'Active'/i);
  assert.match(sql, /ON CONFLICT \(assignment_id,idempotency_key\) DO NOTHING[\s\S]*?GFLEET_GEOFENCE_EVENT_KEY_REUSED/i);
  assert.doesNotMatch(sql, /ALTER TABLE public\."GEOFENCE_EVENTS"[\s\S]*?DROP NOT NULL/i);
});

test('cancel wrapper retains transition history while ending ready or active assignments', () => {
  assert.match(sql, /CREATE OR REPLACE FUNCTION public\.gfleet_booking_cancel\(p_booking_id uuid,p_reason text DEFAULT NULL\)[\s\S]*?gfleet_booking_transition\('cancel',p_booking_id,p_reason\)[\s\S]*?assignment_status='cancelled'/i);
  assert.match(sql, /assigned_by uuid NOT NULL/i);
  assert.match(sql, /boundary_snapshot jsonb NOT NULL/i);
});

test('return delegates status/history/audit to the transaction engine and completes its active assignment', () => {
  assert.match(sql, /CREATE OR REPLACE FUNCTION public\.gfleet_booking_return\(p_booking_id uuid\)[\s\S]*?gfleet_booking_transition\('return',p_booking_id,NULL\)[\s\S]*?assignment_status='completed'[\s\S]*?assignment_status='active'/i);
  assert.match(sql, /position\('tsrange' in v_def\)/i);
  assert.match(sql, /position\('gfleet_vehicle_eligible' in v_def\)/i);
  assert.match(sql, /position\('booking_status_history' in v_def\)/i);
  assert.match(sql, /position\('gfleet_booking_write_audit' in v_def\)/i);
});

test('preflight checks referenced base tables and required UUID, enum, and JSON column types', () => {
  for (const table of ['BOOKINGS', 'VEHICLE', 'USERS', 'AUDIT_LOGS', 'BOOKING_STATUS_HISTORY', 'GEOFENCE', 'GEOFENCE_EVENTS']) {
    assert.match(sql, new RegExp(`public\\."${table}"`));
  }
  assert.match(sql, /booking_status' AND NOT attisdropped\) IS DISTINCT FROM 'public\.rental_booking_status'::regtype/i);
  assert.match(sql, /actor_id' AND NOT attisdropped\) IS DISTINCT FROM 'uuid'::regtype/i);
  assert.match(sql, /does not verify PostGIS/i);
});

test('preflight verifies the confirmed thin wrapper definitions and booking/vehicle constraints', () => {
  for (const action of ['pickup', 'return', 'cancel']) {
    assert.match(sql, new RegExp(`gfleet_booking_transition\\('${action}'`, 'i'));
    assert.match(sql, action === 'cancel'
      ? /public\.gfleet_booking_cancel\(uuid,text\)/i
      : new RegExp(`public\\.gfleet_booking_${action}\\(uuid\\)`, 'i'));
  }
  assert.match(sql, /booking_geofence_booking_vehicle_key[\s\S]*?FOREIGN KEY \(booking_id,vehicle_id\)[\s\S]*?REFERENCES public\."BOOKINGS"\(booking_id,vehicle_id\)/i);
  assert.match(sql, /regexp_replace\(p\.prosrc[\s\S]*?confirmed thin wrappers/i);
  assert.doesNotMatch(sql, /CREATE\s+OR\s+REPLACE\s+FUNCTION\s+private\.gfleet_booking_transition/i);
  assert.match(sql, /public\.gfleet_booking_cancel\(uuid,text\)/i);
  assert.match(sql, /cancel'',p_booking_id,p_reason/i);
});

test('geofence preflight preserves and accepts the owner-captured live transition contract', () => {
  const source = liveFunctionCapture.match(/## private\.gfleet_booking_transition\(text,uuid,text\)[\s\S]*?```sql([\s\S]*?)```/i)?.[1];
  assert.ok(source, 'owner-captured live transition source must be present');
  const compact = source.toLowerCase().replace(/\s+/g, '');
  for (const marker of [
    "ifv_now<b.start_date", 'gfleet_pickup_too_early',
    "v_vehicle_statusisdistinctfrom'available'::public.status",
    "x.booking_status='active'::public.rental_booking_status",
    'actual_pickup_at=pg_catalog.transaction_timestamp()',
    "setstatus='rented'::public.status",
    'actual_return_at=pg_catalog.transaction_timestamp()',
    "setstatus='available'::public.status",
    "'actual_pickup_at',b.actual_pickup_at", "'actual_return_at',b.actual_return_at",
  ]) assert.ok(compact.includes(marker), `captured source is missing ${marker}`);
  for (const marker of [
    "position('ifv_now<b.start_date' in v_contract)",
    "position('gfleet_pickup_too_early' in v_contract)",
    "position('setstatus=''rented''::public.status' in v_contract)",
    "position('setstatus=''available''::public.status' in v_contract)",
    "position('''actual_pickup_at'',b.actual_pickup_at' in v_contract)",
    "position('''actual_return_at'',b.actual_return_at' in v_contract)",
  ]) assert.ok(sql.toLowerCase().includes(marker), `migration preflight is missing ${marker}`);
  assert.match(sql, /private\.gfleet_booking_transition\(text,uuid,text\)[\s\S]*?prosecdef[\s\S]*?proowner[\s\S]*?search_path=""[\s\S]*?row_security=off/i);
  assert.match(sql, /has_function_privilege\('authenticated','private\.gfleet_booking_transition\(text,uuid,text\)','EXECUTE'\)/i);
  assert.doesNotMatch(sql, /CREATE\s+OR\s+REPLACE\s+FUNCTION\s+private\.gfleet_booking_transition/i);
  assert.match(liveFunctionCapture, /CREATE FUNCTION private\.gfleet_core_role\(\) RETURNS text[\s\S]*?SECURITY DEFINER[\s\S]*?SET search_path TO ''[\s\S]*?auth\.uid\(\)/i);
});

test('delayed events are bounded by the assignment monitoring window and serialize with return', () => {
  assert.match(sql, /v_event_at<v_assignment\.activated_at/i);
  assert.match(sql, /v_event_at>=v_assignment\.deactivated_at/i);
  assert.match(sql, /SELECT vehicle_id INTO v_vehicle[\s\S]*?VEHICLE[\s\S]*?FOR UPDATE[\s\S]*?BOOKINGS[\s\S]*?FOR UPDATE[\s\S]*?BOOKING_GEOFENCE_ASSIGNMENTS[\s\S]*?FOR UPDATE/i);
  assert.match(sql, /gfleet_booking_geofence_worker_heartbeat[\s\S]*?source_ready/i);
  assert.match(sql, /monitoring_operational/i);
});

test('active bookings block geofence enablement but cannot block disabling during rollback', () => {
  const settingFunction = sql.match(/CREATE OR REPLACE FUNCTION public\.gfleet_booking_geofence_set_enabled\(p_enabled boolean\)[\s\S]*?ALTER FUNCTION public\.gfleet_booking_geofence_set_enabled\(boolean\)/i)?.[0];
  assert.ok(settingFunction, 'feature switch RPC must remain present');
  assert.match(settingFunction,
    /IF\s+p_enabled\s+AND\s+EXISTS\s*\(SELECT 1 FROM public\."BOOKINGS" WHERE booking_status::text='Active'\)\s+THEN\s+RAISE EXCEPTION 'GFLEET_GEOFENCE_REQUIRES_ACTIVE_BOOKING_DRAIN'/i,
    'the Active booking drain guard must apply to enablement only');
  assert.match(settingFunction, /UPDATE private\.gfleet_booking_geofence_settings SET enabled=p_enabled/i,
    'the admin must be able to disable the feature while bookings remain Active');
});

test('dry-run removes the migration-owned transaction delimiters and always rolls back', () => {
  assert.match(dryRun, /Get-VerifiedMigrationBody[\s\S]*?ON_ERROR_STOP on[\s\S]*?ROLLBACK/i);
  assert.doesNotMatch(dryRun, /ON_ERROR_STOP off/i);
  assert.match(dryRun, /GFLEET_ENV.*disposable-test/i);
  assert.match(dryRun, /aoeyobbowvqcqaspeskj[\s\S]*?jvpqereqibagkqpcjnav/i);
  assert.match(dryRun, /Database identity verified/i);
  assert.match(dryRun, /SET LOCAL lock_timeout = '5s'/i);
  assert.match(dryRun, /session disconnects/i);
  assert.match(dryRun, /gfleet_booking_transition.*transition_hash/i);
  assert.match(dryRun, /GFLEET_DRY_RUN_ROLLBACK_COMPLETE/i);
});

test('database regression suite covers pickup, return, cancellation, permissions, history, and concurrency', () => {
  const suite = `${integration}\n${concurrency}`.toLowerCase();
  for (const phrase of ['disabled pickup', 'enabled pickup', 'staff permissions', 'assignment history', 'cancel', 'return']) {
    assert.match(suite, new RegExp(phrase));
  }
  assert.match(integration, /Disposable project only/i);
  assert.match(integration, /Transitions commit independently/i);
  assert.match(concurrency, /Start-Process/i);
  assert.match(concurrency, /one current snapshot and one retained replaced snapshot/i);
  assert.match(concurrency, /Concurrent return and event/i);
  assert.match(integration, /disposable identity verification[\s\S]*?SET ROLE service_role;\s*SELECT public\.gfleet_booking_geofence_worker_heartbeat\(true\)/i);
  assert.match(integration, /geofence_set_enabled\(false\)[\s\S]*?SET ROLE service_role;\s*SELECT public\.gfleet_booking_geofence_worker_heartbeat\(false\)/i);
  assert.match(integrationRunner, /DisposableProjectRef[\s\S]*?gfleet_dry_run_identity[\s\S]*?GFLEET_DISPOSABLE_INTEGRATION_COMPLETE/i);
  assert.match(integrationRunner, /db\.\$DisposableProjectRef\.supabase\.co/i);
  assert.match(integrationRunner, /gfleet_booking_geofence_set_enabled\(false\)/i);
  assert.match(integrationRunner, /gfleet_booking_geofence_worker_heartbeat\(false\)/i);
});

test('committing database suites require a disposable identity and cross-instance candidate flow', () => {
  assert.match(integration, /:'disposable_project_ref'/i);
  assert.doesNotMatch(integration, /nizsdtcedfzxkbllipzl/i);
  assert.match(integration, /registered by boundary search through API instance A/i);
  assert.match(integration, /aoeyobbowvqcqaspeskj.*jvpqereqibagkqpcjnav/is);
  assert.match(serverGeofenceTests, /database-verified candidate IDs remain assignable across API instances/i);
  assert.match(concurrency, /GFLEET_ENV.*disposable-test/i);
  assert.match(concurrency, /GFLEET_DISPOSABLE_PROJECT_REF/i);
  assert.match(concurrency, /gfleet_dry_run_identity/i);
  assert.match(concurrency, /DisposableProjectRef/i);
  assert.doesNotMatch(concurrency, /GFLEET_STAGING_DATABASE_URL/i);
  assert.match(concurrency, /s\.enabled IS FALSE/i);
  assert.match(concurrency, /gps_worker_last_seen_at > clock_timestamp\(\)-interval '90 seconds'/i);
  assert.match(concurrency, /b\.start_date <= \(pg_catalog\.transaction_timestamp\(\) AT TIME ZONE 'Asia\/Manila'\)[\s\S]*?b\.end_date > \(pg_catalog\.transaction_timestamp\(\) AT TIME ZONE 'Asia\/Manila'\)[\s\S]*?v\.status='Available'::public\.status/i);
  assert.match(concurrency, /Disposable database identity marker did not match[\s\S]*?gfleet_booking_geofence_worker_heartbeat\(true\)/i);
  assert.match(concurrency, /gfleet_booking_geofence_worker_heartbeat\(false\)/i);
});

test('integration and concurrency runners require an explicitly approved direct or session-pooler endpoint', () => {
  for (const runner of [integrationRunner, concurrencyRunner]) {
    assert.match(runner, /ConnectionMethod[\s\S]*direct[\s\S]*session-pooler/i);
    assert.match(runner, /ApprovedHost/i);
    assert.match(runner, /ApprovedPort/i);
    assert.match(runner, /ApprovedUsername/i);
    assert.match(runner, /ApprovedDatabase/i);
    assert.match(runner, /GFLEET_DISPOSABLE_CONNECTION_METHOD/i);
    assert.match(runner, /GFLEET_DISPOSABLE_APPROVED_HOST/i);
    assert.match(runner, /GFLEET_DISPOSABLE_APPROVED_PORT/i);
    assert.match(runner, /GFLEET_DISPOSABLE_APPROVED_USERNAME/i);
    assert.match(runner, /GFLEET_DISPOSABLE_APPROVED_DATABASE/i);
    assert.match(runner, /aws-0-ap-northeast-1\.pooler\.supabase\.com/i);
    assert.match(runner, /postgres\.\$DisposableProjectRef/i);
    assert.match(runner, /GFLEET_DISPOSABLE_DATABASE_URL/i);
    assert.match(runner, /identity marker did not match/i);
  }
});

test('fixture preparation is identity guarded, uses booking RPCs, and registers provider-validated candidates', () => {
  assert.ok(fixtureRunner, 'disposable-only fixture preparation runner must exist');
  assert.ok(fixtureBoundaryHelper, 'fixture boundary helper must exist');
  assert.match(fixtureRunner, /GFLEET_DISPOSABLE_CONNECTION_METHOD/i);
  assert.match(fixtureRunner, /aws-0-ap-northeast-1\.pooler\.supabase\.com/i);
  assert.match(fixtureRunner, /gfleet_dry_run_identity[\s\S]*?identity marker did not match/i);
  assert.match(fixtureRunner, /USERS[\s\S]*?auth_user_id[\s\S]*?is_active[\s\S]*?admin[\s\S]*?staff[\s\S]*?customer/i);
  assert.match(fixtureRunner, /GFTEST[\s\S]*?count[\s\S]*?3/i);
  assert.match(fixtureRunner, /tracker_device_id IS NOT NULL[\s\S]*?btrim\(tracker_device_id::text\)<>''/i);
  assert.doesNotMatch(fixtureRunner, /tracker_device_id IS NULL/i);
  assert.match(fixtureRunner, /tracker_device_id.*NOT NULL|attnotnull/i);
  assert.match(fixtureRunner, /tracker_device_id.*unique|indisunique|contype='u'/i);
  assert.match(fixtureRunner, /GFTEST-TRK-\$runToken-4/i);
  assert.match(fixtureRunner, /GFTEST-TRK-\$runToken-5/i);
  assert.match(fixtureRunner, /tracker_device_id.*__TRACKER_ID_[45]__/i);
  assert.match(fixtureRunner, /tracker_device_id::text IN/i);
  assert.match(fixtureRunner, /pg_advisory_xact_lock[\s\S]*?__GUARD_SQL__/i);
  assert.match(fixtureRunner, /FOR v_row IN SELECT 4 AS ordinal UNION ALL SELECT 5/i);
  assert.match(fixtureRunner, /gfleet_booking_engine_settings[\s\S]*?enabled IS TRUE/i);
  assert.match(fixtureRunner, /gfleet_booking_geofence_settings[\s\S]*?enabled IS FALSE[\s\S]*?gps_source_ready IS FALSE/i);
  assert.match(fixtureRunner, /gfleet_booking_create_staff[\s\S]*?gfleet_booking_approve/i);
  assert.match(fixtureRunner, /v_now-interval '1 hour'[\s\S]*?v_now\+interval '3 days'[\s\S]*?v_now\+interval '7 days'[\s\S]*?v_now\+interval '9 days'/i);
  assert.match(fixtureRunner, /gfleet_booking_boundary_candidate_register[\s\S]*?service_role/i);
  assert.match(fixtureRunner, /c.created_by='__STAFF_PROFILE__'::uuid[\s\S]*?c.expires_at>clock_timestamp\(\)\+interval '5 minutes'[\s\S]*?boundary_snapshot->>'type' IN \('Polygon','MultiPolygon'\)/i);
  assert.doesNotMatch(fixtureRunner, /INSERT\s+INTO\s+public\."BOOKINGS"/i);
  assert.match(fixtureRunner, /GFLEET_TEST_EARLY_PICKUP_BOOKING_ID/i);
  assert.match(fixtureRunner, /GFLEET_TEST_VERIFIED_CANDIDATE_ID/i);
  assert.match(fixtureRunner, /CREATE TEMP TABLE gfleet_fixture_candidate_history_snapshot ON COMMIT DROP AS\s+SELECT \* FROM private\.gfleet_booking_boundary_candidates/i);
  assert.match(fixtureRunner, /verify_candidate_history[\s\S]*?LEFT JOIN private\.gfleet_booking_boundary_candidates[\s\S]*?to_jsonb\(c\) IS DISTINCT FROM pg_catalog\.to_jsonb\(s\)[\s\S]*?GFLEET_FIXTURE_HISTORICAL_CANDIDATE_CHANGED/i);
  assert.match(fixtureBoundaryHelper, /createAdministrativeBoundaryAdapter/);
  assert.match(fixtureRunner, /Malaybalay City, Bukidnon, Philippines/i);
  assert.match(fixtureRunner, /Bukidnon, Philippines/i);
  assert.match(fixtureBoundaryHelper, /boundary_snapshot/);
});

test('Supabase auto-discovered migration directory excludes archived proposals', () => {
  const migrationDir = path.join(__dirname, '..', '..', 'supabase', 'migrations');
  const files = fs.readdirSync(migrationDir, { withFileTypes: true })
    .filter(entry => entry.isFile() && entry.name.endsWith('.sql'))
    .map(entry => entry.name);
  assert.deepEqual(files.sort(), [
    '202611090001_users_auth_uuid_link.sql',
    '202611110001_booking_transaction_engine.sql',
  ]);
  for (const archived of [
    path.join(__dirname, '..', '..', 'docs', 'migration-preparation', 'legacy-rls-proposals', '202611090002_reviewed_rls_role_policies.sql'),
    path.join(__dirname, '..', '..', 'docs', 'migration-preparation', 'legacy-rls-proposals', '202611090003_core_read_rls.sql'),
    path.join(__dirname, '..', '..', 'docs', 'migration-preparation', '20261206000100_staff_booking_management_REVIEW_ONLY.sql'),
    path.join(__dirname, '..', '..', 'docs', 'GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql'),
  ]) assert.equal(fs.existsSync(archived), true);
});

test('staging catalog export is read-only and covers required catalog surfaces', () => {
  assert.match(catalogExport, /aoeyobbowvqcqaspeskj/);
  assert.match(catalogExport, /supabase_migrations\.schema_migrations/);
  for (const phrase of ['pg_get_functiondef', 'aclexplode', 'pg_policies', 'pg_constraint', 'pg_get_indexdef', 'pg_trigger', 'AUDIT_LOGS', 'VEHICLE']) {
    assert.match(catalogExport, new RegExp(phrase.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i'));
  }
  assert.doesNotMatch(catalogExport, /^\s*(?:CREATE|ALTER|DROP|INSERT|UPDATE|DELETE|TRUNCATE)\b/im);
  assert.doesNotMatch(catalogExport, /SELECT\s+\*\s+FROM\s+public\."(?:BOOKINGS|USERS)"/i);
  assert.match(catalogExport, /function_definition_md5/i);
  assert.match(catalogExport, /function_body_md5/i);
  assert.match(catalogExport, /declared_arguments_and_defaults/i);
  assert.match(readinessReport, /70d689785723df475d3b08a4dc825a34/i);
  assert.match(readinessReport, /gfleet_core_role[\s\S]*?missing from the active migration baseline/i);
  assert.match(readinessReport, /rejects early pickup[\s\S]*?vehicle availability/i);
  assert.match(reconciliationReport, /schema_migrations` is absent[\s\S]*?Do not create or manually populate/i);
});
