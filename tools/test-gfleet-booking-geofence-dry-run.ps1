$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot 'run-gfleet-booking-geofence-dry-run.ps1'
$projectRef = 'abcdefghijklmnopqrst'
$secret = 'fake-password-do-not-print'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ("gfleet-dry-run-test-{0}" -f [Guid]::NewGuid())
New-Item -ItemType Directory -Path $testRoot | Out-Null
$envNames = @('PATH','GFLEET_ENV','GFLEET_DISPOSABLE_PROJECT_REF','GFLEET_DISPOSABLE_DATABASE_URL',
  'GFLEET_STAGING_PROJECT_REF','GFLEET_PRODUCTION_PROJECT_REF','GFLEET_DRYRUN_TEST_MODE',
  'GFLEET_DRYRUN_TEST_LOG','GFLEET_DRYRUN_TEST_CAPTURE','PGHOST','PGPORT','PGDATABASE','PGUSER','PGPASSWORD','PGSSLMODE')
$oldEnv = @{}
foreach ($name in $envNames) { $oldEnv[$name] = [Environment]::GetEnvironmentVariable($name) }

function Assert-True([bool] $Condition,[string] $Message) { if (-not $Condition) { throw $Message } }
function Invoke-ExpectedFailure([scriptblock] $Action,[string] $ExpectedText) {
  $failure = $null
  try { & $Action } catch { $failure = $_.Exception.Message }
  if ($null -eq $failure) { throw "Expected failure containing '$ExpectedText'." }
  if ($failure -notlike "*$ExpectedText*") { throw $failure }
  return $failure
}
function Get-RunnerTempFiles {
  @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Filter 'gfleet-geofence-dry-run-*.sql' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
}
function Assert-RunnerTempFilesUnchanged([object[]] $Before) {
  $after = @(Get-RunnerTempFiles)
  if (($Before -join '|') -cne ($after -join '|')) { throw 'Temporary SQL file remained after dry-run completion.' }
}

