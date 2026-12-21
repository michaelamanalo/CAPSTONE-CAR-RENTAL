[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][ValidatePattern('^[a-z0-9]{20}$')][string] $DisposableProjectRef,
  [Parameter(Mandatory=$true)][ValidatePattern('^[a-z0-9]{20}$')][string] $ConfirmDisposableProjectRef,
  [Parameter(Mandatory=$true)][ValidateSet('direct','session-pooler')][string] $ConnectionMethod,
  [Parameter(Mandatory=$true)][string] $ApprovedHost,
  [Parameter(Mandatory=$true)][ValidateRange(1,65535)][int] $ApprovedPort,
  [Parameter(Mandatory=$true)][string] $ApprovedUsername,
  [Parameter(Mandatory=$true)][string] $ApprovedDatabase,
  [switch] $SkipBoundaryProvider
)

$ErrorActionPreference = 'Stop'
$script:stageNames = [ordered]@{
  '01'='PowerShell/runtime prerequisites and required environment'
  '02'='Disposable endpoint tuple and protected-project rejection'
  '03'='PostgreSQL authentication and disposable identity marker'
  '04'='Existing synthetic admin, staff, and customer profiles'
  '05'='Booking engine, geofence switch, and GPS readiness'
  '06'='Existing GFTEST vehicle count, availability, and tracker IDs'
  '07'='Approved/Active booking and ready/active assignment conflicts'
  '08'='Historical expired boundary candidates'
  '09'='Required RPC definitions, grants, and candidate cleanup behavior'
  '10'='VEHICLE schema types and tracker constraints'
  '11'='Actual fixture SQL preflight in a read-only transaction'
  '12'='Creation SQL template substitution and placeholder scan (no execution)'
  '13'='Administrative-boundary provider and geometry validation'
  '14'='Historical-record preservation gate for later fixture creation'
}
$script:stageResults = [ordered]@{}
foreach ($id in $script:stageNames.Keys) { $script:stageResults[$id] = [pscustomobject]@{Status='NOT RUN';Detail=''} }
$activeStage = '01'
$tempDir = $null
$savedPgEnv = @{}
$pgEnvNames = @('PGHOST','PGPORT','PGDATABASE','PGUSER','PGPASSWORD','PGSSLMODE','PGOPTIONS','PGCONNECT_TIMEOUT')
$expiredCandidateCount = $null
$candidateRegisterPurgesExpired = $null
$identityVerified = $false
$exitCode = 1
foreach($name in $pgEnvNames){$savedPgEnv[$name]=[Environment]::GetEnvironmentVariable($name)}

function Set-Stage([string] $Id,[string] $Status,[string] $Detail) {
  $script:stageResults[$Id] = [pscustomobject]@{Status=$Status;Detail=$Detail}
}

