$ErrorActionPreference = 'Stop'

$debuggerPath = Join-Path $PSScriptRoot 'debug-gfleet-booking-geofence-fixtures.ps1'
if (-not (Test-Path -LiteralPath $debuggerPath -PathType Leaf)) {
  throw 'Fixture debugger is not present; expected pre-implementation test failure.'
}
$debuggerSource=[IO.File]::ReadAllText($debuggerPath)
$stage09Match=[regex]::Match($debuggerSource,"(?is)'09'\s*=\s*@'\s*(.*?)\r?\n'@")
if(-not $stage09Match.Success){throw 'Could not extract Stage 09 SQL for alias-scope regression checks.'}
function Test-Stage09CteSources([string]$Sql){
  $secure=[regex]::Match($Sql,'(?is)\bsecure\s+AS\s*\((.*?)\bchecks\s+AS\s*\(')
  if(-not $secure.Success){return $false}
  if($secure.Groups[1].Value -notmatch '(?is)\bAS\s+all_present\s+FROM\s+f\s*\)\s*,?\s*$'){return $false}
  $checks=[regex]::Match($Sql,'(?is)\bchecks\s+AS\s*\((.*?)\bSELECT\s+''RPC_CONTRACTS\|''')
  if(-not $checks.Success){return $false}
  return $checks.Groups[1].Value -match '(?is)\bAS\s+issues\s+FROM\s+secure\s*\)\s*,?\s*$' -and $Sql -match '(?is)\bFROM\s+checks\s*;'
}
if(-not (Test-Stage09CteSources $stage09Match.Groups[1].Value)){throw 'Stage 09 secure/checks CTE references lack their required range sources.'}
$invalidAliasSql=$stage09Match.Groups[1].Value -replace '(?im)^\s*FROM\s+f\s*\),?\s*$',''
if(Test-Stage09CteSources $invalidAliasSql){throw 'Stage 09 alias-scope regression check accepted a secure CTE with its FROM f clause removed.'}
$invalidSecureSql=$stage09Match.Groups[1].Value -replace '(?im)^\s*FROM\s+secure\s*\),?\s*$',''
if(Test-Stage09CteSources $invalidSecureSql){throw 'Stage 09 alias-scope regression check accepted a checks CTE with its FROM secure clause removed.'}
$stage10Match=[regex]::Match($debuggerSource,"(?is)'10'\s*=\s*@'\s*(.*?)\r?\n'@")
if(-not $stage10Match.Success){throw 'Could not extract Stage 10 SQL for catalog-column regression checks.'}
function Test-Stage10ProjectsTypmod([string]$Sql){
  $projection=[regex]::Match($Sql,'(?is)\bWITH\s+a\s+AS\s*\(\s*SELECT(?<columns>.*?)\bFROM\s+pg_catalog\.pg_attribute')
  return $projection.Success -and $projection.Groups['columns'].Value -match '(?i)\batttypmod\b' -and $Sql -match '(?i)\batttypmod\b'
}
if(-not (Test-Stage10ProjectsTypmod $stage10Match.Groups[1].Value)){throw 'Stage 10 reads atttypmod without projecting it from pg_catalog.pg_attribute.'}
$invalidStage10Sql=$stage10Match.Groups[1].Value -replace '(?i),\s*atttypmod\s*(?=FROM\s+pg_catalog\.pg_attribute)', ''
if(Test-Stage10ProjectsTypmod $invalidStage10Sql){throw 'Stage 10 undefined-column regression check accepted a query with atttypmod removed from its source projection.'}

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ("gfleet-fixture-debugger-tests-{0}" -f [Guid]::NewGuid())
$binDir = Join-Path $testRoot 'bin'
$localAppData = Join-Path $testRoot 'localappdata'
$testTemp = Join-Path $testRoot 'temp'
New-Item -ItemType Directory -Path $binDir,$localAppData,$testTemp | Out-Null
$oldPath = $env:PATH
$oldLocalAppData = $env:LOCALAPPDATA
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
$oldValues = @{}
$envNames = @(
  'GFLEET_ENV','GFLEET_DISPOSABLE_PROJECT_REF','GFLEET_DISPOSABLE_CONNECTION_METHOD',
  'GFLEET_DISPOSABLE_APPROVED_HOST','GFLEET_DISPOSABLE_APPROVED_PORT',
  'GFLEET_DISPOSABLE_APPROVED_USERNAME','GFLEET_DISPOSABLE_APPROVED_DATABASE',
  'GFLEET_DISPOSABLE_DATABASE_URL','GFLEET_BOUNDARY_USER_AGENT','PGPASSFILE',
  'GFLEET_TEST_STAFF_AUTH_UID','GFLEET_TEST_STAFF_PROFILE_ID',
  'GFLEET_TEST_ADMIN_AUTH_UID','GFLEET_TEST_ADMIN_PROFILE_ID',
  'GFLEET_TEST_CUSTOMER_AUTH_UID','GFLEET_TEST_CUSTOMER_PROFILE_ID',
  'GFLEET_DEBUG_MOCK_MODE','GFLEET_DEBUG_MOCK_CALL_LOG'
)
foreach ($name in $envNames) { $oldValues[$name] = [Environment]::GetEnvironmentVariable($name) }