try {
  . $scriptPath -DisposableProjectRef $projectRef -ConfirmDisposableProjectRef $projectRef
  $migration = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\docs\GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql'))
  $body = Get-VerifiedMigrationBody $migration
  Assert-True ($body -notmatch '(?im)^[ \t]*(BEGIN|COMMIT);[ \t]*$') 'The migration transaction delimiters were not removed.'
  foreach ($unexpected in @(
      "BEGIN;`nSELECT 1;`nROLLBACK;`nCOMMIT;",
      "BEGIN;`nDO `$body`$ BEGIN COMMIT; END `$body`$;`nCOMMIT;",
      "BEGIN;`nSELECT 1;`nSAVEPOINT unexpected;`nCOMMIT;",
      "BEGIN;`nSET SESSION CHARACTERISTICS AS TRANSACTION ISOLATION LEVEL SERIALIZABLE;`nCOMMIT;")) {
    [void](Invoke-ExpectedFailure { Get-VerifiedMigrationBody $unexpected } 'transaction-control')
  }
  [void](Invoke-ExpectedFailure { Get-VerifiedMigrationBody "BEGIN;`n\\! echo unsafe`nCOMMIT;" } 'psql meta-command')

  $shimPath = Join-Path $testRoot 'psql.cmd'
  $shim = @'
@echo off
setlocal
set "migration_file="
:scan
if "%~1"=="" goto scanned
if /I "%~1"=="-f" set "migration_file=%~2"
shift
goto scan
:scanned
if defined migration_file goto migration
goto identity
:migration
echo MIGRATION>>"%GFLEET_DRYRUN_TEST_LOG%"
copy /Y "%migration_file%" "%GFLEET_DRYRUN_TEST_CAPTURE%" >nul
if /I "%GFLEET_DRYRUN_TEST_MODE%"=="sql-failure" (
  echo ERROR: simulated preflight failure password=%PGPASSWORD% url=postgresql://%PGUSER%:%PGPASSWORD%@%PGHOST%/%PGDATABASE% 1>&2
  exit /b 3
)
findstr /L /C:"\set ON_ERROR_STOP on" "%migration_file%" >nul
if errorlevel 1 exit /b 8
findstr /L /C:"SET LOCAL lock_timeout = '5s';" "%migration_file%" >nul
if errorlevel 1 exit /b 9
findstr /L /C:"SET LOCAL statement_timeout = '180s';" "%migration_file%" >nul
if errorlevel 1 exit /b 10
findstr /L /C:"ROLLBACK;" "%migration_file%" >nul
if errorlevel 1 exit /b 11
echo GFLEET_DRY_RUN_VERIFY_OK
echo GFLEET_DRY_RUN_ROLLBACK_COMPLETE
echo GFLEET_DRY_RUN_POST_ROLLBACK_OK
exit /b 0
:identity
echo IDENTITY>>"%GFLEET_DRYRUN_TEST_LOG%"
if /I "%GFLEET_DRYRUN_TEST_MODE%"=="connection-failure" (
  echo connection failed password=%PGPASSWORD% url=postgresql://%PGUSER%:%PGPASSWORD%@%PGHOST%/%PGDATABASE% 1>&2
  exit /b 2
)
if /I "%GFLEET_DRYRUN_TEST_MODE%"=="identity-mismatch" (
  echo postgres^|zzzzzzzzzzzzzzzzzzzz^|disposable-test^|true
  exit /b 0
)
echo postgres^|%GFLEET_DISPOSABLE_PROJECT_REF%^|disposable-test^|true
exit /b 0
'@
  [IO.File]::WriteAllText($shimPath,$shim,[Text.Encoding]::ASCII)
  $env:PATH = "$testRoot;$($oldEnv.PATH)"
  $env:GFLEET_ENV = 'disposable-test'
  $env:GFLEET_DISPOSABLE_PROJECT_REF = $projectRef
  $env:GFLEET_DISPOSABLE_DATABASE_URL = "postgresql://postgres:$secret@db.$projectRef.supabase.co:5432/postgres"
  $env:GFLEET_DRYRUN_TEST_LOG = Join-Path $testRoot 'calls.log'
  $env:GFLEET_DRYRUN_TEST_CAPTURE = Join-Path $testRoot 'observed.sql'
  $env:PGHOST = 'prior-pg-host'
  $env:PGPORT = '6543'
  $env:PGDATABASE = 'prior-pg-database'
  $env:PGSSLMODE = 'verify-full'
  $env:PGPASSWORD = 'prior-pg-password'
  $env:PGUSER = 'prior-pg-user'

  $env:GFLEET_DRYRUN_TEST_MODE = 'success'
  $env:GFLEET_DRYRUN_TEST_LOG = Join-Path $testRoot 'success.log'
  Write-Output 'Test success flow'
  $beforeTempFiles = Get-RunnerTempFiles
  $success = @(& $scriptPath -DisposableProjectRef $projectRef -ConfirmDisposableProjectRef $projectRef 2>&1) -join "`n"
  Assert-True ($success -match 'identity verified') 'Success case did not report verified completion.'
  Assert-True (((Get-Content $env:GFLEET_DRYRUN_TEST_LOG) -join ',') -eq 'IDENTITY,MIGRATION') 'Success case did not verify identity before SQL.'
  $pgEnvRestored = $env:PGHOST -eq 'prior-pg-host' -and $env:PGPORT -eq '6543' -and $env:PGDATABASE -eq 'prior-pg-database' -and $env:PGSSLMODE -eq 'verify-full' -and $env:PGPASSWORD -eq 'prior-pg-password' -and $env:PGUSER -eq 'prior-pg-user'
  Assert-True $pgEnvRestored 'PostgreSQL environment was not restored.'
  $capturedSql = [IO.File]::ReadAllText($env:GFLEET_DRYRUN_TEST_CAPTURE)
  Assert-True ($capturedSql -match '(?m)^\\set ON_ERROR_STOP on$' -and $capturedSql -match "(?m)^BEGIN;$" -and $capturedSql -match '(?m)^ROLLBACK;$') 'The generated rollback wrapper is incomplete.'
  Assert-True ($capturedSql -notmatch '(?m)^COMMIT;$' -and ([regex]::Matches($capturedSql,'(?m)^BEGIN;$').Count -eq 1)) 'The generated SQL retained the migration transaction or has multiple transaction starts.'
  Assert-True ($capturedSql -match "enabled boolean NOT NULL DEFAULT false") 'The generated SQL no longer preserves the disabled feature default.'
  Assert-True ($capturedSql -match 'schema_hash' -and $capturedSql -match 'bookings_hash' -and $capturedSql -match 'geofence_hash' -and $capturedSql -match 'transition_hash' -and $capturedSql -match 'IS DISTINCT FROM false') 'The existing schema/data fingerprint or disabled-switch verification was removed.'
  Assert-RunnerTempFilesUnchanged $beforeTempFiles

  $env:GFLEET_DRYRUN_TEST_MODE = 'connection-failure'
  $env:GFLEET_DRYRUN_TEST_LOG = Join-Path $testRoot 'connection.log'
  Write-Output 'Test connection failure flow'
  $beforeTempFiles = Get-RunnerTempFiles
  $connectionMessage = Invoke-ExpectedFailure { & $scriptPath -DisposableProjectRef $projectRef -ConfirmDisposableProjectRef $projectRef } 'Disposable database identity verification failed'
  Assert-True ($connectionMessage -notmatch [regex]::Escape($secret) -and $connectionMessage -notmatch 'postgresql://') 'Connection error exposed a credential or URL.'
  Assert-True (((Get-Content $env:GFLEET_DRYRUN_TEST_LOG) -join ',') -eq 'IDENTITY') 'Migration was sent after identity connection failure.'
  Assert-True ($env:PGPASSWORD -eq 'prior-pg-password' -and $env:PGUSER -eq 'prior-pg-user') 'PostgreSQL environment was not restored after connection failure.'
  Assert-RunnerTempFilesUnchanged $beforeTempFiles

  $env:GFLEET_DRYRUN_TEST_MODE = 'identity-mismatch'
  $env:GFLEET_DRYRUN_TEST_LOG = Join-Path $testRoot 'identity.log'
  Write-Output 'Test identity mismatch flow'
  [void](Invoke-ExpectedFailure { & $scriptPath -DisposableProjectRef $projectRef -ConfirmDisposableProjectRef $projectRef } 'Database identity marker')
  Assert-True (((Get-Content $env:GFLEET_DRYRUN_TEST_LOG) -join ',') -eq 'IDENTITY') 'Migration was sent to an unexpected database identity.'

  $env:GFLEET_DRYRUN_TEST_LOG = Join-Path $testRoot 'url-mismatch.log'
  $env:GFLEET_DISPOSABLE_DATABASE_URL = "postgresql://postgres:$secret@db.zzzzzzzzzzzzzzzzzzzz.supabase.co:5432/postgres"
  [void](Invoke-ExpectedFailure { & $scriptPath -DisposableProjectRef $projectRef -ConfirmDisposableProjectRef $projectRef } 'Connection must be the confirmed disposable postgres database')
  Assert-True (-not (Test-Path -LiteralPath $env:GFLEET_DRYRUN_TEST_LOG)) 'Database was contacted before URL/project ref validation.'
  $env:GFLEET_DISPOSABLE_DATABASE_URL = "postgresql://postgres:$secret@db.$projectRef.supabase.co:5432/postgres"

  $env:GFLEET_DRYRUN_TEST_MODE = 'sql-failure'
  $env:GFLEET_DRYRUN_TEST_LOG = Join-Path $testRoot 'sql-failure.log'
  Write-Output 'Test SQL failure flow'
  $beforeTempFiles = Get-RunnerTempFiles
  $sqlMessage = Invoke-ExpectedFailure { & $scriptPath -DisposableProjectRef $projectRef -ConfirmDisposableProjectRef $projectRef } 'Geofence dry-run SQL failed'
  Assert-True ($sqlMessage -notmatch [regex]::Escape($secret) -and $sqlMessage -notmatch 'postgresql://') 'SQL error exposed a credential or URL.'
  $pgEnvRestored = $env:PGHOST -eq 'prior-pg-host' -and $env:PGPORT -eq '6543' -and $env:PGDATABASE -eq 'prior-pg-database' -and $env:PGSSLMODE -eq 'verify-full' -and $env:PGPASSWORD -eq 'prior-pg-password' -and $env:PGUSER -eq 'prior-pg-user'
  Assert-True $pgEnvRestored 'PostgreSQL environment was not restored after SQL failure.'
  Assert-RunnerTempFilesUnchanged $beforeTempFiles

  $env:GFLEET_DISPOSABLE_PROJECT_REF = 'aoeyobbowvqcqaspeskj'
  $protected = Invoke-ExpectedFailure { & $scriptPath -DisposableProjectRef 'aoeyobbowvqcqaspeskj' -ConfirmDisposableProjectRef 'aoeyobbowvqcqaspeskj' } 'reserved for operational staging or production'
  Assert-True ($protected -notmatch [regex]::Escape($secret)) 'Protected-project rejection exposed credentials.'
  $env:GFLEET_DISPOSABLE_PROJECT_REF = 'jvpqereqibagkqpcjnav'
  [void](Invoke-ExpectedFailure { & $scriptPath -DisposableProjectRef 'jvpqereqibagkqpcjnav' -ConfirmDisposableProjectRef 'jvpqereqibagkqpcjnav' } 'reserved for operational staging or production')
  $env:GFLEET_DISPOSABLE_PROJECT_REF = $projectRef
  [void](Invoke-ExpectedFailure { & $scriptPath -DisposableProjectRef $projectRef -ConfirmDisposableProjectRef 'zzzzzzzzzzzzzzzzzzzz' } 'Type the intended disposable project reference again')
  Write-Output 'Dry-run safety tests passed: success/rollback markers, identity-first ordering, SQL and connection failures, transaction-control rejection, protected-project denial, secret suppression, and environment restoration.'
}
finally {
  foreach ($name in $envNames) { [Environment]::SetEnvironmentVariable($name,$oldEnv[$name]) }
  Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
}
