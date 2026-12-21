# G-FLEET booking geofence compatibility and verification report

**Review status:** review-only proposal; not deployed or executed. The staging owner confirmed that pickup, return, and cancel are thin wrappers around `private.gfleet_booking_transition`. Owner-verified operational staging evidence now confirms exactly one `public.gfleet_booking_cancel(uuid,text)` with `p_booking_id uuid, p_reason text DEFAULT NULL::text`, one default argument, `SECURITY DEFINER`, and SQL language. This matches the migration's function identity and resolves the earlier signature discrepancy. The exact body, return type, owner, settings, and ACL still require comparison from the read-only catalog export. The private transition helper remains untouched by the proposal.

The owner-captured current transition definition was compared with current repository SQL. It differs materially from the older tracked booking-engine snapshot: it rejects early pickup, requires an Available vehicle with no other Active booking, marks the vehicle Rented at pickup and restores Available after return when appropriate, and returns actual pickup/return timestamps. The geofence preflight accepts these live contract markers while preserving the existing `SECURITY DEFINER`, postgres ownership, fixed search path, row-security-off and non-executable-to-authenticated checks; it does not replace the helper. See the [captured source](migration-preparation/GFLEET_OWNER_VERIFIED_LIVE_FUNCTION_SOURCE.md).

See [Phase 2 migration reconciliation and deployment preparation](GFLEET_PHASE_2_MIGRATION_RECONCILIATION.md) for the current repository migration inventory, owner-reported deployment state, local verification, and remaining blockers. Candidate IDs are resolved by the database assignment RPC, so API requests may be handled by a different server instance from the boundary search request; geometry is never reposted from the browser.

## Compatibility decisions

- **Booking lifecycle:** With the new switch false, pickup calls the existing authorized transition without requiring an assignment. A staged `ready` assignment is retained as `not_enforced`. With the switch true, pickup requires a ready assignment matching the booking and vehicle, then activates it in the same transaction. The public authorized pickup wrapper is the only supported authenticated pickup path; the private transition remains ungranted to API roles. Previously approved bookings remain approved. When the switch is enabled, they need a booking-specific ready boundary before pickup. No legacy vehicle boundary is inherited.
- **Transition behavior:** The unchanged live private transition owns authorization, vehicle/booking locking, pickup timing and availability checks, overlap checks, status timestamps/history, vehicle status updates, audit writes, idempotency behavior, and return JSON. It returns the actual pickup and return timestamps. Return and cancellation call it first; geofence assignment state changes happen only after it succeeds. Cancellation closes ready or active assignments and records `cancelled_at` and `cancelled_by`, while retaining the saved boundary and original `assigned_by`/`assigned_at`.
- **Booking/vehicle integrity:** The migration adds a unique index on existing `(booking_id, vehicle_id)` pairs and a composite assignment foreign key. It does not update booking rows. Existing `BOOKINGS.vehicle_id -> VEHICLE.vehicle_id` and primary-key constraints are checked before the index is added.
- **Boundary authority:** Browser assignment submits only a candidate UUID. The server-side administrative-boundary service validates canonical provider geometry and registers it through a service-role-only RPC; staff assignment can only consume an unexpired candidate created for that staff profile. The snapshot is immutable after assignment. Existing automated validator tests reject altered client geometry and validate Polygon/MultiPolygon topology, coordinate ranges, closed rings, holes, area, and overlap.
- **Geometry engine:** The reviewed staging inventory does not verify PostGIS availability, so the migration does not call PostGIS. Geometry validation is performed by the server using Turf `@turf/boolean-valid` plus explicit coordinate, closure, ring, hole, and multipolygon checks.
- **Events:** Legacy `GEOFENCE_EVENTS.geofence_id` stays non-null and retains its foreign key to `GEOFENCE`. Booking events use an additive booking event table with a composite reference to assignment, booking, and vehicle, plus an idempotency key. Delayed telemetry is accepted after return only when its `occurred_at` falls within that assignment’s saved active interval. Event, pickup, and return operations acquire locks in vehicle → booking → assignment order; return closes the interval after the transition succeeds. This serializes concurrent return/event writes while preserving in-window delayed events.
- **GPS readiness:** The geofence switch and GPS worker readiness are separate values. Enabling requires a fresh ready worker heartbeat; status reports `enabled` separately from `gps_monitoring_operational`, which becomes false when the heartbeat is missing, not ready, or older than 90 seconds. The booking UI refreshes this status every 30 seconds. A worker heartbeat does not prove per-vehicle GPS freshness, and the active-booking UI says so. This repository has no configured production GPS provider/worker loop; until one sends ready heartbeats and observations, GPS monitoring remains unavailable and the switch cannot be enabled.

