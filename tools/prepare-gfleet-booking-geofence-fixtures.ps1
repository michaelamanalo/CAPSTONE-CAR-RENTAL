param(
  [Parameter(Mandatory = $true)][ValidatePattern('^[a-z0-9]{20}$')][string] $DisposableProjectRef,
  [Parameter(Mandatory = $true)][ValidatePattern('^[a-z0-9]{20}$')][string] $ConfirmDisposableProjectRef,
  [Parameter(Mandatory = $true)][ValidateSet('direct','session-pooler')][string] $ConnectionMethod,
  [Parameter(Mandatory = $true)][string] $ApprovedHost,
  [Parameter(Mandatory = $true)][ValidateRange(1,65535)][int] $ApprovedPort,
  [Parameter(Mandatory = $true)][string] $ApprovedUsername,
  [Parameter(Mandatory = $true)][string] $ApprovedDatabase,
  [ValidateLength(2,120)][string] $BoundarySearchQueryA = 'Malaybalay City, Bukidnon, Philippines',
  [ValidateLength(2,120)][string] $BoundarySearchQueryB = 'Bukidnon, Philippines'
)

$ErrorActionPreference = 'Stop'

if ($DisposableProjectRef -cne $ConfirmDisposableProjectRef) { throw 'Disposable project confirmation did not match.' }
if ($env:GFLEET_ENV -cne 'disposable-test' -or $env:GFLEET_DISPOSABLE_PROJECT_REF -cne $DisposableProjectRef) {
  throw 'Set GFLEET_ENV=disposable-test and GFLEET_DISPOSABLE_PROJECT_REF to the confirmed disposable project.'
}
$approvedEnv = @{
  GFLEET_DISPOSABLE_CONNECTION_METHOD = $ConnectionMethod
  GFLEET_DISPOSABLE_APPROVED_HOST = $ApprovedHost
  GFLEET_DISPOSABLE_APPROVED_PORT = [string]$ApprovedPort
  GFLEET_DISPOSABLE_APPROVED_USERNAME = $ApprovedUsername
  GFLEET_DISPOSABLE_APPROVED_DATABASE = $ApprovedDatabase
}
foreach ($name in $approvedEnv.Keys) {
  if ([Environment]::GetEnvironmentVariable($name) -cne $approvedEnv[$name]) {
    throw "Explicit endpoint approval parameter does not match $name."
  }
}
$protectedRefs = @(
  'aoeyobbowvqcqaspeskj',
  'jvpqereqibagkqpcjnav',
  $env:GFLEET_STAGING_PROJECT_REF,
  $env:GFLEET_PRODUCTION_PROJECT_REF
) | Where-Object { $_ }
if ($DisposableProjectRef -in $protectedRefs) { throw 'The selected project is reserved for operational staging or production.' }
if (-not $env:GFLEET_DISPOSABLE_DATABASE_URL) { throw 'GFLEET_DISPOSABLE_DATABASE_URL is required.' }
try { $databaseUri = [Uri]$env:GFLEET_DISPOSABLE_DATABASE_URL } catch { throw 'The disposable database URL is malformed; its value was not displayed.' }
$userInfo = @($databaseUri.UserInfo -split ':',2)
$databaseUser = if ($userInfo.Count) { [Uri]::UnescapeDataString($userInfo[0]) } else { '' }
$databaseName = [Uri]::UnescapeDataString($databaseUri.AbsolutePath.TrimStart('/'))
$expectedHost = if ($ConnectionMethod -ceq 'direct') { "db.$DisposableProjectRef.supabase.co" } else { 'aws-0-ap-northeast-1.pooler.supabase.com' }
$expectedUsername = if ($ConnectionMethod -ceq 'direct') { 'postgres' } else { "postgres.$DisposableProjectRef" }
if ($ApprovedHost -cne $expectedHost -or $ApprovedPort -ne 5432 -or $ApprovedUsername -cne $expectedUsername -or $ApprovedDatabase -cne 'postgres') {
  throw 'Approved host, port, username, and database do not match the selected disposable connection method.'
}
if ($databaseUri.Scheme -notin @('postgres','postgresql') -or $databaseUri.Host -cne $ApprovedHost -or $databaseUri.Port -ne $ApprovedPort -or $databaseName -cne $ApprovedDatabase -or $databaseUser -cne $ApprovedUsername -or $databaseUri.Query -or $databaseUri.Fragment) {
  throw 'Connection URL does not match the explicitly approved host, port, username, and database.'
}
if (($userInfo.Count -gt 1) -and $userInfo[1]) { throw 'Credentials in database URLs are not accepted; use the local PostgreSQL password file.' }

