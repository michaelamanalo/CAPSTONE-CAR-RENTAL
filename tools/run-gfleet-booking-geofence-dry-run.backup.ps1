param(
  [Parameter(Mandatory = $true)]
  [ValidatePattern('^[a-z0-9]{20}$')]
  [string] $DisposableProjectRef,

  [Parameter(Mandatory = $true)]
  [ValidatePattern('^[a-z0-9]{20}$')]
  [string] $ConfirmDisposableProjectRef
)

$ErrorActionPreference = 'Stop'

function ConvertTo-SqlCodeOnly([string] $Text) {
  $builder = [System.Text.StringBuilder]::new($Text.Length)
  $state = 'code'
  $blockDepth = 0
  $dollarTag = ''
  $i = 0
  while ($i -lt $Text.Length) {
    $ch = $Text[$i]
    $next = if ($i + 1 -lt $Text.Length) { $Text[$i + 1] } else { [char]0 }
    if ($state -eq 'line-comment') {
      if ($ch -eq "`r" -or $ch -eq "`n") { [void]$builder.Append($ch); $state = 'code' } else { [void]$builder.Append(' ') }
      $i++
      continue
    }
    if ($state -eq 'block-comment') {
      if ($ch -eq '/' -and $next -eq '*') { [void]$builder.Append('  '); $blockDepth++; $i += 2; continue }
      if ($ch -eq '*' -and $next -eq '/') { [void]$builder.Append('  '); $blockDepth--; $i += 2; if ($blockDepth -eq 0) { $state = 'code' }; continue }
      [void]$builder.Append($(if ($ch -eq "`r" -or $ch -eq "`n") { $ch } else { ' ' }))
      $i++
      continue
    }
    if ($state -eq 'single-quote') {
      if ($ch -eq "'" -and $next -eq "'") { [void]$builder.Append('  '); $i += 2; continue }
      if ($ch -eq "'" ) { [void]$builder.Append(' '); $state = 'code'; $i++; continue }
      if ($ch -eq '\' -and $i -gt 0 -and $Text[$i - 1] -match '[eE]' -and $i + 1 -lt $Text.Length) {
        [void]$builder.Append('  '); $i += 2; continue
      }
      [void]$builder.Append($(if ($ch -eq "`r" -or $ch -eq "`n") { $ch } else { ' ' }))
      $i++
      continue
    }
    if ($state -eq 'double-quote') {
      if ($ch -eq '"' -and $next -eq '"') { [void]$builder.Append('  '); $i += 2; continue }
      if ($ch -eq '"') { [void]$builder.Append(' '); $state = 'code'; $i++; continue }
      [void]$builder.Append($(if ($ch -eq "`r" -or $ch -eq "`n") { $ch } else { ' ' }))
      $i++
      continue
    }
    if ($state -eq 'dollar-quote') {
      if ($Text.Substring($i).StartsWith($dollarTag,[StringComparison]::Ordinal)) {
        [void]$builder.Append(' ' * $dollarTag.Length); $i += $dollarTag.Length; $state = 'code'; $dollarTag = ''; continue
      }
      [void]$builder.Append($(if ($ch -eq "`r" -or $ch -eq "`n") { $ch } else { ' ' }))
      $i++
      continue
    }

    if ($ch -eq '-' -and $next -eq '-') { [void]$builder.Append('  '); $state = 'line-comment'; $i += 2; continue }
    if ($ch -eq '/' -and $next -eq '*') { [void]$builder.Append('  '); $state = 'block-comment'; $blockDepth = 1; $i += 2; continue }
    if ($ch -eq "'") { [void]$builder.Append(' '); $state = 'single-quote'; $i++; continue }
    if ($ch -eq '"') { [void]$builder.Append(' '); $state = 'double-quote'; $i++; continue }
    if ($ch -eq '$') {
      $tagMatch = [regex]::Match($Text.Substring($i), '^\$(?:[A-Za-z_][A-Za-z0-9_]*)?\$')
      if ($tagMatch.Success) {
        $dollarTag = $tagMatch.Value; [void]$builder.Append(' ' * $dollarTag.Length); $state = 'dollar-quote'; $i += $dollarTag.Length; continue
      }
    }
    [void]$builder.Append($ch)
    $i++
  }
  if ($state -ne 'code' -and $state -ne 'line-comment') { throw 'Migration SQL has an unterminated quote or comment.' }
  return $builder.ToString()
}