## Preflight scope

The SQL preflight checks required Supabase roles, referenced base tables and column types, including `AUDIT_LOGS`, `VEHICLE`, `BOOKINGS`, `USERS`, `BOOKING_STATUS_HISTORY`, and legacy geofence tables. It checks the booking primary key, booking-to-vehicle foreign key, legacy `GEOFENCE_EVENTS.geofence_id` nullability/foreign key, exact public RPC signatures, return types, SQL wrapper bodies, security-definer mode, grants, and the transition helper’s required authorization/lock/history/audit/timestamp contract. It rejects unexpected public lifecycle overloads. The dry-run also fingerprints the private transition definition before and after.

The live catalog was not queried by this workspace session. The supplied schema-only source capture, owner confirmation, and function fingerprints are owner-verified staging evidence. The catalog export must still verify the exact current helper and wrapper definitions, hash method, return types, owners, settings, ACLs, constraints, grants, and the full lifecycle catalog before preflight acceptance. The previously reported transition MD5 is stale for the current materially different definition. The source `private.gfleet_core_role()` has been captured but is missing from the active version-controlled migration baseline.

## Disposable database rollback dry-run

The runner refuses the configured operational staging and production project refs. It also requires a separate disposable-test environment marker, the disposable project ref twice (parameter plus typed confirmation), an exact host match, and a database identity row created by the disposable database owner. It probes that identity before sending the migration body. Do not point it at the existing staging project, a production project, a production-linked branch, or a database with real G-FLEET data.

Create a new, empty disposable Supabase project and run this one-time identity marker setup in that database as its owner, substituting the actual disposable project ref:

```sql
CREATE TABLE public.gfleet_dry_run_identity (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton IS TRUE),
  project_ref text NOT NULL UNIQUE,
  environment text NOT NULL CHECK (environment = 'disposable-test'),
  purpose text NOT NULL CHECK (purpose = 'gfleet-booking-geofence-dry-run'),
  is_disposable boolean NOT NULL CHECK (is_disposable IS TRUE)
);
INSERT INTO public.gfleet_dry_run_identity(project_ref,environment,purpose,is_disposable)
VALUES ('<disposable-project-ref>','disposable-test','gfleet-booking-geofence-dry-run',true);
```

In PowerShell, enter the disposable project ref twice. Put the database password in the current user's PostgreSQL password file (`%APPDATA%\postgresql\pgpass.conf`) rather than in shell history or the URL. Its entry format is `db.<ref>.supabase.co:5432:postgres:<db-user>:<password>`; escape `:` and `\` in a password as PostgreSQL's password-file format requires. Use the exact database username shown by the disposable project's connection settings. The runner uses `psql -w`, restores the prior PostgreSQL environment variables, and never prints the URL or raw `psql` output. It supports a URL password if one is already managed securely, but the password file is preferred.

```powershell
$ref = Read-Host 'Enter the new disposable project reference'
$confirmRef = Read-Host 'Re-enter the disposable project reference to confirm'
$env:GFLEET_ENV = 'disposable-test'
$env:GFLEET_DISPOSABLE_PROJECT_REF = $ref
$env:GFLEET_DISPOSABLE_DATABASE_URL = 'postgresql://<db-user>@db.<disposable-project-ref>.supabase.co:5432/postgres'
./tools/run-gfleet-booking-geofence-dry-run.ps1 `
  -DisposableProjectRef $ref `
  -ConfirmDisposableProjectRef $confirmRef
```

The runner accepts only the `postgres` database on the matching direct Supabase database host. It confirms `current_database()` and the identity row before migration execution. It strips exactly one top-level `BEGIN;` and final `COMMIT;`, rejects other transaction control and `psql` meta-commands, then uses its own `BEGIN`, a 5-second lock timeout, and a 180-second statement timeout. `ON_ERROR_STOP` is on. On success the SQL fingerprints legacy table columns, constraints, indexes (excluding only the expected new composite index), policies, triggers, booking rows, legacy geofence rows, and the transition helper; it verifies the switch remains false and explicitly rolls back. On SQL failure, `psql` exits while the transaction is open; PostgreSQL rolls back an open transaction when that session disconnects. The failure message reports only the phase, exit code, error count, and SQLSTATE values, never raw server output.

Run the offline runner checks with `powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/test-gfleet-booking-geofence-dry-run.ps1`. They use a fake `psql` shim to cover success, SQL/preflight failure, connection failure, wrong identity/URL, unsafe transaction statements, secret suppression, and cleanup; they do not connect to a database. The migration and SQL database tests have not been run.

## Automated database regression suite