$requiredEnv = @(
  'GFLEET_TEST_STAFF_AUTH_UID','GFLEET_TEST_STAFF_PROFILE_ID',
  'GFLEET_TEST_ADMIN_AUTH_UID','GFLEET_TEST_ADMIN_PROFILE_ID',
  'GFLEET_TEST_CUSTOMER_AUTH_UID','GFLEET_TEST_CUSTOMER_PROFILE_ID'
)
$testIds = @{}
foreach ($name in $requiredEnv) {
  $value = [Environment]::GetEnvironmentVariable($name)
  if (-not $value -or $value -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    throw "Required synthetic identity variable $name is missing or invalid."
  }
  $testIds[$name] = $value.ToLowerInvariant()
}
if ((@($testIds.GFLEET_TEST_STAFF_PROFILE_ID,$testIds.GFLEET_TEST_ADMIN_PROFILE_ID,$testIds.GFLEET_TEST_CUSTOMER_PROFILE_ID) | Select-Object -Unique).Count -ne 3 -or (@($testIds.GFLEET_TEST_STAFF_AUTH_UID,$testIds.GFLEET_TEST_ADMIN_AUTH_UID,$testIds.GFLEET_TEST_CUSTOMER_AUTH_UID) | Select-Object -Unique).Count -ne 3) {
  throw 'The synthetic admin, staff, and customer identities must be distinct.'
}

$psql = Get-Command psql -ErrorAction SilentlyContinue
if (-not $psql) { throw 'psql is required.' }
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) { throw 'Node.js is required to validate authoritative administrative boundaries.' }
$boundaryHelper = Join-Path $PSScriptRoot 'get-gfleet-booking-geofence-fixture-boundaries.cjs'
if (-not (Test-Path -LiteralPath $boundaryHelper -PathType Leaf)) { throw 'The trusted boundary validation helper is missing.' }
if (-not $env:GFLEET_BOUNDARY_USER_AGENT -or $env:GFLEET_BOUNDARY_USER_AGENT.Trim().Length -lt 10) {
  throw 'Set GFLEET_BOUNDARY_USER_AGENT to an identifying provider User-Agent before fixture preparation.'
}