function Get-VerifiedMigrationBody([string] $Text) {
  if ($Text -match '(?im)^[ \t]*\\') { throw 'Migration SQL contains a psql meta-command; refusing to run it.' }
  $dollarBodies = [regex]::Matches($Text,'(?s)(\$(?:[A-Za-z_][A-Za-z0-9_]*)?\$)(.*?)\1')
  foreach ($match in $dollarBodies) {
    $bodyCode = ConvertTo-SqlCodeOnly $match.Groups[2].Value
    if ($bodyCode -match '(?im)\b(?:COMMIT|ROLLBACK|ABORT|SAVEPOINT|RELEASE|PREPARE\s+TRANSACTION|START\s+TRANSACTION)\b\s*(?:WORK|TRANSACTION)?\s*;') {
      throw 'Unexpected transaction-control statement found inside a SQL/PLpgSQL body.'
    }
  }
  $code = ConvertTo-SqlCodeOnly $Text
  $statements = @($code -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  if ($statements.Count -lt 2 -or $statements[0] -notmatch '^BEGIN$' -or $statements[-1] -notmatch '^COMMIT$') {
    throw 'Migration must start with one standalone BEGIN; and end with one standalone COMMIT;.'
  }
  $transactionControl = '(?i)^(?:BEGIN|START\s+TRANSACTION|COMMIT|END|ROLLBACK|ABORT|SAVEPOINT|RELEASE(?:\s+SAVEPOINT)?|PREPARE\s+TRANSACTION|SET\s+(?:(?:LOCAL|SESSION)\s+)?TRANSACTION|SET\s+SESSION\s+CHARACTERISTICS\s+AS\s+TRANSACTION)(?:\s|$)'
  $controls = @($statements | Where-Object { $_ -match $transactionControl })
  if ($controls.Count -ne 2 -or $controls[0] -notmatch '^BEGIN$' -or $controls[1] -notmatch '^COMMIT$') {
    throw 'Unexpected transaction-control statement found in migration SQL.'
  }
  $beginLines = [regex]::Matches($Text, '(?im)^[ \t]*BEGIN[ \t]*;[ \t]*(?:\r?\n|$)')
  $commitLines = [regex]::Matches($Text, '(?im)^[ \t]*COMMIT[ \t]*;[ \t]*(?:\r?\n|$)')
  if ($beginLines.Count -ne 1 -or $commitLines.Count -ne 1) {
    throw 'Could not safely identify the migration-owned BEGIN; and COMMIT; lines.'
  }
  $sanitizedTail = (ConvertTo-SqlCodeOnly $Text).TrimEnd()
  if ($sanitizedTail -notmatch '(?is)COMMIT[ \t]*;$') { throw 'COMMIT; is not the final SQL statement.' }

  $begin = $beginLines[0]
  $body = $Text.Remove($begin.Index,$begin.Length)
  $commit = [regex]::Match($body, '(?im)^[ \t]*COMMIT[ \t]*;[ \t]*(?:\r?\n|$)')
  if (-not $commit.Success) { throw 'Could not remove the final migration-owned COMMIT;.' }
  $body = $body.Remove($commit.Index,$commit.Length)
  $remaining = @((ConvertTo-SqlCodeOnly $body) -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ -match $transactionControl })
  if ($remaining.Count -gt 0) { throw 'Transaction-control SQL remains after removing the migration delimiters.' }
  return $body
}

function Get-SafePsqlFailure([object[]] $Output,[int] $ExitCode,[string] $Phase) {
  # Never echo the SQL statement, complete server error, filepath, credentials, or connection URL.
  $joined = $Output -join "`n"
  $errorCount = [regex]::Matches($joined,'(?im)(?:^|\s)ERROR:').Count
  $errorMatch = [regex]::Match($joined,'(?im)^psql:[^\r\n]*?:(\d+):\s*ERROR:\s*(?:([0-9A-Z]{5}):\s*)?([^\r\n]*)')
  $lineText = ''
  $stateText = ''
  $reasonText = ''
  if ($errorMatch.Success) {
    $lineText = '; generated SQL line ' + $errorMatch.Groups[1].Value
    if ($errorMatch.Groups[2].Success) {
      $stateText = '; SQLSTATE ' + $errorMatch.Groups[2].Value
    }
    # Only display an explicitly recognized static preflight error; suppress all other messages.
    $message = $errorMatch.Groups[3].Value.Trim()
    if ($message -match '^booking geofence preflight: [A-Za-z0-9 _./(),:-]{1,170}$') {
      $reasonText = '; ' + $message
    }
  }
  return "$Phase failed (psql exit $ExitCode; $errorCount server error line(s)$lineText$stateText$reasonText). Full server error is suppressed to protect credentials."
}