`supabase/tests/gfleet_booking_geofence_integration.sql` exercises disabled pickup/return, admin-only activation, required assignment before enabled pickup, authenticated staff versus customer access, delayed event persistence with booking/vehicle identity, and cancellation history/attribution. For this isolated test only, it creates synthetic GPS readiness after the disposable identity marker passes, then resets readiness at teardown. `tools/run-gfleet-booking-geofence-integration.ps1` must be used: it confirms the project ref against the explicitly approved direct or Session Pooler URL tuple, verifies the database identity and fixtures before starting, enforces lock/statement timeouts, suppresses database output, and resets readiness plus the geofence switch in `finally`. This synthetic signal must never be reported as live Tracksolid monitoring. The suite uses separate autocommit statements so `transaction_timestamp()` remains realistic. It commits fixture changes; use a dedicated disposable database and destroy/recreate it afterward.

The runners support **direct** and **Session Pooler** connections. Both require endpoint approval in command parameters and matching environment variables, and independently validate that approved tuple against the connection URL. Direct must be exactly `db.<ref>.supabase.co:5432`, username `postgres`, database `postgres`. Session Pooler is currently pinned to the owner-verified tuple `aws-0-ap-northeast-1.pooler.supabase.com:5432`, username `postgres.<ref>`, database `postgres`. Both require SSL. Staging and production refs are rejected before connection. A matching project ref in the parameter and confirmation parameter, `GFLEET_DISPOSABLE_PROJECT_REF`, and the database identity row is mandatory.

For the owner-verified disposable project, this PowerShell setup selects Session Pooler. Keep the password out of the URL and shell history; add it to `%APPDATA%\postgresql\pgpass.conf` using the verified host, port, database, and username. The runners call `psql -w`, suppress database output, verify `public.gfleet_dry_run_identity` before any persistent write, restore PostgreSQL environment variables, and leave the feature switch and synthetic readiness off on completion/failure.

The password file entry format is `aws-0-ap-northeast-1.pooler.supabase.com:5432:postgres:postgres.nizsdtcedfzxkbllipzl:<disposable-db-password>`; substitute the secret locally and do not paste or commit the completed line. The connection URL intentionally contains no password or query string; the runner sets `PGSSLMODE=require` itself.

```powershell
$ref = 'nizsdtcedfzxkbllipzl'
$confirmRef = Read-Host "Type disposable project ref $ref to confirm"
$endpointHost = 'aws-0-ap-northeast-1.pooler.supabase.com'
$endpointUser = "postgres.$ref"
$env:GFLEET_ENV = 'disposable-test'
$env:GFLEET_DISPOSABLE_PROJECT_REF = $ref
$env:GFLEET_DISPOSABLE_CONNECTION_METHOD = 'session-pooler'
$env:GFLEET_DISPOSABLE_APPROVED_HOST = $endpointHost
$env:GFLEET_DISPOSABLE_APPROVED_PORT = '5432'
$env:GFLEET_DISPOSABLE_APPROVED_USERNAME = $endpointUser
$env:GFLEET_DISPOSABLE_APPROVED_DATABASE = 'postgres'
$env:GFLEET_DISPOSABLE_DATABASE_URL = "postgresql://${endpointUser}@${endpointHost}:5432/postgres"
```

Use the same explicit endpoint arguments for each runner:

```powershell
$endpointArgs = @{
  DisposableProjectRef = $ref
  ConfirmDisposableProjectRef = $confirmRef
  ConnectionMethod = 'session-pooler'
  ApprovedHost = $endpointHost
  ApprovedPort = 5432
  ApprovedUsername = $endpointUser
  ApprovedDatabase = 'postgres'
}
```

Prepare **fresh** disposable fixtures through the existing staff booking/API flows; do not reuse the earlier completed/cancelled bookings. Integration requires four distinct `Approved` bookings on four distinct `Available` vehicles: three whose Manila-local current time is within `[start_date,end_date)`, and one future-start booking with `end_date > start_date` for the expected early-pickup rejection. There must be no other `Active` bookings. Set the booking engine on and both geofence settings off before running. Obtain `GFLEET_TEST_VERIFIED_CANDIDATE_ID` by authenticated boundary search through API instance A using the same `GFLEET_TEST_STAFF_PROFILE_ID`; verify it remains unexpired and staff-owned at consumption. Supply fresh staff/admin/customer Auth UUIDs and profile ID as well as the four booking UUIDs. The runner checks the fixture contract before starting. Example secure prompts:

