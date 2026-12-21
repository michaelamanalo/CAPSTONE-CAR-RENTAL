# G-FLEET Phase 2 migration reconciliation and deployment preparation

**Review date:** 2026-12-06 (Asia/Manila)  
**Disposition:** repository review prepared; no database connection, migration, setting change, deploy, commit, or push was performed. The booking-geofence SQL remains review-only and its switch defaults to `false`.

## Evidence and status labels

This report distinguishes three kinds of evidence:

- **Repository fact:** directly visible in the current checkout or Git history.
- **Owner-reported staging fact:** supplied in the task context, not independently queried here.
- **Unverified:** requires an owner-approved read-only staging catalog or migration-ledger review.

Repository migration files and staging deployment history are not interchangeable. The local `supabase/migrations` folder is not a reliable replay sequence for the manually installed booking objects until the staging ledger and object definitions are reconciled.

## New owner-verified operational staging evidence

- `private.gfleet_booking_actor()` — MD5 `70d689785723df475d3b08a4dc825a34`
- `private.gfleet_booking_write_audit(uuid,text,uuid,text,text)` — MD5 `c2c72e471811a81373cee5450976b4ff`
- `private.gfleet_vehicle_eligible(uuid,timestamp without time zone)` — MD5 `876cb209454680ef14382275887108b8`
- `private.gfleet_booking_staff_actor(boolean)` — MD5 `29f0f0c6ffbc29ea86de153415add3df`
- `private.gfleet_booking_transition(text,uuid,text)` — earlier inventory MD5 `81286deaccf9e5ba4ad6539d50a5d622`; not a valid current-source fingerprint after the newly captured body comparison
- `private.gfleet_core_role()` — MD5 `e975da85f7434ef417a2f0aa06ed5b0e`

The owner reports all six are owned by `postgres` and use `SECURITY DEFINER`. The user-supplied schema-only export restore copy was compared to current repository SQL using whitespace-normalized function bodies: `gfleet_booking_actor`, `gfleet_booking_write_audit`, and `gfleet_vehicle_eligible` match the tracked engine source; `gfleet_booking_staff_actor` matches the review-only staff proposal. The current `gfleet_booking_transition` is materially different from the tracked historical source: it rejects early pickup, checks vehicle availability and competing Active bookings, updates vehicle status at pickup/return, and returns actual pickup/return timestamps. The geofence migration preflight now requires these semantics plus its authorization/locking/history/audit markers, `SECURITY DEFINER`, `postgres` ownership, fixed empty search path, `row_security=off`, and no authenticated execute grant; it leaves the helper definition untouched. The complete current transition body and `gfleet_core_role()` source are preserved in [the owner-verified source capture](migration-preparation/GFLEET_OWNER_VERIFIED_LIVE_FUNCTION_SOURCE.md). The core-role source is absent from the active migration baseline and must be included in an approved adoption/baseline artifact before a reproducible deployment path is claimed. The earlier transition fingerprint is superseded; capture a fresh fingerprint and document whether it hashes `pg_get_functiondef` or `prosrc`. The read-only export emits both forms and full definitions.

The owner also verified `supabase_migrations.schema_migrations` is absent from operational staging. Do not create or manually populate it, and do not use migration repair to force parity. Supabase CLI deployment must remain blocked until a separately approved adoption/baseline method ensures the two active local migration files are not replayed over manually installed objects.

## SQL inventory and classification

