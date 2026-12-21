param(
  [Parameter(Mandatory = $true)][ValidatePattern('^[a-z0-9]{20}$')][string] $DisposableProjectRef,
  [Parameter(Mandatory = $true)][ValidatePattern('^[a-z0-9]{20}$')][string] $ConfirmDisposableProjectRef,
  [Parameter(Mandatory = $true)][ValidateSet('direct','session-pooler')][string] $ConnectionMethod,
  [Parameter(Mandatory = $true)][string] $ApprovedHost,
  [Parameter(Mandatory = $true)][ValidateRange(1,65535)][int] $ApprovedPort,
  [Parameter(Mandatory = $true)][string] $ApprovedUsername,
  [Parameter(Mandatory = $true)][string] $ApprovedDatabase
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

$fixtureEnv = [ordered]@{
  staff_auth_uid = 'GFLEET_TEST_STAFF_AUTH_UID'
  staff_profile_id = 'GFLEET_TEST_STAFF_PROFILE_ID'
  verified_candidate_id = 'GFLEET_TEST_VERIFIED_CANDIDATE_ID'
  admin_auth_uid = 'GFLEET_TEST_ADMIN_AUTH_UID'
  customer_auth_uid = 'GFLEET_TEST_CUSTOMER_AUTH_UID'
  disabled_pickup_booking_id = 'GFLEET_TEST_DISABLED_BOOKING_ID'
  enabled_pickup_booking_id = 'GFLEET_TEST_ENABLED_BOOKING_ID'
  early_pickup_booking_id = 'GFLEET_TEST_EARLY_PICKUP_BOOKING_ID'
  cancel_booking_id = 'GFLEET_TEST_CANCEL_BOOKING_ID'
}
$fixtureValues = @{}
foreach ($entry in $fixtureEnv.GetEnumerator()) {
  $value = [Environment]::GetEnvironmentVariable($entry.Value)
  if (-not $value -or $value -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    throw "Required disposable test fixture $($entry.Key) is missing or invalid."
  }
  $fixtureValues[$entry.Key] = $value
}
$bookingIds = @($fixtureValues.disabled_pickup_booking_id,$fixtureValues.enabled_pickup_booking_id,$fixtureValues.early_pickup_booking_id,$fixtureValues.cancel_booking_id)
if (($bookingIds | Select-Object -Unique).Count -ne 4) { throw 'The four disposable booking fixture IDs must be distinct.' }

$psql = Get-Command psql -ErrorAction SilentlyContinue
if (-not $psql) { throw 'psql is required.' }
$sqlFile = Join-Path $PSScriptRoot '..\supabase\tests\gfleet_booking_geofence_integration.sql'
if (-not (Test-Path -LiteralPath $sqlFile -PathType Leaf)) { throw 'The disposable integration SQL file is missing.' }
$sqlFile = (Resolve-Path -LiteralPath $sqlFile).Path

$pgEnvNames = @('PGHOST','PGPORT','PGDATABASE','PGUSER','PGPASSWORD','PGSSLMODE','PGOPTIONS')
$oldPgEnv = @{}
foreach ($name in $pgEnvNames) { $oldPgEnv[$name] = [Environment]::GetEnvironmentVariable($name) }
$tempDir = Join-Path ([IO.Path]::GetTempPath()) ("gfleet-geofence-disposable-integration-{0}" -f [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tempDir | Out-Null
$identityVerified = $false
$testMayHaveStarted = $false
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

try {
  $env:PGHOST = $databaseUri.Host
  $env:PGPORT = [string]$databaseUri.Port
  $env:PGDATABASE = $databaseName
  $env:PGUSER = $databaseUser
  if ($userInfo.Count -gt 1 -and $userInfo[1]) { $env:PGPASSWORD = [Uri]::UnescapeDataString($userInfo[1]) }
  else { Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue }
  $env:PGSSLMODE = 'require'
  $env:PGOPTIONS = '-c lock_timeout=5s -c statement_timeout=90s'

  # The first database request is a read-only identity probe.
  $identitySql = "SELECT current_database() || '|' || project_ref || '|' || environment || '|' || is_disposable::text FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='$DisposableProjectRef' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE;"
  $identity = Invoke-SafePsql @('-X','-w','-A','-t','-v','ON_ERROR_STOP=1','-c',$identitySql)
  if ($identity -cne "postgres|$DisposableProjectRef|disposable-test|true") { throw 'Disposable database identity marker did not match; no test writes were started.' }
  $identityVerified = $true

  $bookingSql = ($bookingIds | ForEach-Object { "'$_'::uuid" }) -join ','
  $pickupReadySql = (@($fixtureValues.disabled_pickup_booking_id,$fixtureValues.enabled_pickup_booking_id,$fixtureValues.cancel_booking_id) | ForEach-Object { "'$_'::uuid" }) -join ','
  $preflightSql = @"
SELECT CASE WHEN s.enabled IS FALSE AND s.gps_source_ready IS FALSE
  AND e.enabled IS TRUE
  AND NOT EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE booking_status::text='Active')
  AND (SELECT count(*) FROM public."BOOKINGS" WHERE booking_id IN ($bookingSql) AND booking_status::text='Approved')=4
  AND (SELECT count(DISTINCT vehicle_id) FROM public."BOOKINGS" WHERE booking_id IN ($bookingSql))=4
  AND (SELECT count(*) FROM public."BOOKINGS" b JOIN public."VEHICLE" v ON v.vehicle_id=b.vehicle_id
       WHERE b.booking_id IN ($bookingSql) AND v.status='Available'::public.status)=4
  AND (SELECT count(*) FROM public."BOOKINGS" WHERE booking_id IN ($pickupReadySql)
       AND start_date <= (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
       AND end_date > (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila'))=3
  AND EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE booking_id='$($fixtureValues.early_pickup_booking_id)'::uuid
       AND start_date > (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila'))
  AND EXISTS (SELECT 1 FROM private.gfleet_booking_boundary_candidates c
      WHERE c.candidate_id='$($fixtureValues.verified_candidate_id)'::uuid
        AND c.created_by='$($fixtureValues.staff_profile_id)'::uuid AND c.expires_at>clock_timestamp())
  THEN 'READY' ELSE 'NOT_READY' END
FROM private.gfleet_booking_geofence_settings s
CROSS JOIN private.gfleet_booking_engine_settings e
WHERE s.singleton IS TRUE AND e.singleton IS TRUE;
"@
  if ((Invoke-SafePsql @('-X','-w','-A','-t','-v','ON_ERROR_STOP=1','-c',$preflightSql)) -cne 'READY') {
    throw 'Disposable integration fixtures are not ready; require four distinct Approved bookings on Available vehicles, three currently within rental windows and one scheduled in the future.'
  }

  $arguments = @('-X','-w','-v','ON_ERROR_STOP=1','-v',"disposable_project_ref=$DisposableProjectRef")
  foreach ($key in $fixtureValues.Keys) { $arguments += @('-v',"${key}=$($fixtureValues[$key])") }
  $arguments += @('-f',('"' + $sqlFile.Replace('"','\"') + '"'))
  $stdout = Join-Path $tempDir 'integration.out'
  $stderr = Join-Path $tempDir 'integration.err'
  $testMayHaveStarted = $true
  $process = Start-Process -FilePath $psqlPath -WindowStyle Hidden -PassThru -ArgumentList $arguments -RedirectStandardOutput $stdout -RedirectStandardError $stderr
  if (-not $process.WaitForExit(120000)) {
    if (-not $process.HasExited) { $process.Kill(); [void]$process.WaitForExit(5000) }
    throw 'Disposable integration suite timed out; database output was suppressed.'
  }
  if ($process.ExitCode -ne 0) { throw "Disposable integration suite failed (psql exit code $($process.ExitCode)); database output was suppressed." }
  $output = [IO.File]::ReadAllText($stdout)
  if ($output -notmatch 'GFLEET_DISPOSABLE_INTEGRATION_COMPLETE') { throw 'Disposable integration suite completion marker was missing.' }
  Write-Output 'Disposable booking-geofence integration suite completed. GPS readiness was synthetic and test-only; geofencing was left disabled.'
}
finally {
  if ($identityVerified -and $testMayHaveStarted) {
    try {
      $adminReset = "SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','$($fixtureValues.admin_auth_uid)',false); SELECT public.gfleet_booking_geofence_set_enabled(false);"
      [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',$adminReset))
    } catch { }
    try { [void](Invoke-SafePsql @('-X','-w','-v','ON_ERROR_STOP=1','-c',"SET ROLE service_role; SELECT public.gfleet_booking_geofence_worker_heartbeat(false);")) } catch { }
  }
  foreach ($name in $pgEnvNames) { [Environment]::SetEnvironmentVariable($name,$oldPgEnv[$name]) }
  Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}