```powershell
$env:GFLEET_TEST_STAFF_AUTH_UID = Read-Host 'Staff auth UUID'
$env:GFLEET_TEST_STAFF_PROFILE_ID = Read-Host 'Staff profile UUID'
$env:GFLEET_TEST_VERIFIED_CANDIDATE_ID = Read-Host 'Unexpired candidate UUID registered by this staff profile'
$env:GFLEET_TEST_ADMIN_AUTH_UID = Read-Host 'Admin auth UUID'
$env:GFLEET_TEST_CUSTOMER_AUTH_UID = Read-Host 'Customer auth UUID'
$env:GFLEET_TEST_DISABLED_BOOKING_ID = Read-Host 'Fresh current-window booking UUID for disabled pickup/return'
$env:GFLEET_TEST_ENABLED_BOOKING_ID = Read-Host 'Fresh current-window booking UUID for enabled pickup/return'
$env:GFLEET_TEST_EARLY_PICKUP_BOOKING_ID = Read-Host 'Fresh future-start booking UUID for early-pickup rejection'
$env:GFLEET_TEST_CANCEL_BOOKING_ID = Read-Host 'Fresh current-window booking UUID for cancellation'
./tools/run-gfleet-booking-geofence-integration.ps1 @endpointArgs
```

The concurrency runner requires another fresh current-window `Approved` booking on an `Available` vehicle, two different unexpired candidate IDs registered by authenticated boundary search for the same staff profile, the admin and staff Auth UUIDs, and the same approved endpoint tuple:

```powershell
$concurrencyArgs = $endpointArgs.Clone()
$concurrencyArgs.BookingId = Read-Host 'Fresh current-window Approved booking UUID on an Available vehicle'
$concurrencyArgs.StaffAuthUid = $env:GFLEET_TEST_STAFF_AUTH_UID
$concurrencyArgs.StaffProfileId = $env:GFLEET_TEST_STAFF_PROFILE_ID
$concurrencyArgs.AdminAuthUid = $env:GFLEET_TEST_ADMIN_AUTH_UID
$concurrencyArgs.CandidateAId = Read-Host 'First unexpired candidate UUID for this staff profile'
$concurrencyArgs.CandidateBId = Read-Host 'Second distinct unexpired candidate UUID for this staff profile'
./tools/run-gfleet-booking-geofence-concurrency.ps1 @concurrencyArgs
```

These database tests commit booking transitions and assignment/event history. Run them only on the verified disposable project, preferably with a fresh disposable copy, and destroy/recreate it afterward. The fixture assertions are deliberately strict and must not be weakened to accommodate stale or mismatched records. Do not execute either runner until all fixture values have been prepared and reviewed.

The direct endpoint option remains available by setting `ConnectionMethod='direct'`, approvals to host `db.<ref>.supabase.co`, port `5432`, username `postgres`, and database `postgres` in both parameters and matching approval environment variables. The URL must contain that exact tuple and `sslmode=require`. The verified Session Pooler route above is the currently reachable option.

```powershell
$ref = $env:GFLEET_DISPOSABLE_PROJECT_REF
$confirmRef = Read-Host "Type disposable project ref $ref to confirm"
./tools/run-gfleet-booking-geofence-integration.ps1 `
  -DisposableProjectRef $ref `
  -ConfirmDisposableProjectRef $confirmRef
```

The credentials/URL are read from environment variables and must not be pasted into a shell history or shared logs. The SQL itself also requires the database identity marker. Synthetic readiness is allowed only after both checks pass and is reset to false on success/failure.

`tools/run-gfleet-booking-geofence-concurrency.ps1` is disposable-only. It requires a double-confirmed project ref, a matching explicitly approved direct or Session Pooler endpoint tuple and identity marker, initially disabled geofencing/readiness, two unexpired candidates registered for the same staff profile, a current-window Approved booking on an Available vehicle, and no Active bookings. After those checks it creates a synthetic ready heartbeat only in the disposable database, enables the feature, starts two independent authenticated PostgreSQL sessions racing to assign the candidate IDs, then races an in-window event against return. It checks lock timeouts, confirms one current plus one retained replaced assignment and one persisted event, turns the switch off and resets the synthetic heartbeat even on failure, and cleans up local files and PostgreSQL environment variables. It commits fixture changes, so use a fresh disposable database and destroy/recreate it afterward. The Node HTTP test `database-verified candidate IDs remain assignable across API instances` separately verifies that API instance B can submit the candidate UUID registered by API instance A.

Node regression tests cover administrative geometry validation, candidate tampering, worker transport/readiness, the HTTP status projection, and migration contract assertions. These and UI tests can run locally without database access. The SQL integration and concurrent database suites require `psql`, a confirmed disposable project URL/identity marker, and fixture environment values. No staging or production database was contacted, no settings were changed, and no migration was run.
