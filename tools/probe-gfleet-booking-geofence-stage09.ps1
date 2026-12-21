[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][ValidatePattern('^[a-z0-9]{20}$')][string] $DisposableProjectRef,
  [Parameter(Mandatory=$true)][ValidatePattern('^[a-z0-9]{20}$')][string] $ConfirmDisposableProjectRef,
  [Parameter(Mandatory=$true)][ValidateSet('direct','session-pooler')][string] $ConnectionMethod,
  [Parameter(Mandatory=$true)][string] $ApprovedHost,
  [Parameter(Mandatory=$true)][ValidateRange(1,65535)][int] $ApprovedPort,
  [Parameter(Mandatory=$true)][string] $ApprovedUsername,
  [Parameter(Mandatory=$true)][string] $ApprovedDatabase
)

$ErrorActionPreference='Stop'
$savedPgEnv=@{}
$pgEnvNames=@('PGHOST','PGPORT','PGDATABASE','PGUSER','PGPASSWORD','PGSSLMODE','PGOPTIONS','PGCONNECT_TIMEOUT')
$tempDir=$null
$exitCode=1
$psqlPath=$null
foreach($name in $pgEnvNames){$savedPgEnv[$name]=[Environment]::GetEnvironmentVariable($name)}

function Get-SafeSqlFailure([string]$RawOutput){
  $state=$null
  if($RawOutput -match '(?im)(?:SQLSTATE\s*[:= ]\s*|(?:ERROR|FATAL):\s+)([0-9A-Z]{5})(?=[:\s])'){$state=$Matches[1]}
  if($state -eq '42P01'){
    if($RawOutput -match '(?i)missing\s+FROM-clause\s+entry\s+for\s+table\s+"([A-Za-z_][A-Za-z0-9_$]{0,62})"'){return "SQLSTATE 42P01; unresolved FROM-clause reference `"$($Matches[1])`""}
    if($RawOutput -match '(?i)\brelation\s+"([A-Za-z_][A-Za-z0-9_.$-]{0,159})"\s+does not exist'){return "SQLSTATE 42P01; missing relation `"$($Matches[1])`""}
    if($RawOutput -match '(?i)\brelation\s+([A-Za-z_][A-Za-z0-9_.$-]{0,159})\s+does not exist'){return "SQLSTATE 42P01; missing relation $($Matches[1])"}
    return 'SQLSTATE 42P01; missing FROM-clause reference or relation could not be safely identified; server output suppressed'
  }
  if($state){return "SQLSTATE $state; server detail suppressed"}
  if($RawOutput -match '(?i)could not connect|connection timed out|connection refused|no route to host|could not translate host name'){return 'connection failure; endpoint details suppressed'}
  return 'PostgreSQL failure; SQL text, parameters, and server output suppressed'
}

function Invoke-ProbeSql([string]$Label,[string]$Sql){
  $path=Join-Path $tempDir ($Label+'.sql')
  $wrapped="BEGIN TRANSACTION READ ONLY;`r`n$Sql`r`nROLLBACK;`r`n"
  [IO.File]::WriteAllText($path,$wrapped,[Text.UTF8Encoding]::new($false))
  $oldPreference=$ErrorActionPreference
  $ErrorActionPreference='Continue'
  try{$output=@(& $script:psqlPath '-X' '-w' '-A' '-t' '-q' '-v' 'ON_ERROR_STOP=1' '-v' 'VERBOSITY=verbose' '-f' $path 2>&1);$code=$LASTEXITCODE}
  catch{$ErrorActionPreference=$oldPreference;Write-Host "FAIL [$Label]: psql process start failed ($($_.Exception.GetType().Name)); details suppressed";return [pscustomobject]@{Ok=$false;Output=''}}
  finally{$ErrorActionPreference=$oldPreference}
  $text=($output|ForEach-Object{[string]$_}) -join "`n"
  if($code -ne 0){$safe=Get-SafeSqlFailure $text;Write-Host "FAIL [$Label]: $safe";return [pscustomobject]@{Ok=$false;Output=''}}
  $safeOutput=$text.Trim()
  if($safeOutput){Write-Host "EXECUTED [$Label]: $safeOutput"}else{Write-Host "EXECUTED [$Label]"}
  return [pscustomobject]@{Ok=$true;Output=$safeOutput}
}

try{
  $required=@('GFLEET_ENV','GFLEET_DISPOSABLE_PROJECT_REF','GFLEET_DISPOSABLE_CONNECTION_METHOD','GFLEET_DISPOSABLE_APPROVED_HOST','GFLEET_DISPOSABLE_APPROVED_PORT','GFLEET_DISPOSABLE_APPROVED_USERNAME','GFLEET_DISPOSABLE_APPROVED_DATABASE','GFLEET_DISPOSABLE_DATABASE_URL','PGPASSFILE')
  $missing=@($required|Where-Object{-not [Environment]::GetEnvironmentVariable($_)})
  if($missing.Count){throw ('Missing required disposable probe environment variables: '+($missing -join ', '))}
  if($DisposableProjectRef -cne $ConfirmDisposableProjectRef -or $env:GFLEET_ENV -cne 'disposable-test' -or $env:GFLEET_DISPOSABLE_PROJECT_REF -cne $DisposableProjectRef){throw 'Disposable project confirmation and environment markers must match.'}
  $protectedRefs=@('aoeyobbowvqcqaspeskj','jvpqereqibagkqpcjnav',$env:GFLEET_STAGING_PROJECT_REF,$env:GFLEET_PRODUCTION_PROJECT_REF)|Where-Object{$_}
  if($DisposableProjectRef -in $protectedRefs){throw 'Operational staging and production references are forbidden.'}
  if($env:GFLEET_DISPOSABLE_CONNECTION_METHOD -cne $ConnectionMethod -or $env:GFLEET_DISPOSABLE_APPROVED_HOST -cne $ApprovedHost -or $env:GFLEET_DISPOSABLE_APPROVED_PORT -cne [string]$ApprovedPort -or $env:GFLEET_DISPOSABLE_APPROVED_USERNAME -cne $ApprovedUsername -or $env:GFLEET_DISPOSABLE_APPROVED_DATABASE -cne $ApprovedDatabase){throw 'Explicit endpoint parameters do not match the approved disposable endpoint environment.'}
  $expectedHost=if($ConnectionMethod -ceq 'direct'){"db.$DisposableProjectRef.supabase.co"}else{'aws-0-ap-northeast-1.pooler.supabase.com'}
  $expectedUser=if($ConnectionMethod -ceq 'direct'){'postgres'}else{"postgres.$DisposableProjectRef"}
  if($ApprovedHost -cne $expectedHost -or $ApprovedPort -ne 5432 -or $ApprovedUsername -cne $expectedUser -or $ApprovedDatabase -cne 'postgres'){throw 'Endpoint tuple is not the exact approved disposable endpoint.'}
  try{$uri=[Uri]$env:GFLEET_DISPOSABLE_DATABASE_URL}catch{throw 'Disposable database URL is malformed; URL value suppressed.'}
  $userInfo=@($uri.UserInfo -split ':',2)
  $urlUser=if($userInfo.Count){[Uri]::UnescapeDataString($userInfo[0])}else{''}
  $urlDb=[Uri]::UnescapeDataString($uri.AbsolutePath.TrimStart('/'))
  if(($userInfo.Count -gt 1 -and $userInfo[1]) -or $uri.Scheme -notin @('postgres','postgresql') -or $uri.Host -cne $ApprovedHost -or $uri.Port -ne $ApprovedPort -or $urlUser -cne $ApprovedUsername -or $urlDb -cne $ApprovedDatabase -or $uri.Query -or $uri.Fragment){throw 'Database URL must match the approved endpoint and contain no credentials or extra parameters.'}
  if(-not(Test-Path -LiteralPath $env:PGPASSFILE -PathType Leaf)){throw 'PGPASSFILE must identify an existing local PostgreSQL passfile.'}
  $psql=Get-Command psql -ErrorAction SilentlyContinue
  if(-not $psql){throw 'psql is required to run the read-only catalog probe.'}
  $script:psqlPath=$psql.Source;if(-not $script:psqlPath){$script:psqlPath=$psql.Path}
  $env:PGHOST=$ApprovedHost;$env:PGPORT=[string]$ApprovedPort;$env:PGDATABASE=$ApprovedDatabase;$env:PGUSER=$ApprovedUsername
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  $env:PGSSLMODE='require';$env:PGOPTIONS='-c default_transaction_read_only=on -c lock_timeout=5s -c statement_timeout=30s';$env:PGCONNECT_TIMEOUT='10'
  $tempDir=Join-Path ([IO.Path]::GetTempPath()) ('gfleet-stage09-probe-'+[Guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $tempDir|Out-Null

  $identitySql="SELECT current_database()||'|'||project_ref||'|'||environment||'|'||purpose||'|'||is_disposable::text FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='$DisposableProjectRef' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE;"
  $identityPath=Join-Path $tempDir 'identity.sql'
  [IO.File]::WriteAllText($identityPath,"BEGIN TRANSACTION READ ONLY;`r`n$identitySql`r`nROLLBACK;`r`n",[Text.UTF8Encoding]::new($false))
  $preference=$ErrorActionPreference;$ErrorActionPreference='Continue'
  try{$identityOutput=@(& $script:psqlPath '-X' '-w' '-A' '-t' '-q' '-v' 'ON_ERROR_STOP=1' '-v' 'VERBOSITY=verbose' '-f' $identityPath 2>&1);$identityExit=$LASTEXITCODE}finally{$ErrorActionPreference=$preference}
  if($identityExit -ne 0){throw ('Disposable identity query failed: '+(Get-SafeSqlFailure (($identityOutput|ForEach-Object{[string]$_}) -join "`n")))}
  $identityValue=($identityOutput|ForEach-Object{[string]$_}) -join ''
  if($identityValue.Trim() -cne "postgres|$DisposableProjectRef|disposable-test|gfleet-booking-geofence-dry-run|true"){throw 'Database identity row did not exactly match the confirmed disposable project.'}
  Write-Output 'PASS [identity]: confirmed disposable database marker matches.'

  $debuggerPath=Join-Path $PSScriptRoot 'debug-gfleet-booking-geofence-fixtures.ps1'
  $source=[IO.File]::ReadAllText($debuggerPath)
  $stageMatch=[regex]::Match($source,"(?is)'09'\s*=\s*@'\s*(.*?)\r?\n'@")
  if(-not $stageMatch.Success){throw 'Could not extract generated Stage 09 SQL from the current debugger source.'}
  $stage09=$stageMatch.Groups[1].Value
  if($stage09 -match '(?im)^\s*(INSERT|UPDATE|DELETE|MERGE|CREATE|ALTER|DROP|TRUNCATE|CALL)\b'){throw 'Stage 09 source is not a read-only SELECT and was rejected.'}
  $allPassed=$true
  $stage09Result=Invoke-ProbeSql 'generated-stage-09' $stage09
  $allPassed=$stage09Result.Ok -and $stage09Result.Output -match '^RPC_CONTRACTS\|PASS\|'
  if($stage09Result.Ok -and -not $allPassed){Write-Host 'FAIL [generated-stage-09]: RPC security/grant contract reported a mismatch.'}

  $signatures=@"
SELECT 'RPC_SIGNATURES|'||count(*)::text FROM (VALUES
 ('public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text)'),
 ('public.gfleet_booking_approve(uuid)'),
 ('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)'),
 ('public.gfleet_booking_geofence_assign(uuid,uuid)'),
 ('public.gfleet_booking_pickup(uuid)'),
 ('public.gfleet_booking_return(uuid)'),
 ('public.gfleet_booking_cancel(uuid,text)')) AS expected(signature)
WHERE pg_catalog.to_regprocedure(signature) IS NOT NULL;
"@
  $security=@"
SELECT 'SECURITY_DEFINER|'||count(*)::text FROM pg_catalog.pg_proc p
WHERE p.oid IN (
 pg_catalog.to_regprocedure('public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text)'),
 pg_catalog.to_regprocedure('public.gfleet_booking_approve(uuid)'),
 pg_catalog.to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)'),
 pg_catalog.to_regprocedure('public.gfleet_booking_geofence_assign(uuid,uuid)'),
 pg_catalog.to_regprocedure('public.gfleet_booking_pickup(uuid)'),
 pg_catalog.to_regprocedure('public.gfleet_booking_return(uuid)'),
 pg_catalog.to_regprocedure('public.gfleet_booking_cancel(uuid,text)')) AND p.prosecdef;
"@
  $grants=@"
SELECT 'GRANTS|'||count(*)::text FROM (VALUES
 ('authenticated','public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text)',true),
 ('authenticated','public.gfleet_booking_approve(uuid)',true),
 ('service_role','public.gfleet_booking_boundary_candidate_register(jsonb,uuid)',true),
 ('authenticated','public.gfleet_booking_boundary_candidate_register(jsonb,uuid)',false),
 ('anon','public.gfleet_booking_boundary_candidate_register(jsonb,uuid)',false),
 ('authenticated','public.gfleet_booking_geofence_assign(uuid,uuid)',true),
 ('authenticated','public.gfleet_booking_pickup(uuid)',true),
 ('authenticated','public.gfleet_booking_return(uuid)',true),
 ('authenticated','public.gfleet_booking_cancel(uuid,text)',true)) AS expected(role_name,signature,should_execute)
WHERE has_function_privilege(role_name,pg_catalog.to_regprocedure(signature),'EXECUTE')=should_execute;
"@
  $overload="SELECT 'CLIENT_GEOMETRY_OVERLOAD_ABSENT|'||(pg_catalog.to_regprocedure('public.gfleet_booking_geofence_assign(uuid,jsonb)') IS NULL)::text;"
  $candidateCleanup="SELECT 'CANDIDATE_CLEANUP|'||CASE WHEN pg_catalog.to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)') IS NULL THEN 'MISSING_RPC' WHEN pg_get_functiondef(pg_catalog.to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)')) ~* 'DELETE\s+FROM\s+private\.gfleet_booking_boundary_candidates' THEN 'PURGES_EXPIRED_CANDIDATES' ELSE 'NO_MATCHING_PURGE_PATTERN' END;"
  $signatureResult=Invoke-ProbeSql 'rpc-signatures' $signatures
  $signatureMatch=$signatureResult.Ok -and $signatureResult.Output -ceq 'RPC_SIGNATURES|7'
  if(-not $signatureMatch){Write-Host 'FAIL [rpc-signatures]: expected seven required booking/geofence RPC definitions.'};$allPassed=$signatureMatch -and $allPassed
  $securityResult=Invoke-ProbeSql 'security-definer' $security
  $securityMatch=$securityResult.Ok -and $securityResult.Output -ceq 'SECURITY_DEFINER|7'
  if(-not $securityMatch){Write-Host 'FAIL [security-definer]: expected seven SECURITY DEFINER RPCs.'};$allPassed=$securityMatch -and $allPassed
  $grantResult=Invoke-ProbeSql 'execute-grants' $grants
  $grantMatch=$grantResult.Ok -and $grantResult.Output -ceq 'GRANTS|9'
  if(-not $grantMatch){Write-Host 'FAIL [execute-grants]: expected service/authenticated grants and candidate RPC denials differ.'};$allPassed=$grantMatch -and $allPassed
  $overloadResult=Invoke-ProbeSql 'untrusted-geometry-overload' $overload
  $overloadMatch=$overloadResult.Ok -and $overloadResult.Output -ceq 'CLIENT_GEOMETRY_OVERLOAD_ABSENT|true'
  if(-not $overloadMatch){Write-Host 'FAIL [untrusted-geometry-overload]: client-supplied geometry overload exists.'};$allPassed=$overloadMatch -and $allPassed
  $cleanupResult=Invoke-ProbeSql 'candidate-cleanup-source' $candidateCleanup
  $cleanupMatch=$cleanupResult.Ok -and $cleanupResult.Output -match '^CANDIDATE_CLEANUP\|(PURGES_EXPIRED_CANDIDATES|NO_MATCHING_PURGE_PATTERN)$'
  if(-not $cleanupMatch){Write-Host 'FAIL [candidate-cleanup-source]: cleanup contract could not be classified.'};$allPassed=$cleanupMatch -and $allPassed
  if(-not $allPassed){Write-Output 'OVERALL: BLOCKED; inspect the named statement result. No writes were issued.';$exitCode=1}
  else{Write-Output 'OVERALL: all Stage 09 catalog statements executed in read-only transactions. No writes were issued.';$exitCode=0}
}catch{
  $safe=[string]$_.Exception.Message -replace '(?i)(postgres(?:ql)?://\S+|password\s*[=:]\s*\S+|token\s*[=:]\s*\S+)','[REDACTED]'
  Write-Output ('BLOCKED: '+$safe)
  $exitCode=1
}finally{
  foreach($name in $pgEnvNames){[Environment]::SetEnvironmentVariable($name,$savedPgEnv[$name])}
  if($tempDir -and (Test-Path -LiteralPath $tempDir)){Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue}
}
exit $exitCode