function Set-OwnerOnlyAcl([string] $Path,[switch] $Directory) {
  # Change the DACL of an existing, owner-controlled path. Do not attempt
  # to reassign ownership, which can require SeRestorePrivilege on Windows.
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent().User
  $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
  $acl.SetAccessRuleProtection($true,$false)
  foreach ($existingRule in @($acl.Access)) {
    [void]$acl.RemoveAccessRuleSpecific($existingRule)
  }
  if ($Directory) {
    $rule = New-Object Security.AccessControl.FileSystemAccessRule($identity,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
  } else {
    $rule = New-Object Security.AccessControl.FileSystemAccessRule($identity,'FullControl','Allow')
  }
  [void]$acl.AddAccessRule($rule)
  Set-Acl -LiteralPath $Path -AclObject $acl -ErrorAction Stop
}

function Get-SourceLine([string] $Text,[string] $Needle) {
  $index = $Text.IndexOf($Needle,[StringComparison]::Ordinal)
  if ($index -lt 0) { return 'unknown' }
  return ([regex]::Matches($Text.Substring(0,$index),"`n")).Count + 1
}

function Save-UnclassifiedDiagnostic([string] $Text) {
  if (-not $env:LOCALAPPDATA) { return 'unclassified error suppressed; secure local evidence path unavailable' }
  $path=$null
  try {
    $dir = Join-Path $env:LOCALAPPDATA 'GFLEET\diagnostics'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Set-OwnerOnlyAcl $dir -Directory
    $path = Join-Path $dir ("fixture-debug-{0}.log" -f [Guid]::NewGuid().ToString('N'))
    # Secure an empty file before writing unclassified diagnostic contents.
    New-Item -ItemType File -Path $path -ErrorAction Stop | Out-Null
    Set-OwnerOnlyAcl $path
    [IO.File]::WriteAllText($path,$Text,[Text.UTF8Encoding]::new($false))
    return "unclassified PostgreSQL output saved owner-only under LOCALAPPDATA\GFLEET\diagnostics as $([IO.Path]::GetFileName($path))"
  } catch {
    if($path -and (Test-Path -LiteralPath $path -PathType Leaf)){Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue}
    $failureType=$_.Exception.GetType().Name -replace '[^A-Za-z0-9_]',''
    if(-not $failureType){$failureType='UnknownStorageError'}
    return "diagnostic storage failed ($failureType); unclassified PostgreSQL output suppressed"
  }
}

function Get-SafeDatabaseFailure([string] $RawOutput) {
  $sqlState = $null
  if ($RawOutput -match '(?im)(?:SQLSTATE\s*[:= ]\s*|(?:ERROR|FATAL):\s+)([0-9A-Z]{5})(?=[:\s])') { $sqlState = $Matches[1] }
  if (-not $sqlState -and $RawOutput -match '(?i)password authentication failed') { $sqlState = '28P01' }
  if ($RawOutput -match '(?i)password authentication failed|no password supplied|authentication failed') {
    return [pscustomobject]@{Category='PostgreSQL authentication rejected';SqlState=$sqlState;Detail='credential values suppressed'}
  }
  if ($sqlState -eq '42P01') {
    if ($RawOutput -match '(?i)missing\s+FROM-clause\s+entry\s+for\s+table\s+"([A-Za-z_][A-Za-z0-9_$]{0,62})"') {
      return [pscustomobject]@{Category='PostgreSQL unresolved table or CTE reference';SqlState=$sqlState;Detail=('unresolved FROM-clause reference "'+$Matches[1]+'"')}
    }
    if ($RawOutput -match '(?i)\brelation\s+"([^"]{1,160})"\s+does not exist') {
      $relation=$Matches[1]
      if($relation -match '^[A-Za-z0-9_.$-]+$'){return [pscustomobject]@{Category='PostgreSQL relation missing';SqlState=$sqlState;Detail=('missing relation "'+$relation+'"')}}
    }
    if ($RawOutput -match '(?i)\brelation\s+([A-Za-z_][A-Za-z0-9_.$-]{0,159})\s+does not exist') {
      return [pscustomobject]@{Category='PostgreSQL relation missing';SqlState=$sqlState;Detail=('missing relation '+$Matches[1])}
    }
    $saved=Save-UnclassifiedDiagnostic $RawOutput
    return [pscustomobject]@{Category='PostgreSQL undefined table or alias';SqlState=$sqlState;Detail=('identifier not safely parsed; '+$saved)}
  }
  if ($RawOutput -match '(?i)could not connect|connection timed out|connection refused|no route to host|could not translate host name') {
    return [pscustomobject]@{Category='PostgreSQL connection failed';SqlState=$sqlState;Detail='endpoint details suppressed'}
  }
  if ($RawOutput -match '(?i)GFLEET_FIXTURE_[A-Z0-9_]+') {
    $token = $Matches[0]
    return [pscustomobject]@{Category='Fixture precondition rejected';SqlState=$sqlState;Detail=$token}
  }
  if($sqlState -eq '42703'){
    if($RawOutput -match '(?i)column\s+"?((?:[A-Za-z_][A-Za-z0-9_$]*\.)?[A-Za-z_][A-Za-z0-9_$]{0,62})"?\s+does not exist'){
      $column=$Matches[1]
      if($column -match '^[A-Za-z_][A-Za-z0-9_$]*(?:\.[A-Za-z_][A-Za-z0-9_$]*)?$'){return [pscustomobject]@{Category='PostgreSQL undefined column';SqlState=$sqlState;Detail=('column reference "'+$column+'" is undefined')}}
    }
    return [pscustomobject]@{Category='PostgreSQL undefined column';SqlState=$sqlState;Detail='column name could not be safely parsed; SQL text suppressed'}
  }
  if ($sqlState -eq '42725') { return [pscustomobject]@{Category='PostgreSQL ambiguous function';SqlState=$sqlState;Detail='function call is ambiguous; raw SQL suppressed'} }
  if ($sqlState -eq '42601') { return [pscustomobject]@{Category='PostgreSQL SQL syntax error';SqlState=$sqlState;Detail='SQL text suppressed'} }
  if ($sqlState -eq '42501') { return [pscustomobject]@{Category='PostgreSQL permission denied';SqlState=$sqlState;Detail='database object details suppressed'} }
  if ($sqlState -in @('42703','42883','42804','42846')) { return [pscustomobject]@{Category='PostgreSQL schema or function contract mismatch';SqlState=$sqlState;Detail='object names and SQL text suppressed'} }
  if ($sqlState -eq '55P03') { return [pscustomobject]@{Category='PostgreSQL lock timeout';SqlState=$sqlState;Detail='lock wait stopped by configured timeout'} }
  $saved = Save-UnclassifiedDiagnostic $RawOutput
  return [pscustomobject]@{Category='Unclassified PostgreSQL failure';SqlState=$sqlState;Detail=$saved}
}

function Invoke-PsqlFile([string] $Path) {
  $captured = @()
  $oldPreference=$ErrorActionPreference
  $ErrorActionPreference='Continue'
  try { $captured = @(& $script:psqlPath '-X' '-w' '-A' '-t' '-q' '-v' 'ON_ERROR_STOP=1' '-v' 'VERBOSITY=verbose' '-f' $Path 2>&1); $code = $LASTEXITCODE }
  catch { $ErrorActionPreference=$oldPreference;return [pscustomobject]@{Ok=$false;Output='';ExitCode=127;Failure=[pscustomobject]@{Category='psql could not start';SqlState=$null;Detail=('process start category='+$_.Exception.GetType().Name)}} }
  finally { $ErrorActionPreference=$oldPreference }
  $output = ($captured | ForEach-Object { [string]$_ }) -join "`n"
  if ($code -ne 0) { return [pscustomobject]@{Ok=$false;Output='';ExitCode=$code;Failure=(Get-SafeDatabaseFailure $output)} }
  return [pscustomobject]@{Ok=$true;Output=$output.Trim();ExitCode=0;Failure=$null}
}

function Write-DiagnosticSql([string] $Name,[string] $Sql,[switch] $ReadOnly) {
  $path = Join-Path $tempDir ($Name + '.sql')
  if ($ReadOnly) { $Sql = "BEGIN TRANSACTION READ ONLY;`r`n$Sql`r`nROLLBACK;`r`n" }
  [IO.File]::WriteAllText($path,$Sql,[Text.UTF8Encoding]::new($false))
  return $path
}

function Invoke-ReadOnlyCheck([string] $Name,[string] $Sql) {
  $path = Write-DiagnosticSql $Name $Sql -ReadOnly
  return Invoke-PsqlFile $path
}

try {
  $activeStage='01'
  $requiredEnv=@(
    'GFLEET_ENV','GFLEET_DISPOSABLE_PROJECT_REF','GFLEET_DISPOSABLE_CONNECTION_METHOD',
    'GFLEET_DISPOSABLE_APPROVED_HOST','GFLEET_DISPOSABLE_APPROVED_PORT',
    'GFLEET_DISPOSABLE_APPROVED_USERNAME','GFLEET_DISPOSABLE_APPROVED_DATABASE',
    'GFLEET_DISPOSABLE_DATABASE_URL','PGPASSFILE','GFLEET_BOUNDARY_USER_AGENT',
    'GFLEET_TEST_STAFF_AUTH_UID','GFLEET_TEST_STAFF_PROFILE_ID',
    'GFLEET_TEST_ADMIN_AUTH_UID','GFLEET_TEST_ADMIN_PROFILE_ID',
    'GFLEET_TEST_CUSTOMER_AUTH_UID','GFLEET_TEST_CUSTOMER_PROFILE_ID'
  )
  $missing=@($requiredEnv | Where-Object { -not [Environment]::GetEnvironmentVariable($_) })
  if ($missing.Count) { throw 'Missing required disposable debugger environment variables: ' + ($missing -join ', ') }
  $psql=Get-Command psql -ErrorAction SilentlyContinue
  $node=Get-Command node -ErrorAction SilentlyContinue
  if (-not $psql -or -not $node) { throw 'psql and Node.js must both be available on PATH.' }
  if (-not (Test-Path -LiteralPath $env:PGPASSFILE -PathType Leaf)) { throw 'PGPASSFILE must reference an existing local PostgreSQL password file.' }
  if ($env:GFLEET_ENV -cne 'disposable-test' -or $env:GFLEET_DISPOSABLE_PROJECT_REF -cne $DisposableProjectRef) { throw 'The disposable environment variables do not match the explicit project confirmation.' }
  if ($env:GFLEET_BOUNDARY_USER_AGENT.Trim().Length -lt 10 -or $env:GFLEET_BOUNDARY_USER_AGENT -match '[\r\n]') { throw 'The Nominatim User-Agent must be identifying and single-line.' }
  $identityEnvNames=@('GFLEET_TEST_STAFF_AUTH_UID','GFLEET_TEST_STAFF_PROFILE_ID','GFLEET_TEST_ADMIN_AUTH_UID','GFLEET_TEST_ADMIN_PROFILE_ID','GFLEET_TEST_CUSTOMER_AUTH_UID','GFLEET_TEST_CUSTOMER_PROFILE_ID')
  foreach($name in $identityEnvNames){if([Environment]::GetEnvironmentVariable($name) -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'){throw "Synthetic identity variable $name is not a UUID."}}
  $profileIds=@($env:GFLEET_TEST_STAFF_PROFILE_ID,$env:GFLEET_TEST_ADMIN_PROFILE_ID,$env:GFLEET_TEST_CUSTOMER_PROFILE_ID | ForEach-Object {$_.ToLowerInvariant()} | Select-Object -Unique)
  $authIds=@($env:GFLEET_TEST_STAFF_AUTH_UID,$env:GFLEET_TEST_ADMIN_AUTH_UID,$env:GFLEET_TEST_CUSTOMER_AUTH_UID | ForEach-Object {$_.ToLowerInvariant()} | Select-Object -Unique)
  if($profileIds.Count -ne 3 -or $authIds.Count -ne 3){throw 'Configured synthetic profile/Auth UUIDs must be distinct.'}
  Set-Stage '01' 'PASS' 'runtime, local passfile presence, boundary helper prerequisites, and six UUID formats verified; values suppressed'

  $activeStage='02'
  if ($DisposableProjectRef -cne $ConfirmDisposableProjectRef) { throw 'Explicit project confirmation did not match.' }
  $protectedRefs=@('aoeyobbowvqcqaspeskj','jvpqereqibagkqpcjnav',$env:GFLEET_STAGING_PROJECT_REF,$env:GFLEET_PRODUCTION_PROJECT_REF) | Where-Object { $_ }
  if ($DisposableProjectRef -in $protectedRefs) { throw 'Operational staging and production project references are forbidden.' }
  $expectedHost=if($ConnectionMethod -ceq 'direct'){"db.$DisposableProjectRef.supabase.co"}else{'aws-0-ap-northeast-1.pooler.supabase.com'}
  $expectedUser=if($ConnectionMethod -ceq 'direct'){'postgres'}else{"postgres.$DisposableProjectRef"}
  if($env:GFLEET_DISPOSABLE_CONNECTION_METHOD -cne $ConnectionMethod -or $env:GFLEET_DISPOSABLE_APPROVED_HOST -cne $ApprovedHost -or $env:GFLEET_DISPOSABLE_APPROVED_PORT -cne [string]$ApprovedPort -or $env:GFLEET_DISPOSABLE_APPROVED_USERNAME -cne $ApprovedUsername -or $env:GFLEET_DISPOSABLE_APPROVED_DATABASE -cne $ApprovedDatabase){throw 'Endpoint approval parameters and environment values do not match.'}
  if($ApprovedHost -cne $expectedHost -or $ApprovedPort -ne 5432 -or $ApprovedUsername -cne $expectedUser -or $ApprovedDatabase -cne 'postgres'){throw 'Approved endpoint tuple does not match the exact disposable connection method.'}
  try{$databaseUri=[Uri]$env:GFLEET_DISPOSABLE_DATABASE_URL}catch{throw 'Disposable database URL is malformed; its value is suppressed.'}
  $urlUserInfo=@($databaseUri.UserInfo -split ':',2)
  $urlUser=if($urlUserInfo.Count){[Uri]::UnescapeDataString($urlUserInfo[0])}else{''}
  $urlDatabase=[Uri]::UnescapeDataString($databaseUri.AbsolutePath.TrimStart('/'))
  if($urlUserInfo.Count -gt 1 -and $urlUserInfo[1]){throw 'Credential-bearing database URLs are forbidden; use the local PostgreSQL password file.'}
  if($databaseUri.Scheme -notin @('postgres','postgresql') -or $databaseUri.Host -cne $ApprovedHost -or $databaseUri.Port -ne $ApprovedPort -or $urlUser -cne $ApprovedUsername -or $urlDatabase -cne $ApprovedDatabase -or $databaseUri.Query -or $databaseUri.Fragment){throw 'Connection URL does not match the exact approved host, port, username, and database.'}
  Set-Stage '02' 'PASS' 'explicit disposable project, exact approved endpoint tuple, URL match, and protected-reference rejection verified; URL suppressed'

  $activeStage='03'
  $script:psqlPath=$psql.Source
  if(-not $script:psqlPath){$script:psqlPath=$psql.Path}
  $tempDir=Join-Path ([IO.Path]::GetTempPath()) ("gfleet-fixture-debug-{0}" -f [Guid]::NewGuid())
  New-Item -ItemType Directory -Path $tempDir | Out-Null
  Set-OwnerOnlyAcl $tempDir -Directory
  $env:PGHOST=$ApprovedHost;$env:PGPORT=[string]$ApprovedPort;$env:PGDATABASE=$ApprovedDatabase;$env:PGUSER=$ApprovedUsername
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  $env:PGSSLMODE='require';$env:PGOPTIONS='-c lock_timeout=5s -c statement_timeout=30s';$env:PGCONNECT_TIMEOUT='10'
  $identitySql="-- GFLEET_DEBUG:IDENTITY`r`nSELECT current_database()||'|'||project_ref||'|'||environment||'|'||purpose||'|'||is_disposable::text FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='$DisposableProjectRef' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE;"
  $identityPath=Write-DiagnosticSql 'identity' $identitySql
  $identityResult=Invoke-PsqlFile $identityPath
  if(-not $identityResult.Ok){$f=$identityResult.Failure;$detail=$f.Category;if($f.SqlState){$detail+=" (SQLSTATE $($f.SqlState))"};$detail+="; $($f.Detail)";throw $detail}
  if($identityResult.Output -cne "postgres|$DisposableProjectRef|disposable-test|gfleet-booking-geofence-dry-run|true"){throw 'Database identity marker did not exactly match the confirmed disposable project.'}
  $identityVerified=$true
  Set-Stage '03' 'PASS' 'PostgreSQL accepted the local passfile and returned the exact disposable identity marker'

  $runnerPath=Join-Path $PSScriptRoot 'prepare-gfleet-booking-geofence-fixtures.ps1'
  $runnerText=[IO.File]::ReadAllText($runnerPath)
  $stageSql=@{
    '04'=@"
-- GFLEET_DEBUG:STAGE_04
SELECT 'IDENTITIES|'||CASE WHEN (SELECT count(*) FROM public."USERS" WHERE is_active IS TRUE AND
 ((user_id='$($env:GFLEET_TEST_STAFF_PROFILE_ID)'::uuid AND auth_user_id='$($env:GFLEET_TEST_STAFF_AUTH_UID)'::uuid AND role::text='staff') OR
  (user_id='$($env:GFLEET_TEST_ADMIN_PROFILE_ID)'::uuid AND auth_user_id='$($env:GFLEET_TEST_ADMIN_AUTH_UID)'::uuid AND role::text='admin') OR
  (user_id='$($env:GFLEET_TEST_CUSTOMER_PROFILE_ID)'::uuid AND auth_user_id='$($env:GFLEET_TEST_CUSTOMER_AUTH_UID)'::uuid AND role::text='customer')))=3 THEN 'PASS' ELSE 'FAIL' END;
"@
    '05'=@'
-- GFLEET_DEBUG:STAGE_05
SELECT 'SETTINGS|'||CASE WHEN
 (SELECT count(*) FROM private.gfleet_booking_engine_settings WHERE singleton IS TRUE AND enabled IS TRUE)=1 AND
 (SELECT count(*) FROM private.gfleet_booking_geofence_settings WHERE singleton IS TRUE AND enabled IS FALSE AND gps_source_ready IS FALSE)=1
 THEN 'PASS' ELSE 'FAIL' END;
'@
    '06'=@'
-- GFLEET_DEBUG:STAGE_06
SELECT 'VEHICLES|'||CASE WHEN
 (SELECT count(*) FROM public."VEHICLE" WHERE plate_number::text ILIKE 'GFTEST%' AND plate_number::text NOT ILIKE 'GFTEST-GF-%')=3 AND
 (SELECT count(*) FROM public."VEHICLE" WHERE plate_number::text ILIKE 'GFTEST%' AND plate_number::text NOT ILIKE 'GFTEST-GF-%' AND status='Available'::public.status AND is_active IS TRUE AND tracker_device_id IS NOT NULL AND btrim(tracker_device_id::text)<>'' AND rental_rate_per_day>=0)=3 AND
 NOT EXISTS(SELECT 1 FROM public."VEHICLE" WHERE plate_number::text ILIKE 'GFTEST-GF-%')
 THEN 'PASS' ELSE 'FAIL' END;
'@
    '07'=@'
-- GFLEET_DEBUG:STAGE_07
SELECT 'BOOKINGS_ASSIGNMENTS|'||CASE WHEN
 NOT EXISTS(SELECT 1 FROM public."BOOKINGS" WHERE booking_status::text='Active') AND
 NOT EXISTS(SELECT 1 FROM public."BOOKINGS" WHERE booking_status::text='Approved' AND end_date>(pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')) AND
 NOT EXISTS(SELECT 1 FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_status IN ('ready','active'))
 THEN 'PASS' ELSE 'FAIL' END;
'@
    '08'=@'
-- GFLEET_DEBUG:STAGE_08
SELECT 'EXPIRED_CANDIDATES|'||count(*)::text FROM private.gfleet_booking_boundary_candidates WHERE expires_at<=clock_timestamp();
'@
    '09'=@'
-- GFLEET_DEBUG:STAGE_09_RPC
WITH f AS (SELECT to_regprocedure('public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text)') AS create_fn,
 to_regprocedure('public.gfleet_booking_approve(uuid)') AS approve_fn,
 to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)') AS candidate_fn,
 to_regprocedure('public.gfleet_booking_geofence_assign(uuid,uuid)') AS assign_fn,
 to_regprocedure('public.gfleet_booking_geofence_assign(uuid,jsonb)') AS untrusted_geometry_fn,
 to_regprocedure('public.gfleet_booking_pickup(uuid)') AS pickup_fn,
 to_regprocedure('public.gfleet_booking_return(uuid)') AS return_fn,
 to_regprocedure('public.gfleet_booking_cancel(uuid,text)') AS cancel_fn),
secure AS (SELECT f.*,
 (SELECT count(*)=7 FROM pg_catalog.pg_proc p WHERE p.oid IN (f.create_fn,f.approve_fn,f.candidate_fn,f.assign_fn,f.pickup_fn,f.return_fn,f.cancel_fn) AND p.prosecdef) AS security_definer,
  (SELECT count(*)=7 FROM pg_catalog.pg_proc p WHERE p.oid IN (f.create_fn,f.approve_fn,f.candidate_fn,f.assign_fn,f.pickup_fn,f.return_fn,f.cancel_fn)) AS all_present
 FROM f),
 checks AS (SELECT secure.*,
  concat_ws(';',
   CASE WHEN create_fn IS NULL THEN 'MISSING_RPC=public.gfleet_booking_create_staff' END,
   CASE WHEN approve_fn IS NULL THEN 'MISSING_RPC=public.gfleet_booking_approve' END,
   CASE WHEN candidate_fn IS NULL THEN 'MISSING_RPC=public.gfleet_booking_boundary_candidate_register' END,
   CASE WHEN assign_fn IS NULL THEN 'MISSING_RPC=public.gfleet_booking_geofence_assign(uuid,uuid)' END,
   CASE WHEN pickup_fn IS NULL THEN 'MISSING_RPC=public.gfleet_booking_pickup(uuid)' END,
   CASE WHEN return_fn IS NULL THEN 'MISSING_RPC=public.gfleet_booking_return(uuid)' END,
   CASE WHEN cancel_fn IS NULL THEN 'MISSING_RPC=public.gfleet_booking_cancel(uuid,text)' END,
   CASE WHEN untrusted_geometry_fn IS NOT NULL THEN 'UNTRUSTED_GEOMETRY_OVERLOAD_PRESENT' END,
   CASE WHEN NOT security_definer THEN 'SECURITY_DEFINER_CONTRACT_MISMATCH' END,
   CASE WHEN create_fn IS NOT NULL AND NOT has_function_privilege('authenticated',create_fn,'EXECUTE') THEN 'MISSING_GRANT=authenticated:gfleet_booking_create_staff' END,
   CASE WHEN approve_fn IS NOT NULL AND NOT has_function_privilege('authenticated',approve_fn,'EXECUTE') THEN 'MISSING_GRANT=authenticated:gfleet_booking_approve' END,
   CASE WHEN candidate_fn IS NOT NULL AND NOT has_function_privilege('service_role',candidate_fn,'EXECUTE') THEN 'MISSING_GRANT=service_role:gfleet_booking_boundary_candidate_register' END,
   CASE WHEN candidate_fn IS NOT NULL AND has_function_privilege('authenticated',candidate_fn,'EXECUTE') THEN 'UNEXPECTED_GRANT=authenticated:gfleet_booking_boundary_candidate_register' END,
   CASE WHEN candidate_fn IS NOT NULL AND has_function_privilege('anon',candidate_fn,'EXECUTE') THEN 'UNEXPECTED_GRANT=anon:gfleet_booking_boundary_candidate_register' END,
   CASE WHEN assign_fn IS NOT NULL AND NOT has_function_privilege('authenticated',assign_fn,'EXECUTE') THEN 'MISSING_GRANT=authenticated:gfleet_booking_geofence_assign' END,
   CASE WHEN pickup_fn IS NOT NULL AND NOT has_function_privilege('authenticated',pickup_fn,'EXECUTE') THEN 'MISSING_GRANT=authenticated:gfleet_booking_pickup' END,
   CASE WHEN return_fn IS NOT NULL AND NOT has_function_privilege('authenticated',return_fn,'EXECUTE') THEN 'MISSING_GRANT=authenticated:gfleet_booking_return' END,
    CASE WHEN cancel_fn IS NOT NULL AND NOT has_function_privilege('authenticated',cancel_fn,'EXECUTE') THEN 'MISSING_GRANT=authenticated:gfleet_booking_cancel' END) AS issues
 FROM secure)
 SELECT 'RPC_CONTRACTS|'||CASE WHEN issues='' THEN 'PASS' ELSE 'FAIL' END||'|'||CASE WHEN candidate_fn IS NOT NULL AND
  pg_get_functiondef(candidate_fn) ~* 'DELETE\s+FROM\s+private\.gfleet_booking_boundary_candidates' THEN 'PURGES_EXPIRED_CANDIDATES' ELSE 'NO_EXPIRED_PURGE_DETECTED' END||'|'||coalesce(nullif(issues,''),'NONE') FROM checks;
'@
    '10'=@'
-- GFLEET_DEBUG:STAGE_10
WITH a AS (SELECT attname,atttypid,attnotnull,attgenerated,attidentity,attnum,atttypmod FROM pg_catalog.pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attnum>0 AND NOT attisdropped),
valid AS (SELECT
 (SELECT atttypid='uuid'::regtype AND attgenerated='' AND attidentity='' FROM a WHERE attname='vehicle_id') AND
 (SELECT atttypid='public.status'::regtype FROM a WHERE attname='status') AND
 (SELECT atttypid='boolean'::regtype FROM a WHERE attname='is_active') AND
 (SELECT atttypid='integer'::regtype FROM a WHERE attname='rental_rate_per_day') AND
 (SELECT attnotnull AND atttypid IN ('text'::regtype,'character varying'::regtype,'character'::regtype) AND (atttypmod<=4 OR atttypmod-4>=45) FROM a WHERE attname='tracker_device_id') AND
 EXISTS(SELECT 1 FROM a JOIN pg_catalog.pg_constraint c ON c.conrelid='public."VEHICLE"'::regclass AND c.contype='u' AND c.conkey=ARRAY[a.attnum]::smallint[] WHERE a.attname='tracker_device_id') AS ok)
SELECT 'SCHEMA|'||CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END FROM valid;
'@
  }
  $stage09RelationsSql=@'
-- GFLEET_DEBUG:STAGE_09_RELATIONS
WITH expected(label,schema_name,relation_name) AS (VALUES
 ('public."USERS"','public','USERS'),
 ('public."VEHICLE"','public','VEHICLE'),
 ('public."BOOKINGS"','public','BOOKINGS'),
 ('public."BOOKING_GEOFENCE_ASSIGNMENTS"','public','BOOKING_GEOFENCE_ASSIGNMENTS'),
 ('private.gfleet_booking_boundary_candidates','private','gfleet_booking_boundary_candidates'),
 ('pg_catalog.pg_proc','pg_catalog','pg_proc'),
 ('pg_catalog.pg_class','pg_catalog','pg_class'),
 ('pg_catalog.pg_namespace','pg_catalog','pg_namespace'))
SELECT 'RELATION|'||e.label||'|'||CASE WHEN pg_catalog.to_regclass(e.label) IS NOT NULL THEN 'PRESENT' ELSE coalesce(
 (SELECT 'MISSING_CASE_VARIANT='||pg_catalog.quote_ident(n.nspname)||'.'||pg_catalog.quote_ident(c.relname)
    FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname=e.schema_name AND pg_catalog.lower(c.relname)=pg_catalog.lower(e.relation_name) AND c.relname<>e.relation_name
    ORDER BY c.oid LIMIT 1),
 (SELECT 'MISSING_SCHEMA_VARIANT='||pg_catalog.quote_ident(n.nspname)||'.'||pg_catalog.quote_ident(c.relname)
    FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
    WHERE pg_catalog.lower(n.nspname)=pg_catalog.lower(e.schema_name) AND n.nspname<>e.schema_name AND c.relname=e.relation_name
    ORDER BY c.oid LIMIT 1),'MISSING') END
FROM expected e ORDER BY e.label;
'@
  foreach($id in @('04','05','06','07','08','09','10')){
    $activeStage=$id
    if($id -eq '09'){
      $relationCheck=Invoke-ReadOnlyCheck 'stage-09-relations' $stage09RelationsSql
      if(-not $relationCheck.Ok){$f=$relationCheck.Failure;$detail='relation inventory statement: '+$f.Category;if($f.SqlState){$detail+=" (SQLSTATE $($f.SqlState))"};$detail+="; $($f.Detail)";throw $detail}
      $relationLines=@($relationCheck.Output -split "`r?`n" | Where-Object { $_ })
      $missingRelation=$relationLines | Where-Object { $_ -notmatch '\|PRESENT$' } | Select-Object -First 1
      if($missingRelation){$parts=$missingRelation.Split('|');if($parts.Count -ge 3 -and $parts[2] -match '^MISSING_CASE_VARIANT=(.+)$'){throw "Expected relation $($parts[1]) is absent; case variant exists as $($Matches[1])."};if($parts.Count -ge 3 -and $parts[2] -match '^MISSING_SCHEMA_VARIANT=(.+)$'){throw "Expected relation $($parts[1]) is absent; schema variant exists as $($Matches[1])."};throw "Expected relation $($parts[1]) is missing from its schema."}
      if($relationLines.Count -ne 8){throw 'Stage 09 relation inventory did not return the complete expected relation set.'}
    }
    $check=Invoke-ReadOnlyCheck ("stage-"+$id) $stageSql[$id]
    if(-not $check.Ok){$f=$check.Failure;$detail=$f.Category;if($f.SqlState){$detail+=" (SQLSTATE $($f.SqlState))"};$detail+="; $($f.Detail)";if($id -eq '09'){$detail='RPC signature/grant/cleanup statement: '+$detail};throw $detail}
    switch($id){
      '04' {if($check.Output -cne 'IDENTITIES|PASS'){throw 'Configured active synthetic profile/Auth pairs and role checks did not match.'};Set-Stage $id 'PASS' 'exactly three configured active admin, staff, and customer profile/Auth pairs match; identifiers suppressed'}
      '05' {if($check.Output -cne 'SETTINGS|PASS'){throw 'Booking engine or safe disabled geofence/GPS settings do not match.'};Set-Stage $id 'PASS' 'booking engine enabled; geofencing disabled; GPS readiness false'}
      '06' {if($check.Output -cne 'VEHICLES|PASS'){throw 'Vehicle count, Available status, active flag, tracker values, or clean-fixture prefix check failed.'};Set-Stage $id 'PASS' 'exactly three Available active GFTEST vehicles have nonblank tracker IDs; existing IDs were not printed'}
      '07' {if($check.Output -cne 'BOOKINGS_ASSIGNMENTS|PASS'){throw 'Active/future Approved bookings or ready/active assignments prevent clean fixture preparation.'};Set-Stage $id 'PASS' 'no Active or current/future Approved booking and no ready/active geofence assignment'}
      '08' {if($check.Output -notmatch '^EXPIRED_CANDIDATES\|[0-9]+$'){throw 'Expired-candidate diagnostic returned an unexpected result.'};$expiredCandidateCount=[int]($check.Output.Split('|')[1]);Set-Stage $id 'PASS' "expired_candidates=$expiredCandidateCount; inspection only, rows preserved"}
      '09' {$fields=$check.Output.Split('|');if($fields.Count -lt 4 -or $fields[0] -cne 'RPC_CONTRACTS'){throw 'Stage 09 RPC diagnostic returned an unexpected result.'};if($fields[1] -cne 'PASS'){throw ('RPC contract failure: '+$fields[3])};$candidateRegisterPurgesExpired=($fields[2] -ceq 'PURGES_EXPIRED_CANDIDATES');Set-Stage $id 'PASS' ("required relations, booking/candidate RPC signatures, security-definer flags, and EXECUTE grants verified; expired-row purge on registration="+$candidateRegisterPurgesExpired)}
      '10' {if($check.Output -cne 'SCHEMA|PASS'){throw 'VEHICLE column types or tracker NOT NULL/UNIQUE constraint do not match.'};Set-Stage $id 'PASS' 'required VEHICLE types, non-generated UUID identity, and single-column tracker NOT NULL/UNIQUE constraint verified'}
    }
  }

  $activeStage='11'
  $guardMatch=[regex]::Match($runnerText,'(?ms)^\s*\$guardSql\s*=\s*@''\r?\n(.*?)\r?\n''@')
  if(-not $guardMatch.Success){throw 'Could not extract the fixture runner preflight DO block.'}
  $guardSql=$guardMatch.Groups[1].Value
  $guardSql=$guardSql.Replace('__PROJECT_REF__',$DisposableProjectRef)
  $guardSql=$guardSql.Replace('__STAFF_PROFILE__',$env:GFLEET_TEST_STAFF_PROFILE_ID).Replace('__STAFF_AUTH__',$env:GFLEET_TEST_STAFF_AUTH_UID)
  $guardSql=$guardSql.Replace('__ADMIN_PROFILE__',$env:GFLEET_TEST_ADMIN_PROFILE_ID).Replace('__ADMIN_AUTH__',$env:GFLEET_TEST_ADMIN_AUTH_UID)
  $guardSql=$guardSql.Replace('__CUSTOMER_PROFILE__',$env:GFLEET_TEST_CUSTOMER_PROFILE_ID).Replace('__CUSTOMER_AUTH__',$env:GFLEET_TEST_CUSTOMER_AUTH_UID)
  if($guardSql -match '__[A-Z0-9_]+__'){throw 'Preflight SQL still contains unresolved placeholder tokens.'}
  if($guardSql -match '(?im)\b(INSERT|UPDATE|DELETE|MERGE|CREATE|ALTER|DROP|TRUNCATE|CALL)\b'){throw 'Extracted SQL preflight is not read-only and will not be executed.'}
  $preflightSql="-- GFLEET_DEBUG:PREFLIGHT`r`n$guardSql`r`nSELECT 'GFLEET_FIXTURE_PREFLIGHT_PASS';"
  $preflight=Invoke-ReadOnlyCheck 'actual-fixture-preflight' $preflightSql
  if(-not $preflight.Ok){$f=$preflight.Failure;$detail=$f.Category;if($f.SqlState){$detail+=" (SQLSTATE $($f.SqlState))"};$detail+="; $($f.Detail)";throw $detail}
  if($preflight.Output -notmatch 'GFLEET_FIXTURE_PREFLIGHT_PASS'){throw 'Read-only fixture preflight did not return its completion marker.'}
  $preflightLine=Get-SourceLine $runnerText '$guardSql = @'''
  Set-Stage '11' 'PASS' "fixture runner's actual guard DO block passed via psql -f in BEGIN READ ONLY/ROLLBACK; source line $preflightLine; no fixture SQL executed"

  $activeStage='12'
  $creationMatch=[regex]::Match($runnerText,'(?ms)^\s*\$sql\s*=\s*@''\r?\n(.*?)\r?\n''@')
  if(-not $creationMatch.Success){throw 'Could not extract the fixture creation SQL template for a local-only substitution check.'}
  $creationSql=$creationMatch.Groups[1].Value
  $runToken=[Guid]::NewGuid().ToString('N')
  $candidateA='{"diagnostic_placeholder":true}'
  $candidateB='{"diagnostic_placeholder":true}'
  $creationSql=$creationSql.Replace('__RUN_TOKEN__',$runToken).Replace('__STAFF_AUTH__',$env:GFLEET_TEST_STAFF_AUTH_UID)
  $creationSql=$creationSql.Replace('__STAFF_PROFILE__',$env:GFLEET_TEST_STAFF_PROFILE_ID).Replace('__CUSTOMER_PROFILE__',$env:GFLEET_TEST_CUSTOMER_PROFILE_ID)
  $creationSql=$creationSql.Replace('__PROJECT_REF__',$DisposableProjectRef).Replace('__ADMIN_PROFILE__',$env:GFLEET_TEST_ADMIN_PROFILE_ID)
  $creationSql=$creationSql.Replace('__ADMIN_AUTH__',$env:GFLEET_TEST_ADMIN_AUTH_UID).Replace('__CUSTOMER_AUTH__',$env:GFLEET_TEST_CUSTOMER_AUTH_UID)
  $creationSql=$creationSql.Replace('__GUARD_SQL__',$guardSql).Replace('__CANDIDATE_A_JSON__',$candidateA.Replace("'","''")).Replace('__CANDIDATE_B_JSON__',$candidateB.Replace("'","''"))
  $creationSql=$creationSql.Replace('__TRACKER_ID_4__',"GFTEST-TRK-$runToken-4").Replace('__TRACKER_ID_5__',"GFTEST-TRK-$runToken-5")
  if($creationSql -match '__[A-Z0-9_]+__'){throw 'Creation SQL template contains unresolved placeholder tokens after local substitution.'}
  if($creationSql -notmatch 'public\."VEHICLE"' -or $creationSql -notmatch 'BEGIN;' -or $creationSql -notmatch 'COMMIT;'){throw 'Creation SQL template lost required quoted identifiers or transaction delimiters.'}
  $integrationRunnerText=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'run-gfleet-booking-geofence-integration.ps1'))
  $concurrencyRunnerText=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'run-gfleet-booking-geofence-concurrency.ps1'))
  $integrationSqlText=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\supabase\tests\gfleet_booking_geofence_integration.sql'))
  $boundaryHelperText=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'get-gfleet-booking-geofence-fixture-boundaries.cjs'))
  $geofenceSourcePath=Join-Path $PSScriptRoot '..\docs\GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql'
  $staffRpcSourcePath=Join-Path $PSScriptRoot '..\docs\migration-preparation\20261206000100_staff_booking_management_REVIEW_ONLY.sql'
  if(-not(Test-Path $geofenceSourcePath -PathType Leaf) -or -not(Test-Path $staffRpcSourcePath -PathType Leaf)){throw 'Reviewed booking/geofence RPC source files are missing.'}
  $geofenceSourceText=[IO.File]::ReadAllText($geofenceSourcePath)
  $staffRpcSourceText=[IO.File]::ReadAllText($staffRpcSourcePath)
  if($runnerText -notmatch 'gfleet_fixture_candidate_history_snapshot' -or $runnerText -notmatch 'GFLEET_FIXTURE_HISTORICAL_CANDIDATE_CHANGED' -or $integrationRunnerText -notmatch 'GFLEET_TEST_VERIFIED_CANDIDATE_ID' -or $integrationSqlText -notmatch 'gfleet_booking_pickup' -or $integrationSqlText -notmatch 'gfleet_booking_return' -or $integrationSqlText -notmatch 'gfleet_booking_cancel' -or ([regex]::Matches($integrationSqlText,'verified_candidate_id')).Count -lt 3 -or $concurrencyRunnerText -notmatch 'CandidateAId' -or $concurrencyRunnerText -notmatch 'CandidateBId' -or $concurrencyRunnerText -notmatch 'gfleet_booking_geofence_assign' -or $boundaryHelperText -notmatch 'createAdministrativeBoundaryAdapter' -or $geofenceSourceText -notmatch 'gfleet_booking_boundary_candidate_register' -or $geofenceSourceText -notmatch 'gfleet_booking_geofence_assign\(p_booking_id uuid,p_candidate_id uuid\)' -or $staffRpcSourceText -notmatch 'gfleet_booking_create_staff'){
    throw 'Disposable runners, SQL suites, boundary helper, and reviewed RPC source do not satisfy the inspected fixture contract.'
  }
  Set-Stage '12' 'PASS' 'creation template substituted locally without execution; SQL suites, trusted boundary helper, booking RPC source, and transactional pre/post fixture snapshot of existing candidate rows matched'

  $activeStage='13'
  if($SkipBoundaryProvider){Set-Stage '13' 'NOT RUN' 'explicitly skipped by operator; provider GET was not attempted'}
  else {
    $boundaryHelper=Join-Path $PSScriptRoot 'get-gfleet-booking-geofence-fixture-boundaries.cjs'
    if(-not(Test-Path -LiteralPath $boundaryHelper -PathType Leaf)){throw 'Trusted boundary helper file is missing.'}
    $nodePath=$node.Source;if(-not $nodePath){$nodePath=$node.Path}
    $captured=@(& $nodePath $boundaryHelper 'Malaybalay City, Bukidnon, Philippines' 'Bukidnon, Philippines' 2>&1);$nodeExit=$LASTEXITCODE
    if($nodeExit -ne 0){throw 'Nominatim boundary search or server-side geometry validation failed; provider output was suppressed.'}
    try{$candidates=($captured -join "`n")|ConvertFrom-Json -ErrorAction Stop}catch{throw 'Boundary helper returned invalid JSON; payload was suppressed.'}
    if(@($candidates).Count -ne 2 -or $candidates[0].source_id -ceq $candidates[1].source_id -or @($candidates|Where-Object{$_.source_provider -cne 'nominatim' -or $_.boundary_snapshot.type -notin @('Polygon','MultiPolygon')}).Count -gt 0){throw 'Boundary helper did not return two distinct validated administrative Polygon/MultiPolygon candidates.'}
    Set-Stage '13' 'PASS' 'two distinct Nominatim administrative boundary candidates passed the existing server-side geometry validator; payload suppressed'
  }

  $activeStage='14'
  if($expiredCandidateCount -gt 0 -and $candidateRegisterPurgesExpired){
    Set-Stage '14' 'BLOCKED' 'fixture candidate registration would delete historical expired candidate rows; no registration was called and no rows were modified'
  } else {
    Set-Stage '14' 'PASS' 'no detected expired-candidate cleanup conflict; fixture creation remains unrun and requires separate owner action'
  }
  $exitCode=if(@($script:stageResults.Values|Where-Object{$_.Status -in @('FAIL','BLOCKED')}).Count -gt 0){1}else{0}
}
catch {
  $safeMessage=[string]$_.Exception.Message
  if($safeMessage -match '(?i)postgresql (authentication|connection|sql syntax|permission|schema)|SQLSTATE|Fixture precondition rejected|unclassified PostgreSQL failure'){
    Set-Stage $activeStage 'FAIL' $safeMessage
  } else {
    $safe=$safeMessage -replace '(?i)(postgres(?:ql)?://\S+|password\s*[=:]\s*\S+|token\s*[=:]\s*\S+)','[REDACTED]'
    Set-Stage $activeStage 'FAIL' $safe
  }
}
finally {
  foreach($name in $pgEnvNames){[Environment]::SetEnvironmentVariable($name,$savedPgEnv[$name])}
  if($tempDir -and (Test-Path -LiteralPath $tempDir)){Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue}
  foreach($id in $script:stageNames.Keys){$entry=$script:stageResults[$id];if($entry.Detail){$detail=' - '+$entry.Detail}else{$detail=''};Write-Output ("{0} [{1}] {2}{3}" -f $entry.Status,$id,$script:stageNames[$id],$detail)}
  if($exitCode -ne 0){Write-Output 'OVERALL: BLOCKED; inspect the failed stage before any fixture creation.'}else{Write-Output 'OVERALL: DIAGNOSTICS PASSED; this read-only debugger did not create fixtures or establish fixture-run readiness.'}
}
exit $exitCode