$pgEnvNames = @('PGHOST','PGPORT','PGDATABASE','PGUSER','PGPASSWORD','PGSSLMODE','PGOPTIONS','PGCONNECT_TIMEOUT')
$oldPgEnv = @{}
foreach ($name in $pgEnvNames) { $oldPgEnv[$name] = [Environment]::GetEnvironmentVariable($name) }
$tempDir = Join-Path ([IO.Path]::GetTempPath()) ("gfleet-geofence-fixture-preparation-{0}" -f [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tempDir | Out-Null
$identityVerified = $false
$psqlPath = $psql.Source
$nodePath = $node.Source

function Invoke-SafePsql([string[]] $Arguments) {
  $savedPreference = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $captured = @(& $psqlPath @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
  } catch {
    throw 'Disposable fixture database command could not start; command details were suppressed.'
  } finally { $ErrorActionPreference = $savedPreference }
  if ($exitCode -ne 0) { throw "Disposable fixture preparation failed (psql exit code $exitCode); database output was suppressed." }
  return ($captured -join "`n").Trim()
}

function Get-ValidatedBoundaryCandidates([string] $QueryA,[string] $QueryB) {
  $savedPreference = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $captured = @(& $nodePath $boundaryHelper $QueryA $QueryB 2>&1)
    $exitCode = $LASTEXITCODE
  } catch {
    throw 'Trusted boundary lookup could not start; provider output was suppressed.'
  } finally { $ErrorActionPreference = $savedPreference }
  if ($exitCode -ne 0) { throw 'Trusted boundary lookup/geometry validation failed; provider output was suppressed.' }
  try { $parsed = ($captured -join "`n") | ConvertFrom-Json -ErrorAction Stop } catch { throw 'Trusted boundary validation returned an invalid result; provider output was suppressed.' }
  if (@($parsed).Count -ne 2) { throw 'Two validated administrative boundary candidates are required.' }
  foreach ($candidate in $parsed) {
    if ($candidate.source_provider -cne 'nominatim' -or $candidate.source_id -notmatch '^(node|way|relation)/[0-9]+$' -or $candidate.boundary_snapshot.type -notin @('Polygon','MultiPolygon') -or -not $candidate.area_name -or -not $candidate.country) {
      throw 'Boundary helper did not return two validated Nominatim administrative areas.'
    }
  }
  if ($parsed[0].source_id -ceq $parsed[1].source_id) { throw 'Two different administrative boundary source IDs are required.' }
  return @($parsed)
}

try {
  $env:PGHOST = $databaseUri.Host
  $env:PGPORT = [string]$databaseUri.Port
  $env:PGDATABASE = $databaseName
  $env:PGUSER = $databaseUser
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  $env:PGSSLMODE = 'require'
  $env:PGOPTIONS = '-c lock_timeout=5s -c statement_timeout=90s'
  $env:PGCONNECT_TIMEOUT = '10'

  # The initial database request is read-only and must match the disposable project marker.
  $identitySql = "SELECT current_database() || '|' || project_ref || '|' || environment || '|' || purpose || '|' || is_disposable::text FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='$DisposableProjectRef' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE;"
  $identity = Invoke-SafePsql @('-X','-w','-A','-t','-q','-v','ON_ERROR_STOP=1','-c',$identitySql)
  if ($identity -cne "postgres|$DisposableProjectRef|disposable-test|gfleet-booking-geofence-dry-run|true") {
    throw 'Disposable database identity marker did not match; no fixture writes were started.'
  }
  $identityVerified = $true

  $guardSql = @'
DO $fixture_guard$
BEGIN
  IF current_database()<>'postgres'
     OR NOT EXISTS (SELECT 1 FROM public.gfleet_dry_run_identity
       WHERE singleton IS TRUE AND project_ref='__PROJECT_REF__' AND environment='disposable-test'
         AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE) THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_IDENTITY_MISMATCH';
  END IF;
  IF (SELECT count(*) FROM public."USERS" WHERE is_active IS TRUE AND
       ((user_id='__STAFF_PROFILE__'::uuid AND auth_user_id='__STAFF_AUTH__'::uuid AND role::text='staff') OR
        (user_id='__ADMIN_PROFILE__'::uuid AND auth_user_id='__ADMIN_AUTH__'::uuid AND role::text='admin') OR
        (user_id='__CUSTOMER_PROFILE__'::uuid AND auth_user_id='__CUSTOMER_AUTH__'::uuid AND role::text='customer')))<>3 THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_SYNTHETIC_IDENTITIES_NOT_VERIFIED';
  END IF;
  IF '__STAFF_PROFILE__'::uuid='__ADMIN_PROFILE__'::uuid OR '__STAFF_PROFILE__'::uuid='__CUSTOMER_PROFILE__'::uuid
     OR '__ADMIN_PROFILE__'::uuid='__CUSTOMER_PROFILE__'::uuid
     OR '__STAFF_AUTH__'::uuid='__ADMIN_AUTH__'::uuid OR '__STAFF_AUTH__'::uuid='__CUSTOMER_AUTH__'::uuid
     OR '__ADMIN_AUTH__'::uuid='__CUSTOMER_AUTH__'::uuid THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_IDENTITIES_NOT_DISTINCT';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_booking_engine_settings WHERE singleton IS TRUE AND enabled IS TRUE)
     OR NOT EXISTS (SELECT 1 FROM private.gfleet_booking_geofence_settings
       WHERE singleton IS TRUE AND enabled IS FALSE AND gps_source_ready IS FALSE)
     OR EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE booking_status::text='Active')
     OR EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE booking_status::text='Approved'
       AND end_date>(pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila'))
     OR EXISTS (SELECT 1 FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_status IN ('ready','active')) THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_DATABASE_NOT_CLEAN_OR_SWITCHES_NOT_SAFE';
  END IF;
  IF (SELECT count(*) FROM public."VEHICLE" WHERE plate_number::text ILIKE 'GFTEST%'
       AND plate_number::text NOT ILIKE 'GFTEST-GF-%')<>3
     OR EXISTS (SELECT 1 FROM public."VEHICLE" WHERE plate_number::text ILIKE 'GFTEST-GF-%')
     OR EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE idempotency_key ILIKE 'GFTEST-GEOFENCE-FIXTURE-%')
     OR (SELECT count(*) FROM public."VEHICLE" WHERE plate_number::text ILIKE 'GFTEST%'
       AND plate_number::text NOT ILIKE 'GFTEST-GF-%'
        AND status='Available'::public.status AND is_active IS TRUE
        AND tracker_device_id IS NOT NULL AND btrim(tracker_device_id::text)<>''
       AND rental_rate_per_day>=0)<>3 THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_EXPECTED_THREE_CLEAN_AVAILABLE_GFTEST_VEHICLES';
  END IF;
  IF to_regprocedure('public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text)') IS NULL
     OR to_regprocedure('public.gfleet_booking_approve(uuid)') IS NULL
     OR to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)') IS NULL
     OR NOT pg_catalog.has_function_privilege('service_role','public.gfleet_booking_boundary_candidate_register(jsonb,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_REQUIRED_BOOKING_OR_CANDIDATE_RPC_MISSING';
  END IF;
  IF (SELECT atttypid FROM pg_catalog.pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attname='vehicle_id' AND attnum>0 AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_catalog.pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attname='status' AND attnum>0 AND NOT attisdropped) IS DISTINCT FROM 'public.status'::regtype
     OR (SELECT atttypid FROM pg_catalog.pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attname='is_active' AND attnum>0 AND NOT attisdropped) IS DISTINCT FROM 'boolean'::regtype
     OR (SELECT atttypid FROM pg_catalog.pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attname='rental_rate_per_day' AND attnum>0 AND NOT attisdropped) IS DISTINCT FROM 'integer'::regtype
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attname='vehicle_id' AND attnum>0 AND NOT attisdropped AND attgenerated='' AND attidentity='')
      OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_attribute a WHERE a.attrelid='public."VEHICLE"'::regclass AND a.attname='tracker_device_id' AND a.attnum>0 AND NOT a.attisdropped AND a.attnotnull IS TRUE
        AND EXISTS (SELECT 1 FROM pg_catalog.pg_constraint con WHERE con.conrelid=a.attrelid AND con.contype='u' AND con.conkey=ARRAY[a.attnum]::smallint[]))
     OR (SELECT count(*) FROM information_schema.columns WHERE table_schema='public' AND table_name='VEHICLE' AND column_name IN ('plate_number','brand','model_name','vehicle_type'))<>4 THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_VEHICLE_SCHEMA_UNEXPECTED';
  END IF;