try {
  $env:PATH = "$binDir;$oldPath"
  $env:LOCALAPPDATA = $localAppData
  $env:TEMP = $testTemp
  $env:TMP = $testTemp
  $env:GFLEET_ENV = 'disposable-test'
  $env:GFLEET_DISPOSABLE_PROJECT_REF = 'nizsdtcedfzxkbllipzl'
  $env:GFLEET_DISPOSABLE_CONNECTION_METHOD = 'session-pooler'
  $env:GFLEET_DISPOSABLE_APPROVED_HOST = 'aws-0-ap-northeast-1.pooler.supabase.com'
  $env:GFLEET_DISPOSABLE_APPROVED_PORT = '5432'
  $env:GFLEET_DISPOSABLE_APPROVED_USERNAME = 'postgres.nizsdtcedfzxkbllipzl'
  $env:GFLEET_DISPOSABLE_APPROVED_DATABASE = 'postgres'
  $env:GFLEET_DISPOSABLE_DATABASE_URL = 'postgresql://postgres.nizsdtcedfzxkbllipzl@aws-0-ap-northeast-1.pooler.supabase.com:5432/postgres'
  $env:GFLEET_BOUNDARY_USER_AGENT = 'G-FLEET diagnostics test contact: test@example.invalid'
  $env:PGPASSFILE = Join-Path $testRoot 'mock.pgpass'
  Set-Content -LiteralPath $env:PGPASSFILE -Value 'mock-only'
  $env:GFLEET_TEST_STAFF_AUTH_UID = '00000000-0000-4000-8000-000000000001'
  $env:GFLEET_TEST_STAFF_PROFILE_ID = '00000000-0000-4000-8000-000000000002'
  $env:GFLEET_TEST_ADMIN_AUTH_UID = '00000000-0000-4000-8000-000000000003'
  $env:GFLEET_TEST_ADMIN_PROFILE_ID = '00000000-0000-4000-8000-000000000004'
  $env:GFLEET_TEST_CUSTOMER_AUTH_UID = '00000000-0000-4000-8000-000000000005'
  $env:GFLEET_TEST_CUSTOMER_PROFILE_ID = '00000000-0000-4000-8000-000000000006'
  $env:GFLEET_DEBUG_MOCK_CALL_LOG = Join-Path $testRoot 'psql-calls.txt'

  $cmdShim = "@echo off`r`n`"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoLogo -NoProfile -ExecutionPolicy Bypass -File `"%~dp0psql-mock.ps1`" %*`r`nexit /b %ERRORLEVEL%`r`n"
  [IO.File]::WriteAllText((Join-Path $binDir 'psql.cmd'),$cmdShim,[Text.Encoding]::ASCII)

  @'
$PsqlArgs=$args
$ErrorActionPreference='Stop'
$sqlPath=$null
for($i=0;$i -lt $PsqlArgs.Count;$i++){if($PsqlArgs[$i] -eq '-f' -and $i+1 -lt $PsqlArgs.Count){$sqlPath=$PsqlArgs[$i+1]}}
if(-not $sqlPath -or -not (Test-Path -LiteralPath $sqlPath)){[Console]::Error.WriteLine('mock psql requires a SQL file');exit 91}
$sql=Get-Content -LiteralPath $sqlPath -Raw
Add-Content -LiteralPath $env:GFLEET_DEBUG_MOCK_CALL_LOG -Value ("FILE="+$sqlPath+"`nSQL="+$sql+"`n---")
if($sql -match '-- GFLEET_DEBUG:IDENTITY'){
  switch($env:GFLEET_DEBUG_MOCK_MODE){
    'auth-failure' {[Console]::Error.WriteLine('FATAL: password authentication failed for user "postgres"');exit 2}
    'identity-mismatch' {Write-Output 'postgres|wrongprojectref000000|disposable-test|gfleet-booking-geofence-dry-run|true';exit 0}
    'unclassified-error' {[Console]::Error.WriteLine('ERROR: opaque diagnostic payload password=MOCK_SECRET_CANARY');exit 2}
    default {Write-Output 'postgres|nizsdtcedfzxkbllipzl|disposable-test|gfleet-booking-geofence-dry-run|true';exit 0}
  }
}
if($sql -match '-- GFLEET_DEBUG:STAGE_08'){
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'expired-candidate'){Write-Output 'EXPIRED_CANDIDATES|1';exit 0}
  Write-Output 'EXPIRED_CANDIDATES|0';exit 0
}
if($sql -match '-- GFLEET_DEBUG:STAGE_09_RELATIONS'){
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'missing-relation'){Write-Output 'RELATION|private.gfleet_booking_missing|MISSING';exit 0}
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'wrong-relation-case'){Write-Output 'RELATION|public."VEHICLE"|MISSING_CASE_VARIANT=public.vehicle';exit 0}
  Write-Output 'RELATION|public."USERS"|PRESENT';Write-Output 'RELATION|public."VEHICLE"|PRESENT';Write-Output 'RELATION|public."BOOKINGS"|PRESENT';Write-Output 'RELATION|public."BOOKING_GEOFENCE_ASSIGNMENTS"|PRESENT';Write-Output 'RELATION|private.gfleet_booking_boundary_candidates|PRESENT';Write-Output 'RELATION|pg_catalog.pg_proc|PRESENT';Write-Output 'RELATION|pg_catalog.pg_class|PRESENT';Write-Output 'RELATION|pg_catalog.pg_namespace|PRESENT'
  exit 0
}
if($sql -match '-- GFLEET_DEBUG:STAGE_09_RPC'){
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'missing-rpc'){Write-Output 'RPC_CONTRACTS|FAIL|NO_EXPIRED_PURGE_DETECTED|MISSING_RPC=public.gfleet_booking_approve(uuid)';exit 0}
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'missing-grant'){Write-Output 'RPC_CONTRACTS|FAIL|NO_EXPIRED_PURGE_DETECTED|MISSING_GRANT=authenticated:EXECUTE';exit 0}
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'sqlstate-42p01'){[Console]::Error.WriteLine('ERROR:  42P01: relation "public.vehicle" does not exist');exit 3}
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'missing-from-alias'){[Console]::Error.WriteLine('ERROR:  42P01: missing FROM-clause entry for table "secure"');exit 3}
  Write-Output 'RPC_CONTRACTS|PASS|PURGES_EXPIRED_CANDIDATES|NONE'
  exit 0
}
if($sql -match '-- GFLEET_DEBUG:PREFLIGHT'){
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'sql-failure'){
    [Console]::Error.WriteLine('ERROR:  42601: syntax error at or near "VEHICLE"')
    exit 3
  }
  Write-Output 'GFLEET_FIXTURE_PREFLIGHT_PASS'
  exit 0
}
if($sql -match '-- GFLEET_DEBUG:STAGE_04'){Write-Output 'IDENTITIES|PASS';exit 0}
if($sql -match '-- GFLEET_DEBUG:STAGE_05'){Write-Output 'SETTINGS|PASS';exit 0}
if($sql -match '-- GFLEET_DEBUG:STAGE_06'){Write-Output 'VEHICLES|PASS';exit 0}
if($sql -match '-- GFLEET_DEBUG:STAGE_07'){Write-Output 'BOOKINGS_ASSIGNMENTS|PASS';exit 0}
if($sql -match '-- GFLEET_DEBUG:STAGE_10'){
  if($env:GFLEET_DEBUG_MOCK_MODE -eq 'stage10-undefined-column' -or $sql -notmatch '(?is)WITH a AS \(SELECT[^)]*\batttypmod\b[^)]*FROM pg_catalog\.pg_attribute'){
    [Console]::Error.WriteLine('ERROR:  42703: column "atttypmod" does not exist');exit 3
  }
  Write-Output 'SCHEMA|PASS';exit 0
}
[Console]::Error.WriteLine('ERROR: unsupported mock diagnostic SQL')
exit 92
'@ | Set-Content -LiteralPath (Join-Path $binDir 'psql-mock.ps1')

  $powershell = (Get-Command powershell.exe).Source
  $baseArgs = @('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$debuggerPath,
    '-DisposableProjectRef','nizsdtcedfzxkbllipzl','-ConfirmDisposableProjectRef','nizsdtcedfzxkbllipzl',
    '-ConnectionMethod','session-pooler','-ApprovedHost','aws-0-ap-northeast-1.pooler.supabase.com',
    '-ApprovedPort','5432','-ApprovedUsername','postgres.nizsdtcedfzxkbllipzl','-ApprovedDatabase','postgres',
    '-SkipBoundaryProvider')

  function Invoke-DebuggerCase([string]$Name,[string]$Mode,[string[]]$Arguments=$null) {
    $env:GFLEET_DEBUG_MOCK_MODE=$Mode
    Remove-Item -LiteralPath $env:GFLEET_DEBUG_MOCK_CALL_LOG -ErrorAction SilentlyContinue
    if($null -eq $Arguments){$Arguments=$baseArgs}
    $oldPreference=$ErrorActionPreference
    $ErrorActionPreference='Continue'
    try{$captured=@(& $powershell @Arguments 2>&1);$code=$LASTEXITCODE}finally{$ErrorActionPreference=$oldPreference}
    [pscustomobject]@{ExitCode=$code;Output=($captured|ForEach-Object{[string]$_}) -join "`n";Error='';Calls=if(Test-Path $env:GFLEET_DEBUG_MOCK_CALL_LOG){[IO.File]::ReadAllText($env:GFLEET_DEBUG_MOCK_CALL_LOG)}else{''}}
  }

  $cases = 4 # Stage 09 CTE-source and Stage 10 catalog-projection mutation checks ran above.
  $env:GFLEET_DEBUG_MOCK_MODE='success'
  $success=Invoke-DebuggerCase 'success' 'success'
  if($success.ExitCode -ne 0 -or $success.Output -notmatch 'PASS.*11.*preflight' -or $success.Output -notmatch 'NOT RUN.*boundary') {$saved=@(Get-ChildItem -LiteralPath $localAppData -Recurse -File -ErrorAction SilentlyContinue);$raw=if($saved){[IO.File]::ReadAllText($saved[0].FullName)}else{''};throw ('Mock success scenario did not complete all offline diagnostics: '+$success.Output+' '+$raw)};$cases++
  if($success.Calls -notmatch 'public\."VEHICLE"' -or $success.Calls -notmatch '-- GFLEET_DEBUG:PREFLIGHT' -or $success.Calls -notmatch 'FROM checks' -or $success.Calls -notmatch 'to_regclass\(e\.label\)' -or $success.Calls -notmatch '(?s)AS all_present\s+FROM f\)' -or $success.Calls -notmatch '(?s)AS issues\s+FROM secure\)' -or $success.Calls -notmatch '(?is)WITH a AS \(SELECT[^)]*\batttypmod\b[^)]*FROM pg_catalog\.pg_attribute'){throw 'Read-only SQL lost quoted identifier/preflight markers or Stage 09/10 catalog checks.'};$cases++

  $savedBoundaryUa=$env:GFLEET_BOUNDARY_USER_AGENT
  Remove-Item Env:GFLEET_BOUNDARY_USER_AGENT -ErrorAction SilentlyContinue
  $missing=Invoke-DebuggerCase 'missing-env' 'success'
  $env:GFLEET_BOUNDARY_USER_AGENT=$savedBoundaryUa
  if($missing.ExitCode -eq 0 -or $missing.Output -notmatch 'FAIL.*prerequisites' -or (Test-Path $env:GFLEET_DEBUG_MOCK_CALL_LOG)){throw 'Missing environment variables were not rejected before psql.'};$cases++

  $protectedArgs=@($baseArgs)
  $protectedArgs[$protectedArgs.IndexOf('-DisposableProjectRef')+1]='aoeyobbowvqcqaspeskj'
  $protectedArgs[$protectedArgs.IndexOf('-ConfirmDisposableProjectRef')+1]='aoeyobbowvqcqaspeskj'
  $env:GFLEET_DISPOSABLE_PROJECT_REF='aoeyobbowvqcqaspeskj'
  $protected=Invoke-DebuggerCase 'protected-target' 'success' $protectedArgs
  $env:GFLEET_DISPOSABLE_PROJECT_REF='nizsdtcedfzxkbllipzl'
  if($protected.ExitCode -eq 0 -or $protected.Output -notmatch 'FAIL.*endpoint' -or (Test-Path $env:GFLEET_DEBUG_MOCK_CALL_LOG)){throw 'Protected staging reference was not rejected before psql.'};$cases++

  $identity=Invoke-DebuggerCase 'identity-mismatch' 'identity-mismatch'
  if($identity.ExitCode -eq 0 -or $identity.Output -notmatch 'FAIL.*identity' -or $identity.Output -match 'wrongprojectref'){throw 'Mismatched identity was not safely rejected.'};$cases++

  $auth=Invoke-DebuggerCase 'auth-failure' 'auth-failure'
  if($auth.ExitCode -eq 0 -or $auth.Output -notmatch 'authentication' -or $auth.Output -match 'password authentication failed'){throw 'Authentication failure was not categorized and redacted.'};$cases++

  $sqlFailure=Invoke-DebuggerCase 'sql-failure' 'sql-failure'
  if($sqlFailure.ExitCode -eq 0 -or $sqlFailure.Output -notmatch '42601' -or $sqlFailure.Output -match 'syntax error at or near'){throw 'SQLSTATE or redaction check failed for SQL invocation error.'};$cases++

  $missingRelation=Invoke-DebuggerCase 'missing-relation' 'missing-relation'
  if($missingRelation.ExitCode -eq 0 -or $missingRelation.Output -notmatch 'private\.gfleet_booking_missing' -or $missingRelation.Output -notmatch 'MISSING'){throw 'Missing schema relation was not identified safely.'};$cases++

  $wrongCase=Invoke-DebuggerCase 'wrong-relation-case' 'wrong-relation-case'
  if($wrongCase.ExitCode -eq 0 -or $wrongCase.Output -notmatch 'public\."VEHICLE"' -or $wrongCase.Output -notmatch 'public\.vehicle'){throw 'Incorrect relation capitalization/quoting was not distinguished.'};$cases++

  $missingRpc=Invoke-DebuggerCase 'missing-rpc' 'missing-rpc'
  if($missingRpc.ExitCode -eq 0 -or $missingRpc.Output -notmatch 'gfleet_booking_approve'){throw 'Missing RPC definition was not reported.'};$cases++

  $missingGrant=Invoke-DebuggerCase 'missing-grant' 'missing-grant'
  if($missingGrant.ExitCode -eq 0 -or $missingGrant.Output -notmatch 'EXECUTE'){throw 'Missing function EXECUTE grant was not reported.'};$cases++

  $missingRelationState=Invoke-DebuggerCase 'sqlstate-42p01' 'sqlstate-42p01'
  if($missingRelationState.ExitCode -eq 0 -or $missingRelationState.Output -notmatch '42P01' -or $missingRelationState.Output -notmatch 'public\.vehicle' -or $missingRelationState.Output -match 'does not exist'){throw 'SQLSTATE 42P01 did not report only the sanitized relation identifier.'};$cases++

  $missingAlias=Invoke-DebuggerCase 'missing-from-alias' 'missing-from-alias'
  if($missingAlias.ExitCode -eq 0 -or $missingAlias.Output -notmatch '42P01' -or $missingAlias.Output -notmatch 'unresolved FROM-clause reference "secure"' -or $missingAlias.Output -match 'missing FROM-clause entry'){throw 'SQLSTATE 42P01 did not safely classify the unresolved CTE alias.'};$cases++

  $undefinedColumn=Invoke-DebuggerCase 'stage10-undefined-column' 'stage10-undefined-column'
  if($undefinedColumn.ExitCode -eq 0 -or $undefinedColumn.Output -notmatch '42703' -or $undefinedColumn.Output -notmatch 'column reference "atttypmod" is undefined' -or $undefinedColumn.Output -match 'does not exist'){throw 'SQLSTATE 42703 did not safely report the exact undefined column.'};$cases++

  $expired=Invoke-DebuggerCase 'expired-candidate' 'expired-candidate'
  if($expired.ExitCode -eq 0 -or $expired.Output -notmatch 'expired_candidates=1' -or $expired.Output -notmatch 'historical.*preserved'){throw ('Expired historical candidate was not reported as a non-destructive blocker: '+$expired.Output)};$cases++
  if($expired.Calls -match '(?i)SELECT\s+public\.gfleet_booking_boundary_candidate_register|PERFORM\s+public\.gfleet_booking_boundary_candidate_register'){throw 'Debugger invoked the candidate registration RPC and could delete historical rows.'};$cases++

  $unclassified=Invoke-DebuggerCase 'unclassified-error' 'unclassified-error'
  if($unclassified.ExitCode -eq 0 -or $unclassified.Output -match 'MOCK_SECRET_CANARY' -or $unclassified.Error -match 'MOCK_SECRET_CANARY'){throw 'Unclassified diagnostic leaked to console.'}
  $protectedLogs=@(Get-ChildItem -LiteralPath $localAppData -Recurse -File -ErrorAction SilentlyContinue)
  if(-not $protectedLogs -or -not (Select-String -LiteralPath $protectedLogs[0].FullName -Pattern 'MOCK_SECRET_CANARY' -Quiet)){throw 'Unclassified diagnostic was not retained in protected local evidence.'};$cases++
  $logAcl=Get-Acl -LiteralPath $protectedLogs[0].FullName
  $currentSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  if(-not $logAcl.AreAccessRulesProtected -or @($logAcl.Access|Where-Object{$_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value -ne $currentSid}).Count -gt 0){throw 'Unclassified diagnostic file ACL is not restricted to the current owner.'};$cases++

  $blockedLocalAppData=Join-Path $testRoot 'localappdata-is-file'
  [IO.File]::WriteAllText($blockedLocalAppData,'placeholder')
  $env:LOCALAPPDATA=$blockedLocalAppData
  $storageFailure=Invoke-DebuggerCase 'diagnostic-storage-failure' 'unclassified-error'
  $env:LOCALAPPDATA=$localAppData
  if($storageFailure.ExitCode -eq 0 -or $storageFailure.Output -notmatch 'diagnostic storage failed \([A-Za-z0-9_]+\)' -or $storageFailure.Output -notmatch 'unclassified PostgreSQL output suppressed' -or $storageFailure.Output -match 'MOCK_SECRET_CANARY'){throw 'Diagnostic storage failure was not distinct and safely redacted.'};$cases++

  $tempDirs=@(Get-ChildItem -LiteralPath $testTemp -Directory -ErrorAction SilentlyContinue)
  if($tempDirs.Count -ne 0){throw 'Debugger left temporary SQL or scratch directories after failure.'};$cases++
  if($success.Calls -match '(?im)^\s*(INSERT|UPDATE|DELETE|MERGE|CREATE|ALTER|DROP|TRUNCATE)\b'){throw 'Mock observed a persistent write statement in debugger SQL.'};$cases++

  Write-Output ("PASS: {0} mocked debugger checks completed; no database connection was made." -f $cases)
}
finally {
  $env:PATH=$oldPath
  $env:LOCALAPPDATA=$oldLocalAppData
  $env:TEMP=$oldTemp
  $env:TMP=$oldTmp
  foreach($name in $envNames){[Environment]::SetEnvironmentVariable($name,$oldValues[$name])}
  Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
}