function Invoke-PsqlCaptured([string] $Executable,[string[]] $Arguments) {
  $savedErrorActionPreference = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $captured = @()
  $exitCode = -1
  try {
    $captured = @(& $Executable @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
  } catch {
    # Invocation details and process output are intentionally withheld.
  } finally {
    $ErrorActionPreference = $savedErrorActionPreference
  }
  return [pscustomobject]@{ Output = $captured; ExitCode = $exitCode }
}

function Invoke-GfleetBookingGeofenceDryRun {
  if ($DisposableProjectRef -cne 'nizsdtcedfzxkbllipzl') { throw 'This reviewed runner is restricted to the G-FLEET disposable project.' }
  if ($ConfirmDisposableProjectRef -cne $DisposableProjectRef) { throw 'Type the intended disposable project reference again in -ConfirmDisposableProjectRef.' }
  if ($env:GFLEET_ENV -cne 'disposable-test' -or $env:GFLEET_DISPOSABLE_PROJECT_REF -cne $DisposableProjectRef) {
    throw 'Set GFLEET_ENV=disposable-test and GFLEET_DISPOSABLE_PROJECT_REF to the confirmed disposable project.'
  }
  $protectedRefs = @(
    'aoeyobbowvqcqaspeskj', # existing operational G-FLEET staging project
    'jvpqereqibagkqpcjnav', # G-FLEET production project
    $env:GFLEET_STAGING_PROJECT_REF,
    $env:GFLEET_PRODUCTION_PROJECT_REF
  ) | Where-Object { $_ }
  if ($DisposableProjectRef -in $protectedRefs) { throw 'The selected project is reserved for operational staging or production.' }
  if (-not $env:GFLEET_DISPOSABLE_DATABASE_URL) { throw 'GFLEET_DISPOSABLE_DATABASE_URL is required.' }
  try { $databaseUri = [Uri]$env:GFLEET_DISPOSABLE_DATABASE_URL } catch { throw 'The disposable database URL is malformed; its value was not displayed.' }
  # A direct endpoint is normally IPv6-only; the IPv4 Session Pooler is also accepted.
  # Session pooler host is shared across projects, so the username MUST include the project ref.
  $directHost = "db.$DisposableProjectRef.supabase.co"
  $poolerHost = $databaseUri.Host -match '^aws-[0-9]+-[a-z0-9-]+\.pooler\.supabase\.com$'
  $directMode = $databaseUri.Host -ceq $directHost
  $databaseName = [Uri]::UnescapeDataString($databaseUri.AbsolutePath.TrimStart('/'))
  $userInfo = @($databaseUri.UserInfo -split ':',2)
  $databaseUser = if ($userInfo.Count) { [Uri]::UnescapeDataString($userInfo[0]) } else { '' }
  $usernameMatchesHost = ($directMode -and $databaseUser -ceq 'postgres') -or ($poolerHost -and $databaseUser -ceq "postgres.$DisposableProjectRef")
  if ($databaseUri.Scheme -notin @('postgres','postgresql') -or
      -not ($directMode -or $poolerHost) -or
      -not $usernameMatchesHost -or
      $databaseUri.Port -ne 5432 -or
      $databaseName -cne 'postgres' -or
      $databaseUri.Fragment -or $databaseUri.Query) {
    throw 'Connection must be the confirmed disposable postgres database, via direct or IPv4 Session Pooler on port 5432 with the correct project-scoped username.'
  }
  $psql = Get-Command psql -ErrorAction SilentlyContinue
  if (-not $psql) { throw 'psql is required; no database connection was attempted.' }

  $migrationPath = Join-Path $PSScriptRoot '..\docs\GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql'
  $migration = [IO.File]::ReadAllText([IO.Path]::GetFullPath($migrationPath))
  $body = Get-VerifiedMigrationBody $migration
  $tempSql = Join-Path ([IO.Path]::GetTempPath()) ("gfleet-geofence-dry-run-{0}.sql" -f [Guid]::NewGuid())
  $pgEnvNames = @('PGHOST','PGPORT','PGDATABASE','PGUSER','PGPASSWORD','PGSSLMODE')
  $oldPgEnv = @{}
  foreach ($name in $pgEnvNames) { $oldPgEnv[$name] = [Environment]::GetEnvironmentVariable($name) }
  try {
    $wrapper = @'
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '180s';
-- With ON_ERROR_STOP on, any SQL failure closes psql with this transaction open.
-- PostgreSQL rolls back the open transaction when the failed session disconnects.
CREATE TEMP TABLE gfleet_geofence_pre_migration AS
SELECT md5(pg_get_functiondef('private.gfleet_booking_transition(text,uuid,text)'::regprocedure)) AS transition_hash,
       (SELECT md5(coalesce(string_agg(object_def,E'\n' ORDER BY object_def),'')) FROM (
         SELECT 'relation:'||c.relname||':'||c.relrowsecurity||':'||c.relforcerowsecurity AS object_def
           FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
         UNION ALL
         SELECT 'column:'||c.relname||':'||a.attnum||':'||a.attname||':'||format_type(a.atttypid,a.atttypmod)||':'||a.attnotnull||':'||coalesce(pg_get_expr(d.adbin,d.adrelid),'')
           FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
           JOIN pg_attribute a ON a.attrelid=c.oid LEFT JOIN pg_attrdef d ON d.adrelid=c.oid AND d.adnum=a.attnum
          WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
            AND a.attnum>0 AND NOT a.attisdropped
         UNION ALL
         SELECT 'constraint:'||c.relname||':'||con.conname||':'||pg_get_constraintdef(con.oid,true)||':'||con.convalidated
           FROM pg_constraint con JOIN pg_class c ON c.oid=con.conrelid JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
         UNION ALL
         SELECT 'index:'||c.relname||':'||i.relname||':'||pg_get_indexdef(i.oid)||':'||ix.indisunique||':'||ix.indisvalid
           FROM pg_index ix JOIN pg_class c ON c.oid=ix.indrelid JOIN pg_namespace n ON n.oid=c.relnamespace
           JOIN pg_class i ON i.oid=ix.indexrelid
          WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
            AND i.relname<>'booking_geofence_booking_vehicle_key'
         UNION ALL
         SELECT 'policy:'||c.relname||':'||p.polname||':'||p.polcmd||':'||p.polroles::text||':'||coalesce(pg_get_expr(p.polqual,p.polrelid),'')||':'||coalesce(pg_get_expr(p.polwithcheck,p.polrelid),'')
           FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
         UNION ALL
         SELECT 'trigger:'||c.relname||':'||t.tgname||':'||t.tgenabled||':'||pg_get_triggerdef(t.oid,true)
           FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY') AND NOT t.tgisinternal
       ) schema_objects) AS schema_hash,
       (SELECT count(*) FROM public."BOOKINGS") AS bookings_count,
       (SELECT md5(coalesce(string_agg(to_jsonb(b)::text, E'\n' ORDER BY b.booking_id), '')) FROM public."BOOKINGS" b) AS bookings_hash,
       (SELECT count(*) FROM public."GEOFENCE") AS geofence_count,
       (SELECT md5(coalesce(string_agg(to_jsonb(g)::text, E'\n' ORDER BY g.geofence_id), '')) FROM public."GEOFENCE" g) AS geofence_hash,
       (SELECT count(*) FROM public."GEOFENCE_EVENTS") AS events_count,
       (SELECT md5(coalesce(string_agg(to_jsonb(e)::text, E'\n' ORDER BY e.ctid), '')) FROM public."GEOFENCE_EVENTS" e) AS events_hash;
'@
    $verify = @'
DO $verify$
DECLARE before_state record;
BEGIN
  SELECT * INTO STRICT before_state FROM pg_temp.gfleet_geofence_pre_migration;
  IF md5(pg_get_functiondef('private.gfleet_booking_transition(text,uuid,text)'::regprocedure)) <> before_state.transition_hash THEN
    RAISE EXCEPTION 'dry-run changed private.gfleet_booking_transition';
  END IF;
  IF (SELECT md5(coalesce(string_agg(object_def,E'\n' ORDER BY object_def),'')) FROM (
       SELECT 'relation:'||c.relname||':'||c.relrowsecurity||':'||c.relforcerowsecurity AS object_def
         FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
       UNION ALL
       SELECT 'column:'||c.relname||':'||a.attnum||':'||a.attname||':'||format_type(a.atttypid,a.atttypmod)||':'||a.attnotnull||':'||coalesce(pg_get_expr(d.adbin,d.adrelid),'')
         FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
         JOIN pg_attribute a ON a.attrelid=c.oid LEFT JOIN pg_attrdef d ON d.adrelid=c.oid AND d.adnum=a.attnum
        WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
          AND a.attnum>0 AND NOT a.attisdropped
       UNION ALL
       SELECT 'constraint:'||c.relname||':'||con.conname||':'||pg_get_constraintdef(con.oid,true)||':'||con.convalidated
         FROM pg_constraint con JOIN pg_class c ON c.oid=con.conrelid JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
       UNION ALL
       SELECT 'index:'||c.relname||':'||i.relname||':'||pg_get_indexdef(i.oid)||':'||ix.indisunique||':'||ix.indisvalid
         FROM pg_index ix JOIN pg_class c ON c.oid=ix.indrelid JOIN pg_namespace n ON n.oid=c.relnamespace
         JOIN pg_class i ON i.oid=ix.indexrelid
        WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
          AND i.relname<>'booking_geofence_booking_vehicle_key'
       UNION ALL
       SELECT 'policy:'||c.relname||':'||p.polname||':'||p.polcmd||':'||p.polroles::text||':'||coalesce(pg_get_expr(p.polqual,p.polrelid),'')||':'||coalesce(pg_get_expr(p.polwithcheck,p.polrelid),'')
         FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY')
       UNION ALL
       SELECT 'trigger:'||c.relname||':'||t.tgname||':'||t.tgenabled||':'||pg_get_triggerdef(t.oid,true)
         FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','GEOFENCE','GEOFENCE_EVENTS','AUDIT_LOGS','BOOKING_STATUS_HISTORY') AND NOT t.tgisinternal
     ) schema_objects) <> before_state.schema_hash THEN
    RAISE EXCEPTION 'dry-run changed the fingerprinted legacy schema';
  END IF;
  IF (SELECT count(*) FROM public."BOOKINGS") <> before_state.bookings_count
     OR (SELECT md5(coalesce(string_agg(to_jsonb(b)::text, E'\n' ORDER BY b.booking_id), '')) FROM public."BOOKINGS" b) <> before_state.bookings_hash
     OR (SELECT count(*) FROM public."GEOFENCE") <> before_state.geofence_count
     OR (SELECT md5(coalesce(string_agg(to_jsonb(g)::text, E'\n' ORDER BY g.geofence_id), '')) FROM public."GEOFENCE" g) <> before_state.geofence_hash
     OR (SELECT count(*) FROM public."GEOFENCE_EVENTS") <> before_state.events_count
     OR (SELECT md5(coalesce(string_agg(to_jsonb(e)::text, E'\n' ORDER BY e.ctid), '')) FROM public."GEOFENCE_EVENTS" e) <> before_state.events_hash THEN
    RAISE EXCEPTION 'dry-run changed existing bookings or legacy geofence records';
  END IF;
  IF (SELECT enabled FROM private.gfleet_booking_geofence_settings WHERE singleton) IS DISTINCT FROM false
     OR to_regclass('public."BOOKING_GEOFENCE_ASSIGNMENTS"') IS NULL
     OR to_regclass('public."BOOKING_GEOFENCE_EVENTS"') IS NULL THEN
    RAISE EXCEPTION 'dry-run postconditions failed or feature switch is not disabled';
  END IF;
END
$verify$;
\echo GFLEET_DRY_RUN_VERIFY_OK
ROLLBACK;
\echo GFLEET_DRY_RUN_ROLLBACK_COMPLETE
-- Read-only post-rollback verification in the same session, after DDL has rolled back.
DO $postcheck$
BEGIN
  IF to_regclass('public."BOOKING_GEOFENCE_ASSIGNMENTS"') IS NOT NULL
     OR to_regclass('public."BOOKING_GEOFENCE_EVENTS"') IS NOT NULL
     OR to_regclass('private.gfleet_booking_geofence_settings') IS NOT NULL THEN
    RAISE EXCEPTION 'dry-run rollback postcheck failed: new geofence objects persisted';
  END IF;
  IF (SELECT enabled FROM private.gfleet_booking_engine_settings WHERE singleton) IS DISTINCT FROM false
     OR (SELECT enabled FROM private.gfleet_geofence_settings WHERE singleton) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'dry-run rollback postcheck failed: baseline feature switches changed';
  END IF;
END
$postcheck$;
\echo GFLEET_DRY_RUN_POST_ROLLBACK_OK
'@
    [IO.File]::WriteAllText($tempSql, $wrapper + "`r`n" + $body + "`r`n" + $verify, [Text.UTF8Encoding]::new($false))

    $env:PGHOST = $databaseUri.Host
    $env:PGPORT = if ($databaseUri.IsDefaultPort) { '5432' } else { [string]$databaseUri.Port }
    $env:PGDATABASE = [Uri]::UnescapeDataString($databaseUri.AbsolutePath.TrimStart('/'))
    $env:PGUSER = [Uri]::UnescapeDataString($userInfo[0])
    if ($userInfo.Count -gt 1) { $env:PGPASSWORD = [Uri]::UnescapeDataString($userInfo[1]) }
    else { Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue }
    $env:PGSSLMODE = 'require'

    # Verify host-selected and DBA-marked database identity before sending the migration body.
    # psql -c sends SQL directly to the server; :'name' interpolation is not applied.
    # DisposableProjectRef has already passed the strict ^[a-z0-9]{20}$ parameter validator.
    $identitySql = "SELECT current_database() || '|' || project_ref || '|' || environment || '|' || is_disposable::text FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='$DisposableProjectRef' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE;"
    $identityResult = Invoke-PsqlCaptured $psql.Source @('-X','-w','-A','-t','-v','ON_ERROR_STOP=1','-c',$identitySql)
    $identityOutput = $identityResult.Output
    $identityExit = $identityResult.ExitCode
    $identity = ($identityOutput -join '').Trim()
    $expectedIdentity = "postgres|$DisposableProjectRef|disposable-test|true"
    if ($identityExit -ne 0) { throw (Get-SafePsqlFailure $identityOutput $identityExit 'Disposable database identity verification') }
    if ($identity -cne $expectedIdentity) { throw 'Database identity marker did not exactly match the confirmed disposable project; migration SQL was not sent.' }

    $sqlResult = Invoke-PsqlCaptured $psql.Source @('-X','-w','-v','VERBOSITY=verbose','-f',$tempSql)
    $output = $sqlResult.Output
    $exitCode = $sqlResult.ExitCode
    $rendered = $output -join "`n"
    if ($exitCode -ne 0 -or $rendered -match '(?i)ERROR:' ) { throw (Get-SafePsqlFailure $output $exitCode 'Geofence dry-run SQL') }
    if ($rendered -notmatch 'GFLEET_DRY_RUN_VERIFY_OK' -or $rendered -notmatch 'GFLEET_DRY_RUN_ROLLBACK_COMPLETE' -or $rendered -notmatch 'GFLEET_DRY_RUN_POST_ROLLBACK_OK') {
      throw 'Dry-run SQL ended without all verification and rollback markers; detailed psql output was suppressed.'
    }
    Write-Output 'Disposable database identity verified. Migration SQL checks passed; rollback and read-only post-rollback checks completed; feature remains disabled.'
  }
  finally {
    foreach ($name in $pgEnvNames) { [Environment]::SetEnvironmentVariable($name,$oldPgEnv[$name]) }
    Remove-Item -LiteralPath $tempSql -Force -ErrorAction SilentlyContinue
  }
}

# Dot-sourcing exposes only the pure SQL-envelope helpers for offline validation.
if ($MyInvocation.InvocationName -ne '.') { Invoke-GfleetBookingGeofenceDryRun }