END
$fixture_guard$;
'@
  $guardSql = $guardSql.Replace('__PROJECT_REF__',$DisposableProjectRef)
    $guardSql = $guardSql.Replace('__STAFF_PROFILE__',$testIds.GFLEET_TEST_STAFF_PROFILE_ID).Replace('__STAFF_AUTH__',$testIds.GFLEET_TEST_STAFF_AUTH_UID)
    $guardSql = $guardSql.Replace('__ADMIN_PROFILE__',$testIds.GFLEET_TEST_ADMIN_PROFILE_ID).Replace('__ADMIN_AUTH__',$testIds.GFLEET_TEST_ADMIN_AUTH_UID)
    $guardSql = $guardSql.Replace('__CUSTOMER_PROFILE__',$testIds.GFLEET_TEST_CUSTOMER_PROFILE_ID).Replace('__CUSTOMER_AUTH__',$testIds.GFLEET_TEST_CUSTOMER_AUTH_UID)
  [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',($guardSql + "`nSELECT 'GFLEET_FIXTURE_PREFLIGHT_PASS';")))

  # Provider geometry is read-only until the identity, roles, engine, switches, and fixture inventory pass.
  $candidates = Get-ValidatedBoundaryCandidates $BoundarySearchQueryA $BoundarySearchQueryB
  $candidateAJson = ConvertTo-Json -InputObject $candidates[0] -Depth 100 -Compress
  $candidateBJson = ConvertTo-Json -InputObject $candidates[1] -Depth 100 -Compress
  $candidateAJson = $candidateAJson.Replace("'","''")
  $candidateBJson = $candidateBJson.Replace("'","''")
  $runToken = [Guid]::NewGuid().ToString('N')
  $trackerId4 = "GFTEST-TRK-$runToken-4"
  $trackerId5 = "GFTEST-TRK-$runToken-5"
  $sqlFile = Join-Path $tempDir 'prepare-fixtures.sql'
  $sql = @'
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='90s';
SELECT pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('gfleet-booking-geofence-fixture-preparation',0));
__GUARD_SQL__
CREATE TEMP TABLE gfleet_fixture_vehicles(fixture_key text PRIMARY KEY,vehicle_id uuid NOT NULL UNIQUE);
CREATE TEMP TABLE gfleet_fixture_bookings(fixture_key text PRIMARY KEY,booking_id uuid NOT NULL UNIQUE);
CREATE TEMP TABLE gfleet_fixture_candidates(fixture_key text PRIMARY KEY,candidate_id uuid NOT NULL UNIQUE);
CREATE TEMP TABLE gfleet_fixture_candidate_history_snapshot ON COMMIT DROP AS
SELECT * FROM private.gfleet_booking_boundary_candidates;
GRANT INSERT,SELECT ON TABLE gfleet_fixture_bookings TO authenticated;
GRANT INSERT,SELECT ON TABLE gfleet_fixture_candidates TO service_role;
GRANT SELECT ON TABLE gfleet_fixture_vehicles TO authenticated;