| Artifact | Repository state | Deployment classification | Dependencies and handling |
|---|---|---|---|
| `supabase/migrations/202611090001_users_auth_uuid_link.sql` | Tracked migration | Phase 1 identity-link migration; staging deployment status is unverified here | Requires the existing `USERS` profile table and Auth schema. Check the staging ledger and `auth_user_id` constraint/index before replay consideration. |
| `docs/migration-preparation/legacy-rls-proposals/202611090002_reviewed_rls_role_policies.sql` | Current working tree has it outside the migration directory; Git reports the former migration path deleted | Historical/manual-review RLS proposal, not a replayable migration baseline | Depends on identity linkage and a full live RLS/policy/grant inventory. Existing edits/move are preserved. Backend static tests now read the archived copy. |
| `docs/migration-preparation/legacy-rls-proposals/202611090003_core_read_rls.sql` | Current working tree has it outside the migration directory; Git reports the former migration path deleted | Historical/manual-review RLS proposal; do not infer that it is deployed | Depends on the Phase 1 table inventory, identity helper and a live permissive-policy audit. Existing edits/move are preserved. Backend static tests now read the archived copy. |
| `supabase/migrations/202611110001_booking_transaction_engine.sql` | Tracked historical source | Its transition helper is an older snapshot and lacks current early-pickup, vehicle-status, and timestamp-return behavior. Do not replay it over staging or use it as a recovery definition. |
| `docs/migration-preparation/20261206000100_staff_booking_management_REVIEW_ONLY.sql` | Review-only proposal outside `supabase/migrations` | Staff RPCs are owner-reported installed in operational staging; the exact installed definitions and ledger entry are unverified | Depends on the booking engine and identity helper. Compare every RPC signature, body, owner, grants, and related table/index with a catalog export before establishing a baseline. |
| `docs/GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql` and its byte-identical preparation copy | Review-only proposal under `docs`; SHA-256 `FF0AB65473A15653D71C7004FE66212664C108E10BCCAE89E541037EB155F162` for both copies at this repository review | No operational staging migration is installed according to the supplied state. The reported disposable synthetic run was not repeated or independently checked in this workspace. | Depends on staff/identity helpers, the booking transaction RPC wrappers, `AUDIT_LOGS`, `VEHICLE`, booking constraints, and a trusted administrative-boundary registration service. Must remain off by default. The admin switch now blocks Active bookings on enable only so recovery can disable during an Active booking. The live helper contract preflight is static-tested against the owner-captured current source. |
| `docs/GFLEET_PHASE_B3_STAGING_MIGRATION.sql` | Documentation-only staging proposal | Review-only; the status doc says it has not been run | Separate telemetry/alerts/notifications/outbox work. Do not combine it with booking-geofence rollout. |
| `docs/PHASE_2_3_REVIEW_ONLY_booking_engine.sql` | Documentation-only, executable content is read-only preflight | Historical proposal; not an executable replacement for the tracked booking transaction migration | Keep as review evidence. It explicitly blocks unresolved extension, RLS, pricing, and function-security decisions. |

Other SQL artifacts were reviewed by role and header: `docs/BOOKING_MANAGEMENT_STAFF_RPC_PROPOSAL.sql` is byte-identical to the staff review proposal above; `docs/GFLEET_GEOFENCE_STAGING_CATALOG.sql`, `docs/GFLEET_PHASE_B3_PREFLIGHT.sql`, `docs/GFLEET_PHASE_B3_POSTFLIGHT.sql`, `supabase/tests/phase_2_3_baseline_catalog.sql`, `supabase/tests/phase_2_3_baseline_assertions.sql`, and `supabase/tests/phase_2_3_staging_catalog.sql` are read-only inventory/assertion scripts. `supabase/tests/gfleet_booking_geofence_integration.sql` is a committing disposable-only integration test, not a migration; its `.backup` copy is archival only. The 090002/090003 archived files are historical RLS proposals. No SQL in `docs/` or `supabase/tests/` should be loaded as a deployment migration.

The former RLS paths are intentionally absent from the active migration directory in the current working tree. This task did not restore them, delete their archived copies, or change other in-progress SOS/messaging work.

The root Supabase migration directory currently contains only `202611090001_users_auth_uuid_link.sql` and `202611110001_booking_transaction_engine.sql`. The archived RLS proposals, staff proposal, geofence proposal, and Phase B3 proposal are under `docs/`, not the CLI migration directory. A repository static test now checks this path boundary; no Supabase CLI command was run. See [the final deployment-readiness report](GFLEET_PHASE_2_DEPLOYMENT_READINESS.md), [the single read-only staging catalog export](migration-preparation/GFLEET_PHASE_2_STAGING_READ_ONLY_CATALOG_EXPORT.sql), [the schema comparison procedure](migration-preparation/GFLEET_PHASE_2_SCHEMA_COMPARISON.md), and [the wrapper recovery procedure](migration-preparation/GFLEET_BOOKING_GEOFENCE_WRAPPER_RECOVERY.md).

## Reproducible baseline procedure

Do not manufacture a baseline by renaming files or replaying proposal SQL. Before any deployment can be reproducible:

