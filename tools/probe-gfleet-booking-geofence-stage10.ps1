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
  if($state -eq '42703'){
    if($RawOutput -match '(?i)column\s+"?((?:[A-Za-z_][A-Za-z0-9_$]*\.)?[A-Za-z_][A-Za-z0-9_$]{0,62})"?\s+does not exist'){
      $column=$Matches[1]
      if($column -match '^[A-Za-z_][A-Za-z0-9_$]*(?:\.[A-Za-z_][A-Za-z0-9_$]*)?$'){return "SQLSTATE 42703; undefined column `"$column`""}
    }
    return 'SQLSTATE 42703; column name could not be safely parsed; server output suppressed'
  }
  if($state){return "SQLSTATE $state; server detail suppressed"}
  if($RawOutput -match '(?i)could not connect|connection timed out|connection refused|no route to host|could not translate host name'){return 'connection failure; endpoint details suppressed'}
  return 'PostgreSQL failure; SQL text, parameters, and server output suppressed'
}

function Invoke-ProbeSql([string]$Label,[string]$Sql){
  $path=Join-Path $tempDir ($Label+'.sql')
  [IO.File]::WriteAllText($path,"BEGIN TRANSACTION READ ONLY;`r`n$Sql`r`nROLLBACK;`r`n",[Text.UTF8Encoding]::new($false))
  $oldPreference=$ErrorActionPreference;$ErrorActionPreference='Continue'
  try{$output=@(& $script:psqlPath '-X' '-w' '-A' '-t' '-q' '-v' 'ON_ERROR_STOP=1' '-v' 'VERBOSITY=verbose' '-f' $path 2>&1);$code=$LASTEXITCODE}
  catch{$ErrorActionPreference=$oldPreference;Write-Host "FAIL [$Label]: psql process start failed ($($_.Exception.GetType().Name)); details suppressed";return [pscustomobject]@{Ok=$false;Output=''}}
  finally{$ErrorActionPreference=$oldPreference}
  $text=($output|ForEach-Object{[string]$_}) -join "`n"
  if($code -ne 0){Write-Host "FAIL [$Label]: $(Get-SafeSqlFailure $text)";return [pscustomobject]@{Ok=$false;Output=''}}
  $safeOutput=$text.Trim();if($safeOutput){Write-Host "EXECUTED [$Label]: $safeOutput"}else{Write-Host "EXECUTED [$Label]"};return [pscustomobject]@{Ok=$true;Output=$safeOutput}
}

try{
  $required=@('GFLEET_ENV','GFLEET_DISPOSABLE_PROJECT_REF','GFLEET_DISPOSABLE_CONNECTION_METHOD','GFLEET_DISPOSABLE_APPROVED_HOST','GFLEET_DISPOSABLE_APPROVED_PORT','GFLEET_DISPOSABLE_APPROVED_USERNAME','GFLEET_DISPOSABLE_APPROVED_DATABASE','GFLEET_DISPOSABLE_DATABASE_URL','PGPASSFILE')
  $missing=@($required|Where-Object{-not [Environment]::GetEnvironmentVariable($_)})
  if($missing.Count){throw ('Missing required disposable probe environment variables: '+($missing -join ', '))}
  if($DisposableProjectRef -cne $ConfirmDisposableProjectRef -or $env:GFLEET_ENV -cne 'disposable-test' -or $env:GFLEET_DISPOSABLE_PROJECT_REF -cne $DisposableProjectRef){throw 'Disposable project confirmation and environment markers must match.'}
  if($DisposableProjectRef -in @('aoeyobbowvqcqaspeskj','jvpqereqibagkqpcjnav',$env:GFLEET_STAGING_PROJECT_REF,$env:GFLEET_PRODUCTION_PROJECT_REF)){throw 'Operational staging and production references are forbidden.'}
  if($env:GFLEET_DISPOSABLE_CONNECTION_METHOD -cne $ConnectionMethod -or $env:GFLEET_DISPOSABLE_APPROVED_HOST -cne $ApprovedHost -or $env:GFLEET_DISPOSABLE_APPROVED_PORT -cne [string]$ApprovedPort -or $env:GFLEET_DISPOSABLE_APPROVED_USERNAME -cne $ApprovedUsername -or $env:GFLEET_DISPOSABLE_APPROVED_DATABASE -cne $ApprovedDatabase){throw 'Explicit endpoint parameters do not match the approved disposable endpoint environment.'}
  $expectedHost=if($ConnectionMethod -ceq 'direct'){"db.$DisposableProjectRef.supabase.co"}else{'aws-0-ap-northeast-1.pooler.supabase.com'}
  $expectedUser=if($ConnectionMethod -ceq 'direct'){'postgres'}else{"postgres.$DisposableProjectRef"}
  if($ApprovedHost -cne $expectedHost -or $ApprovedPort -ne 5432 -or $ApprovedUsername -cne $expectedUser -or $ApprovedDatabase -cne 'postgres'){throw 'Endpoint tuple is not the exact approved disposable endpoint.'}
  try{$uri=[Uri]$env:GFLEET_DISPOSABLE_DATABASE_URL}catch{throw 'Disposable database URL is malformed; URL value suppressed.'}
  $userInfo=@($uri.UserInfo -split ':',2);$urlUser=if($userInfo.Count){[Uri]::UnescapeDataString($userInfo[0])}else{''};$urlDb=[Uri]::UnescapeDataString($uri.AbsolutePath.TrimStart('/'))
  if(($userInfo.Count -gt 1 -and $userInfo[1]) -or $uri.Scheme -notin @('postgres','postgresql') -or $uri.Host -cne $ApprovedHost -or $uri.Port -ne $ApprovedPort -or $urlUser -cne $ApprovedUsername -or $urlDb -cne $ApprovedDatabase -or $uri.Query -or $uri.Fragment){throw 'Database URL must match the approved endpoint and contain no credentials or extra parameters.'}
  if(-not(Test-Path -LiteralPath $env:PGPASSFILE -PathType Leaf)){throw 'PGPASSFILE must identify an existing local PostgreSQL passfile.'}
  $psql=Get-Command psql -ErrorAction SilentlyContinue;if(-not $psql){throw 'psql is required to run the read-only Stage 10 probe.'}
  $script:psqlPath=$psql.Source;if(-not $script:psqlPath){$script:psqlPath=$psql.Path}
  $env:PGHOST=$ApprovedHost;$env:PGPORT=[string]$ApprovedPort;$env:PGDATABASE=$ApprovedDatabase;$env:PGUSER=$ApprovedUsername
  Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
  $env:PGSSLMODE='require';$env:PGOPTIONS='-c default_transaction_read_only=on -c lock_timeout=5s -c statement_timeout=30s';$env:PGCONNECT_TIMEOUT='10'
  $tempDir=Join-Path ([IO.Path]::GetTempPath()) ('gfleet-stage10-probe-'+[Guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $tempDir|Out-Null

  $identitySql="SELECT current_database()||'|'||project_ref||'|'||environment||'|'||purpose||'|'||is_disposable::text FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='$DisposableProjectRef' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE;"
  $identityPath=Join-Path $tempDir 'identity.sql';[IO.File]::WriteAllText($identityPath,"BEGIN TRANSACTION READ ONLY;`r`n$identitySql`r`nROLLBACK;`r`n",[Text.UTF8Encoding]::new($false))
  $preference=$ErrorActionPreference;$ErrorActionPreference='Continue'
  try{$identityOutput=@(& $script:psqlPath '-X' '-w' '-A' '-t' '-q' '-v' 'ON_ERROR_STOP=1' '-v' 'VERBOSITY=verbose' '-f' $identityPath 2>&1);$identityExit=$LASTEXITCODE}finally{$ErrorActionPreference=$preference}
  if($identityExit -ne 0){throw ('Disposable identity query failed: '+(Get-SafeSqlFailure (($identityOutput|ForEach-Object{[string]$_}) -join "`n")))}
  if((($identityOutput|ForEach-Object{[string]$_}) -join '').Trim() -cne "postgres|$DisposableProjectRef|disposable-test|gfleet-booking-geofence-dry-run|true"){throw 'Database identity row did not exactly match the confirmed disposable project.'}
  Write-Output 'PASS [identity]: confirmed disposable database marker matches.'

  $debuggerPath=Join-Path $PSScriptRoot 'debug-gfleet-booking-geofence-fixtures.ps1';$source=[IO.File]::ReadAllText($debuggerPath)
  $match=[regex]::Match($source,"(?is)'10'\s*=\s*@'\s*(.*?)\r?\n'@")
  if(-not $match.Success){throw 'Could not extract the current generated Stage 10 SQL.'}
  $stage10=$match.Groups[1].Value
  if($stage10 -match '(?im)^\s*(INSERT|UPDATE|DELETE|MERGE|CREATE|ALTER|DROP|TRUNCATE|CALL)\b'){throw 'Stage 10 source is not a read-only SELECT and was rejected.'}
  $stageResult=Invoke-ProbeSql 'generated-stage-10' $stage10
  $allPassed=$stageResult.Ok -and $stageResult.Output -ceq 'SCHEMA|PASS'
  if($stageResult.Ok -and -not $allPassed){Write-Host 'FAIL [generated-stage-10]: vehicle schema contract evaluated to FAIL; no schema changes were attempted.'}

  $columns=@'
WITH expected(attname) AS (VALUES ('vehicle_id'),('status'),('is_active'),('rental_rate_per_day'),('tracker_device_id'),('plate_number'),('brand'),('model_name'),('vehicle_type'))
SELECT 'VEHICLE_COLUMN|'||e.attname::text||'|'||
 CASE WHEN a.attname IS NULL THEN 'MISSING' ELSE
  a.atttypid::pg_catalog.regtype::text||'|typmod='||a.atttypmod::text||
  '|not_null='||a.attnotnull::text||
  '|generated='||(CASE WHEN a.attgenerated::text='' THEN 'no' ELSE a.attgenerated::text END)||
  '|identity='||(CASE WHEN a.attidentity::text='' THEN 'no' ELSE a.attidentity::text END)
 END
FROM expected e LEFT JOIN pg_catalog.pg_attribute a ON a.attrelid='public."VEHICLE"'::regclass AND a.attname=e.attname AND a.attnum>0 AND NOT a.attisdropped ORDER BY e.attname;
'@
  $constraints=@'
SELECT 'VEHICLE_CONSTRAINT|tracker_device_id_not_null|'||coalesce(a.attnotnull::text,'MISSING') FROM (SELECT attnotnull FROM pg_catalog.pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attname='tracker_device_id' AND attnum>0 AND NOT attisdropped) a
UNION ALL
SELECT 'VEHICLE_CONSTRAINT|tracker_device_id_single_column_unique|'||EXISTS(SELECT 1 FROM pg_catalog.pg_attribute a JOIN pg_catalog.pg_constraint c ON c.conrelid=a.attrelid AND c.contype='u' AND c.conkey=ARRAY[a.attnum]::smallint[] WHERE a.attrelid='public."VEHICLE"'::regclass AND a.attname='tracker_device_id' AND a.attnum>0 AND NOT a.attisdropped)::text;
'@
  $columnResult=Invoke-ProbeSql 'vehicle-columns' $columns
  $expectedColumns=@('vehicle_id','status','is_active','rental_rate_per_day','tracker_device_id','plate_number','brand','model_name','vehicle_type')
  $columnLines=@($columnResult.Output -split "`r?`n"|Where-Object{$_})
  $columnsMatch=$columnResult.Ok -and $columnLines.Count -eq $expectedColumns.Count -and @($columnLines|Where-Object{$_ -match '\|MISSING$'}).Count -eq 0
  foreach($name in $expectedColumns){if(@($columnLines|Where-Object{$_ -match ('^VEHICLE_COLUMN\|'+[regex]::Escape($name)+'\|')}).Count -ne 1){$columnsMatch=$false}}
  if(-not $columnsMatch){Write-Host 'FAIL [vehicle-columns]: expected catalog columns are missing or ambiguous.'}
  $allPassed=$columnsMatch -and $allPassed
  $constraintResult=Invoke-ProbeSql 'vehicle-tracker-constraints' $constraints
  $constraintMatch=$constraintResult.Ok -and $constraintResult.Output -match '(?m)^VEHICLE_CONSTRAINT\|tracker_device_id_not_null\|true$' -and $constraintResult.Output -match '(?m)^VEHICLE_CONSTRAINT\|tracker_device_id_single_column_unique\|true$'
  if(-not $constraintMatch){Write-Host 'FAIL [vehicle-tracker-constraints]: tracker NOT NULL or single-column UNIQUE contract differs.'}
  $allPassed=$constraintMatch -and $allPassed
  if(-not $allPassed){Write-Output 'OVERALL: BLOCKED; use the named SQLSTATE/column result. No writes were issued.';$exitCode=1}
  else{Write-Output 'OVERALL: Stage 10 catalog statements executed in read-only transactions. No writes were issued.';$exitCode=0}
}catch{
  $safe=[string]$_.Exception.Message -replace '(?i)(postgres(?:ql)?://\S+|password\s*[=:]\s*\S+|token\s*[=:]\s*\S+)','[REDACTED]';Write-Output ('BLOCKED: '+$safe);$exitCode=1
}finally{
  foreach($name in $pgEnvNames){[Environment]::SetEnvironmentVariable($name,$savedPgEnv[$name])}
  if($tempDir -and (Test-Path -LiteralPath $tempDir)){Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue}
}
exit $exitCode