INSERT INTO gfleet_fixture_vehicles(fixture_key,vehicle_id)
SELECT 'base_'||row_number() OVER(ORDER BY vehicle_id)::text,vehicle_id
FROM public."VEHICLE"
WHERE plate_number::text ILIKE 'GFTEST%'
  AND plate_number::text NOT ILIKE 'GFTEST-GF-%';

DO $new_vehicles$
DECLARE v_template uuid; v_new uuid; v_cols text; v_exprs text; v_row record; v_sql text;
        v_tracker_type oid; v_tracker_typmod integer;
BEGIN
  IF '__TRACKER_ID_4__' = '__TRACKER_ID_5__'
     OR EXISTS (SELECT 1 FROM public."VEHICLE" WHERE tracker_device_id::text IN ('__TRACKER_ID_4__','__TRACKER_ID_5__')) THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_TRACKER_ID_COLLISION';
  END IF;
  SELECT atttypid,atttypmod INTO STRICT v_tracker_type,v_tracker_typmod
    FROM pg_catalog.pg_attribute
    WHERE attrelid='public."VEHICLE"'::regclass AND attname='tracker_device_id' AND attnum>0 AND NOT attisdropped;
  IF v_tracker_type NOT IN ('text'::regtype,'character varying'::regtype,'character'::regtype)
     OR (v_tracker_typmod>4 AND v_tracker_typmod-4<greatest(length('__TRACKER_ID_4__'),length('__TRACKER_ID_5__'))) THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_TRACKER_COLUMN_TYPE_UNSUPPORTED';
  END IF;
  SELECT vehicle_id INTO STRICT v_template FROM gfleet_fixture_vehicles WHERE fixture_key='base_1';
  FOR v_row IN SELECT 4 AS ordinal UNION ALL SELECT 5 LOOP
    SELECT string_agg(pg_catalog.format('%I',a.attname),',' ORDER BY a.attnum),
           string_agg(CASE
             WHEN a.attname='vehicle_id' THEN 'pg_catalog.gen_random_uuid()'
             WHEN a.attname='plate_number' THEN pg_catalog.format('%L::%s','GFTEST-GF-'||left('__RUN_TOKEN__',8)||'-'||v_row.ordinal,pg_catalog.format_type(a.atttypid,a.atttypmod))
             WHEN a.attname='status' THEN '''Available''::public.status'
             WHEN a.attname='is_active' THEN 'true'
              WHEN a.attname='tracker_device_id' THEN pg_catalog.format('%L::%s',CASE v_row.ordinal WHEN 4 THEN '__TRACKER_ID_4__' ELSE '__TRACKER_ID_5__' END,pg_catalog.format_type(a.atttypid,a.atttypmod))
             WHEN a.attname='image_url' AND NOT a.attnotnull THEN pg_catalog.format('NULL::%s',pg_catalog.format_type(a.atttypid,a.atttypmod))
             ELSE pg_catalog.format('template.%I',a.attname)
           END,',' ORDER BY a.attnum)
      INTO v_cols,v_exprs
      FROM pg_catalog.pg_attribute a
     WHERE a.attrelid='public."VEHICLE"'::regclass AND a.attnum>0 AND NOT a.attisdropped
       AND a.attgenerated='' AND a.attidentity='';
    IF v_cols IS NULL OR v_exprs IS NULL THEN RAISE EXCEPTION 'GFLEET_FIXTURE_VEHICLE_CLONE_FAILED'; END IF;
    v_sql:=pg_catalog.format('INSERT INTO public."VEHICLE"(%s) SELECT %s FROM public."VEHICLE" template WHERE template.vehicle_id=$1 RETURNING vehicle_id',v_cols,v_exprs);
    EXECUTE v_sql USING v_template INTO v_new;
    IF v_new IS NULL THEN RAISE EXCEPTION 'GFLEET_FIXTURE_VEHICLE_CLONE_FAILED'; END IF;
    INSERT INTO gfleet_fixture_vehicles(fixture_key,vehicle_id) VALUES ('base_'||v_row.ordinal::text,v_new);
  END LOOP;
END
$new_vehicles$;

SET LOCAL ROLE authenticated;
SELECT pg_catalog.set_config('request.jwt.claim.sub','__STAFF_AUTH__',true);
DO $create_bookings$
DECLARE v_now timestamp without time zone := pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila';
        v_result jsonb; v_booking uuid; v_vehicle uuid; v_row record;
BEGIN
  FOR v_row IN
    SELECT * FROM (VALUES
      ('disabled','base_1',v_now-interval '1 hour',v_now+interval '3 days'),
      ('enabled','base_2',v_now-interval '1 hour',v_now+interval '3 days'),
      ('early','base_3',v_now+interval '7 days',v_now+interval '9 days'),
      ('cancel','base_4',v_now-interval '1 hour',v_now+interval '3 days'),
      ('concurrency','base_5',v_now-interval '1 hour',v_now+interval '3 days')
    ) AS fixtures(fixture_key,vehicle_key,start_at,end_at)
  LOOP
    SELECT vehicle_id INTO STRICT v_vehicle FROM pg_temp.gfleet_fixture_vehicles WHERE fixture_key=v_row.vehicle_key;
    v_result:=public.gfleet_booking_create_staff(
      '__CUSTOMER_PROFILE__'::uuid,v_vehicle,v_row.start_at,v_row.end_at,
      'GFTEST-GEOFENCE-FIXTURE-__RUN_TOKEN__-'||v_row.fixture_key);
    v_booking:=nullif(v_result #>> '{booking,booking_id}','')::uuid;
    IF v_booking IS NULL THEN RAISE EXCEPTION 'GFLEET_FIXTURE_BOOKING_CREATE_FAILED'; END IF;
    INSERT INTO pg_temp.gfleet_fixture_bookings(fixture_key,booking_id) VALUES (v_row.fixture_key,v_booking);
    PERFORM public.gfleet_booking_approve(v_booking);
  END LOOP;
END
$create_bookings$;

RESET ROLE;
SET LOCAL ROLE service_role;
DO $create_candidates$
DECLARE v_result jsonb; v_candidate uuid;
BEGIN
  v_result:=public.gfleet_booking_boundary_candidate_register('__CANDIDATE_A_JSON__'::jsonb,'__STAFF_PROFILE__'::uuid);
  v_candidate:=nullif(v_result->>'candidate_id','')::uuid;
  IF v_candidate IS NULL THEN RAISE EXCEPTION 'GFLEET_FIXTURE_BOUNDARY_REGISTRATION_FAILED'; END IF;
  INSERT INTO pg_temp.gfleet_fixture_candidates(fixture_key,candidate_id) VALUES ('candidate_a',v_candidate);
  v_result:=public.gfleet_booking_boundary_candidate_register('__CANDIDATE_B_JSON__'::jsonb,'__STAFF_PROFILE__'::uuid);
  v_candidate:=nullif(v_result->>'candidate_id','')::uuid;
  IF v_candidate IS NULL THEN RAISE EXCEPTION 'GFLEET_FIXTURE_BOUNDARY_REGISTRATION_FAILED'; END IF;
  INSERT INTO pg_temp.gfleet_fixture_candidates(fixture_key,candidate_id) VALUES ('candidate_b',v_candidate);
END
$create_candidates$;
RESET ROLE;

DO $verify_created$
BEGIN
  IF (SELECT count(*) FROM pg_temp.gfleet_fixture_vehicles)<>5
     OR (SELECT count(*) FROM pg_temp.gfleet_fixture_bookings)<>5
     OR (SELECT count(*) FROM pg_temp.gfleet_fixture_candidates)<>2
     OR (SELECT count(*) FROM public."BOOKINGS" b JOIN pg_temp.gfleet_fixture_bookings f USING(booking_id)
           WHERE b.booking_status::text='Approved')<>5
     OR (SELECT count(DISTINCT b.vehicle_id) FROM public."BOOKINGS" b JOIN pg_temp.gfleet_fixture_bookings f USING(booking_id))<>5
     OR (SELECT count(*) FROM public."VEHICLE" v JOIN pg_temp.gfleet_fixture_vehicles f USING(vehicle_id)
           WHERE v.status='Available'::public.status AND v.is_active IS TRUE)<>5
     OR (SELECT count(*) FROM private.gfleet_booking_boundary_candidates c JOIN pg_temp.gfleet_fixture_candidates f USING(candidate_id)
           WHERE c.created_by='__STAFF_PROFILE__'::uuid AND c.expires_at>clock_timestamp()+interval '5 minutes'
             AND c.source_provider='nominatim' AND c.boundary_snapshot->>'type' IN ('Polygon','MultiPolygon'))<>2
     OR EXISTS (SELECT 1 FROM private.gfleet_booking_geofence_settings
           WHERE singleton IS TRUE AND (enabled IS DISTINCT FROM false OR gps_source_ready IS DISTINCT FROM false)) THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_POSTCONDITION_FAILED';
  END IF;
END
$verify_created$;

DO $verify_candidate_history$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_temp.gfleet_fixture_candidate_history_snapshot s
    LEFT JOIN private.gfleet_booking_boundary_candidates c USING(candidate_id)
    WHERE c.candidate_id IS NULL OR pg_catalog.to_jsonb(c) IS DISTINCT FROM pg_catalog.to_jsonb(s)
  ) THEN
    RAISE EXCEPTION 'GFLEET_FIXTURE_HISTORICAL_CANDIDATE_CHANGED';
  END IF;
END
$verify_candidate_history$;

COMMIT;
SELECT 'GFLEET_FIXTURE_RESULT|vehicle|'||fixture_key||'|'||vehicle_id::text FROM gfleet_fixture_vehicles ORDER BY fixture_key;
SELECT 'GFLEET_FIXTURE_RESULT|booking|'||fixture_key||'|'||booking_id::text FROM gfleet_fixture_bookings ORDER BY fixture_key;
SELECT 'GFLEET_FIXTURE_RESULT|candidate|'||fixture_key||'|'||candidate_id::text FROM gfleet_fixture_candidates ORDER BY fixture_key;
'@
  $sql = $sql.Replace('__RUN_TOKEN__',$runToken).Replace('__STAFF_AUTH__',$testIds.GFLEET_TEST_STAFF_AUTH_UID)
    $sql = $sql.Replace('__STAFF_PROFILE__',$testIds.GFLEET_TEST_STAFF_PROFILE_ID).Replace('__CUSTOMER_PROFILE__',$testIds.GFLEET_TEST_CUSTOMER_PROFILE_ID)
    $sql = $sql.Replace('__PROJECT_REF__',$DisposableProjectRef).Replace('__ADMIN_PROFILE__',$testIds.GFLEET_TEST_ADMIN_PROFILE_ID)
    $sql = $sql.Replace('__ADMIN_AUTH__',$testIds.GFLEET_TEST_ADMIN_AUTH_UID).Replace('__CUSTOMER_AUTH__',$testIds.GFLEET_TEST_CUSTOMER_AUTH_UID)
    $sql = $sql.Replace('__GUARD_SQL__',$guardSql).Replace('__CANDIDATE_A_JSON__',$candidateAJson).Replace('__CANDIDATE_B_JSON__',$candidateBJson)
     $sql = $sql.Replace('__TRACKER_ID_4__',$trackerId4).Replace('__TRACKER_ID_5__',$trackerId5)
  [IO.File]::WriteAllText($sqlFile,$sql,[Text.UTF8Encoding]::new($false))
  # ON_ERROR_STOP closes psql on SQL failure; PostgreSQL rolls back an open transaction when that session disconnects.
  $result = Invoke-SafePsql @('-X','-w','-A','-t','-q','-v','ON_ERROR_STOP=1','-f',$sqlFile)
  $fixtureRows = @{}
  foreach ($line in ($result -split "`r?`n")) {
    if ($line -notmatch '^GFLEET_FIXTURE_RESULT\|(vehicle|booking|candidate)\|([a-z0-9_]+)\|([0-9a-fA-F-]{36})$') { continue }
    $fixtureRows["$($matches[1]):$($matches[2])"] = $matches[3].ToLowerInvariant()
  }
  $expectedRows = @('vehicle:base_1','vehicle:base_2','vehicle:base_3','vehicle:base_4','vehicle:base_5',
    'booking:disabled','booking:enabled','booking:early','booking:cancel','booking:concurrency',
    'candidate:candidate_a','candidate:candidate_b')
  foreach ($key in $expectedRows) { if (-not $fixtureRows.ContainsKey($key)) { throw 'Fixture transaction completed without its complete UUID manifest; inspect the disposable project before retrying.' } }

  Write-Output 'GFLEET disposable fixture preparation committed successfully.'
  Write-Output 'Synthetic vehicle UUIDs:'
  foreach ($i in 1..5) { Write-Output ("  base_{0}: {1}" -f $i,$fixtureRows["vehicle:base_$i"]) }
  Write-Output 'Approved booking UUIDs:'
  foreach ($key in @('disabled','enabled','early','cancel','concurrency')) { Write-Output ("  {0}: {1}" -f $key,$fixtureRows["booking:$key"]) }
  Write-Output 'Validated administrative boundary candidate UUIDs:'
  Write-Output ("  candidate_a: {0}" -f $fixtureRows['candidate:candidate_a'])
  Write-Output ("  candidate_b: {0}" -f $fixtureRows['candidate:candidate_b'])
  Write-Output 'Ready-to-copy integration fixture environment commands:'
  foreach ($name in $requiredEnv) { Write-Output ("`$env:{0} = '{1}'" -f $name,$testIds[$name]) }
  Write-Output ("`$env:GFLEET_TEST_VERIFIED_CANDIDATE_ID = '{0}'" -f $fixtureRows['candidate:candidate_a'])
  Write-Output ("`$env:GFLEET_TEST_DISABLED_BOOKING_ID = '{0}'" -f $fixtureRows['booking:disabled'])
  Write-Output ("`$env:GFLEET_TEST_ENABLED_BOOKING_ID = '{0}'" -f $fixtureRows['booking:enabled'])
  Write-Output ("`$env:GFLEET_TEST_EARLY_PICKUP_BOOKING_ID = '{0}'" -f $fixtureRows['booking:early'])
  Write-Output ("`$env:GFLEET_TEST_CANCEL_BOOKING_ID = '{0}'" -f $fixtureRows['booking:cancel'])
  Write-Output 'Ready-to-copy concurrency argument commands:'
  Write-Output ("`$bookingId = '{0}'" -f $fixtureRows['booking:concurrency'])
  Write-Output ("`$candidateAId = '{0}'" -f $fixtureRows['candidate:candidate_a'])
  Write-Output ("`$candidateBId = '{0}'" -f $fixtureRows['candidate:candidate_b'])
  Write-Output 'Candidates expire after 15 minutes; run the database suites promptly. No credentials were printed.'
}
finally {
  foreach ($name in $pgEnvNames) { [Environment]::SetEnvironmentVariable($name,$oldPgEnv[$name]) }
  Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}