1. An authorized staging owner captures a read-only migration-ledger export and catalog definitions for the identity/RLS helpers, booking engine, staff RPCs, constraints, indexes, triggers, function owners, grants, RLS flags, and policies. Include `BOOKINGS`, `VEHICLE`, `USERS`, `AUDIT_LOGS`, `BOOKING_STATUS_HISTORY`, `GEOFENCE`, and `GEOFENCE_EVENTS`.
2. Compare the catalog output with the tracked identity and booking-engine files and the archived RLS/staff proposals. Record which objects were created manually, which migration versions the remote ledger records, and any body/hash differences. The transaction helper must match its approved live definition and remain unchanged by geofence work.
3. Save the owner-approved sanitized catalog/ledger snapshot with a timestamp, project-ref label, and SHA-256 manifest in the migration-preparation review packet. Exclude credentials and customer data. Do not use `supabase migration repair` to force agreement.
4. Define a new forward-only migration baseline only after that comparison. Existing manually installed functionality is represented by reviewed adoption metadata and verification queries, not by replaying `CREATE OR REPLACE` proposals over staging. Keep the booking-geofence proposal separate and default-off.
5. On a separately approved disposable clone, verify the baseline and migration SQL using the hardened rollback dry-run. The live owner then reviews the exact staged catalog and SQL checksum before approving an operational staging migration window.

### Proposed dependency order (not deployment authorization)

1. Phase 1 Auth UUID linkage, if absent from the verified staging ledger and catalog.
2. Phase 1 RLS policies only after full live policy reconciliation; no blind replay of either historical RLS proposal.
3. Booking transaction engine only if the live helper and ledger prove it is absent. If present, record/adopt its exact verified live definition rather than rerunning it.
4. Staff Booking Management RPCs only if absent. The supplied state says these are already installed, so verify and baseline them rather than reapplying.
5. Booking-specific geofence migration after steps 1–4 are verified. This migration does not replace `private.gfleet_booking_transition`, retains the legacy geofence/event schema, and inserts `enabled=false`.
6. Phase B3 remains a separate project and migration sequence; its alert/notification/outbox dependencies must be reviewed independently.

No local ordering can determine whether the remote migration ledger contains manually installed functions. That is the principal baseline blocker.

## Booking-geofence SQL and application review

The proposal's preflight now checks the owner-captured current transition semantics, postgres ownership, `SECURITY DEFINER`, fixed search path, disabled row security, and the private helper's non-executable status for authenticated users. It still does not replace the helper. The checks include early pickup rejection, Available-only pickup, Active booking exclusion, vehicle Rented/Available updates, and actual timestamps in the returned booking JSON. These source-contract checks are statically tested against the captured helper body; they have not been run against a database function catalog. The reviewed migration remains default-off. Existing cancellation signature evidence (`uuid,text`, one default, SQL, security definer) continues to match the migration identity.

Booking events have a separate assignment/booking/vehicle relationship, leaving `GEOFENCE_EVENTS.geofence_id` and existing records unchanged. The event RPC locks vehicle, booking, then assignment in the same order as lifecycle operations. An event received after return is accepted only when its original `occurred_at` is within `[activated_at, deactivated_at)`; an event concurrent with return serializes on those rows. The event RPC binds the persisted vehicle to the assignment and booking, not to a caller-provided vehicle ID.

Boundary search accepts only canonical administrative Polygon/MultiPolygon features after coordinate, ring-closure, topology, hole, area, and multipolygon validation. The browser submits only a candidate UUID. Candidate geometry is registered through a service-role-only RPC and assignment verifies candidate ownership and expiry in the database. An integration defect was corrected: a later API instance no longer needs to have searched/remembered the candidate locally before assigning it. The database candidate row is the shared authority; client geometry remains rejected.

GPS readiness remains a separate, expiring worker heartbeat and is not a vehicle GPS observation. The repository does not contain the authorized Tracksolid Open API contract/credentials or a production GPS worker. Therefore live monitoring is not operational here; no synthetic readiness or simulated telemetry should be presented as live. Keep the geofence switch false until a real authorized worker is integrated, sends an authenticated heartbeat, and produces vehicle-bound observations.

Geometry topology is validated server-side by Turf `@turf/boolean-valid` plus explicit structural checks. This review did not assume PostGIS availability. The migration requires a staging catalog check to prove required types, constraints, grants, policies, function bodies, and available database functions match its preflight. The preflight has not been run against staging.

### Application behavior

- Booking pickup remains available through the existing authorized RPC while the database geofence flag is false. When the flag is true, the pickup RPC requires a booking/vehicle-matched ready assignment in the same transaction.
- The staff assignment UI selects a provider-verified administrative boundary, shows the immutable saved snapshot and event history, and only permits assignment for Approved bookings.
- Active-booking UI text distinguishes a fresh worker heartbeat from vehicle GPS location/freshness. Missing/stale readiness is shown as unavailable.
- Assignment remains disabled unless both the Node feature/API configuration and booking engine status allow it; the database remains the final authority.

