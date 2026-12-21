param(
  [Parameter(Mandatory = $true)][ValidatePattern('^[a-z0-9]{20}$')][string] $DisposableProjectRef,
  [Parameter(Mandatory = $true)][ValidatePattern('^[a-z0-9]{20}$')][string] $ConfirmDisposableProjectRef,
  [Parameter(Mandatory = $true)][ValidateSet('direct','session-pooler')][string] $ConnectionMethod,
  [Parameter(Mandatory = $true)][string] $ApprovedHost,
  [Parameter(Mandatory = $true)][ValidateRange(1,65535)][int] $ApprovedPort,
  [Parameter(Mandatory = $true)][string] $ApprovedUsername,
  [Parameter(Mandatory = $true)][string] $ApprovedDatabase,
  [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-fA-F-]{36}$')][string] $BookingId,
  [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-fA-F-]{36}$')][string] $StaffAuthUid,
  [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-fA-F-]{36}$')][string] $StaffProfileId,
  [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-fA-F-]{36}$')][string] $AdminAuthUid,
  [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-fA-F-]{36}$')][string] $CandidateAId,
  [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-fA-F-]{36}$')][string] $CandidateBId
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
if ($ConnectionMethod -ceq 'direct' -and ($ApprovedHost -cne $expectedHost -or $ApprovedPort -ne 5432 -or $ApprovedUsername -cne $expectedUsername -or $ApprovedDatabase -cne 'postgres')) {
  throw 'Direct connection approval must exactly match this disposable project direct endpoint.'
}
if ($ConnectionMethod -ceq 'session-pooler' -and ($ApprovedHost -cne $expectedHost -or $ApprovedPort -ne 5432 -or $ApprovedUsername -cne $expectedUsername -or $ApprovedDatabase -cne 'postgres')) {
  throw 'Session Pooler approval must exactly match the owner-verified disposable endpoint.'
}
if ($databaseUri.Scheme -notin @('postgres','postgresql') -or
    $databaseUri.Host -cne $ApprovedHost -or $databaseUri.Port -ne $ApprovedPort -or
    $databaseName -cne $ApprovedDatabase -or $databaseUser -cne $ApprovedUsername -or
    $databaseUri.Query -or $databaseUri.Fragment) {
  throw 'Connection URL does not match the explicitly approved host, port, username, and database.'
}
if ($CandidateAId -eq $CandidateBId) { throw 'Two different unexpired boundary candidate IDs are required.' }
$psql = Get-Command psql -ErrorAction SilentlyContinue
if (-not $psql) { throw 'psql is required.' }

$pgEnvNames = @('PGHOST','PGPORT','PGDATABASE','PGUSER','PGPASSWORD','PGSSLMODE','PGOPTIONS')
$oldPgEnv = @{}
foreach ($name in $pgEnvNames) { $oldPgEnv[$name] = [Environment]::GetEnvironmentVariable($name) }
$tempDir = Join-Path ([IO.Path]::GetTempPath()) ("gfleet-geofence-disposable-concurrency-{0}" -f [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tempDir | Out-Null
$identityVerified = $false
$syntheticHeartbeatSet = $false
$psqlPath = $psql.Source

function Invoke-SafePsql([string[]] $Arguments) {
  $savedPreference = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $captured = @(& $psqlPath @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
  } catch {
    throw 'Disposable database test command could not start; command details were suppressed.'
  } finally { $ErrorActionPreference = $savedPreference }
  if ($exitCode -ne 0) { throw "Disposable database test command failed (psql exit code $exitCode); database output was suppressed." }
  return ($captured -join "`n").Trim()
}

function Start-PsqlFile([string] $SqlPath,[string] $OutPath,[string] $ErrPath) {
  $arguments = "-X -w -v ON_ERROR_STOP=1 -f `"$SqlPath`""
  return Start-Process -FilePath $psqlPath -WindowStyle Hidden -PassThru -ArgumentList $arguments -RedirectStandardOutput $OutPath -RedirectStandardError $ErrPath
}

function Wait-PsqlProcess([System.Diagnostics.Process] $Process,[int] $TimeoutMs,[string] $FailureText) {
  if (-not $Process.WaitForExit($TimeoutMs)) {
    if (-not $Process.HasExited) { $Process.Kill(); [void]$Process.WaitForExit(5000) }
    throw $FailureText
  }
  if ($Process.ExitCode -ne 0) { throw "$FailureText (psql exit code $($Process.ExitCode)); database output was suppressed." }
}

try {
  $env:PGHOST = $databaseUri.Host
  $env:PGPORT = [string]$databaseUri.Port
  $env:PGDATABASE = $databaseName
  $env:PGUSER = $databaseUser
  if ($userInfo.Count -gt 1 -and $userInfo[1]) { $env:PGPASSWORD = [Uri]::UnescapeDataString($userInfo[1]) }
  else { Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue }
  $env:PGSSLMODE = 'require'
  $env:PGOPTIONS = '-c lock_timeout=5s -c statement_timeout=30s'

  # This identity probe is the first database request. No fixture query or write runs before it passes.
  $identitySql = "SELECT current_database() || '|' || project_ref || '|' || environment || '|' || is_disposable::text FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='$DisposableProjectRef' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE;"
  $identity = Invoke-SafePsql @('-X','-w','-A','-t','-v','ON_ERROR_STOP=1','-c',$identitySql)
  if ($identity -cne "postgres|$DisposableProjectRef|disposable-test|true") { throw 'Disposable database identity marker did not match; no test writes were started.' }
  $identityVerified = $true

  $initialState = Invoke-SafePsql @('-X','-w','-A','-t','-v','ON_ERROR_STOP=1','-c',"SELECT CASE WHEN enabled IS FALSE AND gps_source_ready IS FALSE THEN 'CLEAN' ELSE 'NOT_CLEAN' END FROM private.gfleet_booking_geofence_settings WHERE singleton IS TRUE;")
  if ($initialState -cne 'CLEAN') { throw 'Disposable test settings must start with geofencing and GPS source readiness both disabled.' }
  [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',"SET ROLE service_role; SELECT public.gfleet_booking_geofence_worker_heartbeat(true);"))
  $syntheticHeartbeatSet = $true

  $preflight = @"
SELECT CASE WHEN b.booking_status::text='Approved'
  AND s.enabled IS FALSE
  AND s.gps_source_ready IS TRUE
  AND s.gps_worker_last_seen_at > clock_timestamp()-interval '90 seconds'
  AND NOT EXISTS (SELECT 1 FROM public."BOOKINGS" active_booking WHERE active_booking.booking_status::text='Active')
  AND '$CandidateAId'::uuid<>'$CandidateBId'::uuid
  AND (SELECT count(*) FROM private.gfleet_booking_boundary_candidates c
       WHERE c.candidate_id IN ('$CandidateAId'::uuid,'$CandidateBId'::uuid)
         AND c.created_by='$StaffProfileId'::uuid AND c.expires_at>clock_timestamp())=2
  AND NOT EXISTS (SELECT 1 FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" a WHERE a.booking_id=b.booking_id)
  AND b.start_date <= (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
  AND b.end_date > (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
  AND EXISTS (SELECT 1 FROM public."VEHICLE" v
              WHERE v.vehicle_id=b.vehicle_id AND v.status='Available'::public.status)
  THEN 'READY' ELSE 'NOT_READY' END
FROM public."BOOKINGS" b CROSS JOIN private.gfleet_booking_geofence_settings s
WHERE b.booking_id='$BookingId'::uuid AND s.singleton;
"@
  if ((Invoke-SafePsql @('-X','-w','-A','-t','-v','ON_ERROR_STOP=1','-c',$preflight)) -cne 'READY') {
    throw 'Disposable concurrency fixture is not ready: require disabled geofencing, no Active bookings, test-only synthetic readiness, one Approved booking, and two verified staff-owned candidates.'
  }

  $enableSql = @"
SET lock_timeout='5s';
SET statement_timeout='30s';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','$AdminAuthUid',false);
SELECT public.gfleet_booking_geofence_set_enabled(true);
"@
  [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',$enableSql))

  $sessionFiles = @()
  $candidateIds = @($CandidateAId,$CandidateBId)
  for ($i = 0; $i -lt 2; $i++) {
    $sqlPath = Join-Path $tempDir "assign-session-$i.sql"
    $outPath = Join-Path $tempDir "assign-session-$i.out"
    $errPath = Join-Path $tempDir "assign-session-$i.err"
    $sql = @"
SET lock_timeout='5s';
SET statement_timeout='30s';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','$StaffAuthUid',false);
SELECT public.gfleet_booking_geofence_assign('$BookingId'::uuid,'$($candidateIds[$i])'::uuid);
"@
    [IO.File]::WriteAllText($sqlPath, $sql, [Text.UTF8Encoding]::new($false))
    $process = Start-PsqlFile $sqlPath $outPath $errPath
    $sessionFiles += [pscustomobject]@{ Process = $process; Out = $outPath; Err = $errPath }
  }
  foreach ($session in $sessionFiles) { Wait-PsqlProcess $session.Process 45000 'Concurrent assignment session timed out or failed.' }
  $state = Invoke-SafePsql @('-X','-w','-A','-t','-F','|','-v','ON_ERROR_STOP=1','-c',"SELECT count(*) FILTER (WHERE assignment_status IN ('ready','active')), count(*) FILTER (WHERE assignment_status='replaced') FROM public.`"BOOKING_GEOFENCE_ASSIGNMENTS`" WHERE booking_id='$BookingId'::uuid;")
  if ($state -cne '1|1') { throw 'Concurrent assignment did not leave one current snapshot and one retained replaced snapshot.' }

  $pickupSql = @"
SET lock_timeout='5s';
SET statement_timeout='30s';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','$StaffAuthUid',false);
SELECT public.gfleet_booking_pickup('$BookingId'::uuid);
"@
  [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',$pickupSql))
  $activeState = Invoke-SafePsql @('-X','-w','-A','-t','-F','|','-v','ON_ERROR_STOP=1','-c',"SELECT assignment_id::text,clock_timestamp()::text FROM public.`"BOOKING_GEOFENCE_ASSIGNMENTS`" WHERE booking_id='$BookingId'::uuid AND assignment_status='active';")
  $activeParts = $activeState.Split('|')
  if ($activeParts.Count -ne 2 -or -not $activeParts[0]) { throw 'Could not resolve the active assignment for the event/return race.' }
  $assignmentId = $activeParts[0]
  $eventAt = $activeParts[1]
  $eventKey = [Guid]::NewGuid().ToString()
  $eventSqlPath = Join-Path $tempDir 'event-session.sql'
  $returnSqlPath = Join-Path $tempDir 'return-session.sql'
  $eventOut = Join-Path $tempDir 'event-session.out'
  $eventErr = Join-Path $tempDir 'event-session.err'
  $returnOut = Join-Path $tempDir 'return-session.out'
  $returnErr = Join-Path $tempDir 'return-session.err'
  [IO.File]::WriteAllText($eventSqlPath, "SET lock_timeout='5s';`r`nSET statement_timeout='30s';`r`nSET ROLE service_role;`r`nSELECT pg_sleep(0.75);`r`nSELECT public.gfleet_booking_geofence_record_event('$assignmentId'::uuid,jsonb_build_object('event_type','entry','latitude',7.5,'longitude',124.5,'occurred_at','$eventAt'::timestamptz,'idempotency_key','$eventKey'));`r`n", [Text.UTF8Encoding]::new($false))
  $returnSql = @"
SET lock_timeout='5s';
SET statement_timeout='30s';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','$StaffAuthUid',false);
SELECT pg_sleep(0.75);
SELECT public.gfleet_booking_return('$BookingId'::uuid);
"@
  [IO.File]::WriteAllText($returnSqlPath, $returnSql, [Text.UTF8Encoding]::new($false))
  $eventProcess = Start-PsqlFile $eventSqlPath $eventOut $eventErr
  $returnProcess = Start-PsqlFile $returnSqlPath $returnOut $returnErr
  Wait-PsqlProcess $eventProcess 45000 'Concurrent event session timed out or failed.'
  Wait-PsqlProcess $returnProcess 45000 'Concurrent return session timed out or failed.'
  $finalQuery = @"
SELECT b.booking_status::text||'|'||a.assignment_status||'|'||count(e.event_id)::text
FROM public."BOOKINGS" b JOIN public."BOOKING_GEOFENCE_ASSIGNMENTS" a
  ON a.booking_id=b.booking_id AND a.assignment_status='completed'
LEFT JOIN public."BOOKING_GEOFENCE_EVENTS" e ON e.assignment_id=a.assignment_id AND e.idempotency_key='$eventKey'
WHERE b.booking_id='$BookingId'::uuid GROUP BY b.booking_status,a.assignment_status;
"@
  if ((Invoke-SafePsql @('-X','-w','-A','-t','-v','ON_ERROR_STOP=1','-c',$finalQuery)) -cne 'Completed|completed|1') {
    throw 'Concurrent return and event did not preserve the booking, assignment window, and event.'
  }

  $disableSql = @"
SET lock_timeout='5s';
SET statement_timeout='30s';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','$AdminAuthUid',false);
SELECT public.gfleet_booking_geofence_set_enabled(false);
"@
  [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',$disableSql))
  Write-Output 'Disposable concurrency checks completed: independent sessions retained one current and one replaced assignment, return serialized with an in-window event, and the feature switch was turned off.'
}
finally {
  if ($identityVerified) {
    try {
      $disableSql = "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','$AdminAuthUid',false); SELECT public.gfleet_booking_geofence_set_enabled(false);"
      [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',$disableSql))
    } catch { }
    if ($syntheticHeartbeatSet) {
      try { [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',"SET ROLE service_role; SELECT public.gfleet_booking_geofence_worker_heartbeat(false);")) } catch { }
    }
  }
  foreach ($name in $pgEnvNames) { [Environment]::SetEnvironmentVariable($name,$oldPgEnv[$name]) }
  Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}