## Local verification performed

- Backend before repository fix: 129 passed, 2 failed. Both failures were `ENOENT` because tests still referenced the RLS files at their old migration paths. The files were preserved in their current archived location, and the test paths were corrected.
- Cross-instance candidate assignment regression: failed before the API fix with HTTP 400, then passed after the process-local candidate cache requirement was removed.
- React test suite: 85 passed across 19 suites. Existing React Router future-flag and async `act()` warnings were emitted; no test failed.
- Backend suite at the prior repository review: `npm.cmd run test:server` passed, 132/132. The current review rerun passed 136/136.
- Frontend suite: `npm.cmd test -- --watchAll=false --runInBand` passed, 85/85 across 19 suites. It emitted existing React Router future-flag and asynchronous `act()` warnings.
- Production build: `npm.cmd run build` completed successfully; Node emitted the existing `fs.F_OK` deprecation warning.
- Dry-run runner safety suite: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/test-gfleet-booking-geofence-dry-run.ps1` passed its offline success, SQL failure, connection failure, identity mismatch, URL mismatch, protected-project, transaction-control rejection, secret-suppression, and environment/temp-file cleanup scenarios. Its fake `psql` shim uses a disposable-shaped URL and makes no connection.
- SQL static contract tests are included in the 132 backend tests. Geometry tests cover coordinate ranges, ring closure, self-intersection, holes, area, and MultiPolygon validity. Database lifecycle/concurrency SQL was inspected but not executed.
- `git diff --check` completed with no whitespace errors (Git printed line-ending conversion warnings for existing CRLF-managed files). No database integration SQL, real `psql`, Supabase CLI migration command, migration, staging/production connection, or remote setting change was run.

## Staging deployment checklist (owner approval required)

1. **Do not use this report as deployment approval.** Confirm exact project ref and a maintenance/change window with the staging owner; production remains out of scope.
2. Capture the read-only staging catalog and migration ledger listed above. Confirm the source file hash, wrapper definitions/grants, helper body, constraints, `AUDIT_LOGS`, `VEHICLE`, existing booking records, and legacy geofence rows.
3. Reconcile the manual booking and staff RPC installs with the tracked repository migrations. Resolve any ledger/source drift before selecting a baseline.
4. Run the disposable-only rollback dry-run and SQL lifecycle/concurrency suites against a dedicated isolated disposable database with approved fixtures. Never run the committing integration/concurrency tests against operational staging.
5. Obtain owner/security review of exact SQL and boundary-provider configuration. Deploy the additive migration only after separate approval. Expected result: assignments/events available, no booking rows or legacy geofence records rewritten, helper unchanged, and `enabled=false`.
6. Verify post-deployment catalog, grants, RLS, assignment/event constraints, hashes of existing booking/legacy data and the transition helper, and the false feature switch using owner-reviewed read-only checks.
7. Do not activate. Activation requires a separate approval after the real GPS worker/provider is installed, verified, and fresh; drain or explicitly account for all Active bookings first. The database enable RPC currently rejects activation while any booking is Active.

### Rollback and recovery

- Before migration approval, stop: there is no remote state to roll back.
- After additive schema deployment but before activation, keep the switch false and leave the additive metadata in place while investigating; booking transitions continue through their existing engine.
- If the switch was explicitly activated in a later approved window, an authorized admin can turn it off through the geofence switch RPC. Confirm `enabled=false` and `gps_monitoring_operational=false` afterward. This is a behavior rollback, not a schema rollback.
- Do not drop assignment/event tables, candidate records, or snapshots as an automatic rollback. Export the audit/history and obtain a separately reviewed inverse migration before any destructive cleanup. Legacy `GEOFENCE` and `GEOFENCE_EVENTS` are not part of rollback.

## Remaining blockers and human approvals

- An owner-approved read-only staging catalog and migration-ledger snapshot are required to reconcile manual deployment history and prove the migration preflight matches live constraints/functions/grants.
- Tracksolid Open API/provider access, an authorized GPS worker, and end-to-end vehicle observation freshness are missing. Geofence enforcement may be prepared while disabled, but live monitoring and activation are blocked.
- Boundary provider operational approval, credentials/configuration, rate/caching policy, contact User-Agent, and canonical geometry availability for required administrative areas need owner approval.
- Staging security/product owner approval is required for the reviewed migration checksum and a staging deployment window. No database operation is authorized by this repository preparation.
