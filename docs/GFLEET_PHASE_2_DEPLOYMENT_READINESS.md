# G-FLEET Phase 2 booking-geofence deployment readiness

**Readiness: NOT READY FOR STAGING DEPLOYMENT OR ACTIVATION.**  
**Package state:** repository preparation only; owner review requested. No database connection or SQL execution occurred. The feature remains disabled by default.

## Owner-verified operational staging evidence

The staging owner has verified that the database contains exactly one cancellation function, `public.gfleet_booking_cancel(uuid,text)`, with arguments `p_booking_id uuid, p_reason text DEFAULT NULL::text`, one default argument, `SECURITY DEFINER`, and SQL language. This matches the function identity expected and replaced by the current review-only migration. The earlier cancellation-signature discrepancy is resolved; this is owner-provided staging evidence, not a direct catalog query performed by this repository review.

The owner evidence confirms the identity and listed attributes. Before deployment, the catalog export still needs to verify the exact wrapper body, return type, owner, `search_path`, `row_security`, execute ACL, and that no other public lifecycle overload or transition path can bypass pickup enforcement.

The staging owner also verified these supporting-function fingerprints and that each function is owned by `postgres` and uses `SECURITY DEFINER`:

| Staging function | Owner-reported MD5 | Repository source available for comparison |
|---|---|---|
| `private.gfleet_booking_actor()` | `70d689785723df475d3b08a4dc825a34` | Tracked booking engine migration: `202611110001_booking_transaction_engine.sql` |
| `private.gfleet_booking_write_audit(uuid,text,uuid,text,text)` | `c2c72e471811a81373cee5450976b4ff` | Tracked booking engine migration |
| `private.gfleet_vehicle_eligible(uuid,timestamp without time zone)` | `876cb209454680ef14382275887108b8` | Tracked booking engine migration |
| `private.gfleet_booking_staff_actor(boolean)` | `29f0f0c6ffbc29ea86de153415add3df` | Review-only staff proposal in `docs/migration-preparation/20261206000100_staff_booking_management_REVIEW_ONLY.sql`; not an active migration |
| `private.gfleet_booking_transition(text,uuid,text)` | Prior inventory: `81286deaccf9e5ba4ad6539d50a5d622`; do not treat as the current live fingerprint | Older tracked booking engine migration differs materially; current source is captured below |
| `private.gfleet_core_role()` | `e975da85f7434ef417a2f0aa06ed5b0e` | Owner-captured source is recorded in `GFLEET_OWNER_VERIFIED_LIVE_FUNCTION_SOURCE.md`; missing from the active migration baseline |

The captured source was compared with current repository SQL, not merely the historical hash list. Whitespace-normalized bodies for `gfleet_booking_actor`, `gfleet_booking_write_audit`, and `gfleet_vehicle_eligible` match the tracked booking migration; `gfleet_booking_staff_actor` matches the owner-captured source to the review-only staff proposal. The live transition body does not match the older tracked migration: it rejects early pickup, checks current vehicle availability and competing Active bookings, changes vehicle status on pickup/return, and returns actual pickup/return timestamps. The previous transition MD5 is not accepted as a current fingerprint; the latest function-definition digest and hash method must be captured from the owner export. The owner-provided `gfleet_core_role()` source is now preserved as evidence, but no active/versioned deployment migration defines this dependency.

The staging owner also confirmed `supabase_migrations.schema_migrations` is absent. Do not create that table manually or repair/populate it to make the local migration directory appear synchronized. Supabase CLI deployment is blocked until the owner approves a supported adoption/baseline strategy that prevents the existing identity and booking migrations from being replayed over manually installed objects.

This report is the deployment decision sheet. Supporting materials:

- [Read-only operational staging catalog export](migration-preparation/GFLEET_PHASE_2_STAGING_READ_ONLY_CATALOG_EXPORT.sql)
- [Three-way schema comparison procedure](migration-preparation/GFLEET_PHASE_2_SCHEMA_COMPARISON.md)
- [Lifecycle-wrapper recovery procedure](migration-preparation/GFLEET_BOOKING_GEOFENCE_WRAPPER_RECOVERY.md)
- [Owner-captured live helper source](migration-preparation/GFLEET_OWNER_VERIFIED_LIVE_FUNCTION_SOURCE.md)
- [Review-only booking-geofence SQL](GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql)
- [Migration reconciliation inventory](GFLEET_PHASE_2_MIGRATION_RECONCILIATION.md)
- [Compatibility and disposable test instructions](GFLEET_BOOKING_GEOFENCE_COMPATIBILITY.md)

## What is prepared

- A single catalog-only export targeted in its header to operational staging ref `aoeyobbowvqcqaspeskj`. It reads the migration ledger's version/name/time/hash/id metadata, schema types/defaults, relevant lifecycle/staff function source and ACLs, constraints, indexes, RLS flags/policies, table grants, triggers/trigger functions, and extension presence. It does not select application/customer rows.
- A documented staging/disposable/source comparison process and static regression test proving review-only RLS/staff/geofence SQL is outside the root Supabase migration directory.
- An exact wrapper recovery capture/recovery procedure. Actual original staging definitions are not embedded because no catalog output has been supplied; the owner must capture those before any deployment.
- The cancellation signature is resolved by the owner-verified staging evidence above. The remaining wrapper body, ownership, settings, ACL, return-type, and complete lifecycle overload checks still require the owner-run catalog export.
- Updated disposable SQL integration and concurrency test sources. They begin with geofencing disabled, use identity/URL guards, synthesize GPS readiness only inside disposable tests, then reset readiness and feature switch. Integration fixtures require three current-window Approved bookings and one future-start Approved booking, all on distinct Available vehicles, to test successful and rejected early pickup behavior. The concurrency fixture now explicitly requires an Approved booking within its scheduled rental window and an Available vehicle before pickup/return races. SQL integration/concurrency suites were not executed because no identity-verified disposable URL and fixture IDs were available in this session.
- A backend HTTP regression verifies a candidate registered in API instance A can be assigned through independently created API instance B using the shared persisted candidate store.
- The review-only migration switch RPC was corrected so Active bookings block enabling only; disabling remains available as a recovery action. The preflight now checks the owner-captured live transition semantics and security attributes without replacing the helper. Both root and preparation copies have SHA-256 `FF0AB65473A15653D71C7004FE66212664C108E10BCCAE89E541037EB155F162` at this review.

## Exact staging SQL checks required

An authorized staging owner should run the read-only export after visually confirming the Dashboard project ref. The SQL export prints the expected ref but cannot independently discover a Supabase project ref from every Postgres configuration; dashboard/connection-host confirmation remains mandatory.

Review these result sets against the disposable baseline and exact migration source:

1. **Ledger:** the staging owner reports `supabase_migrations.schema_migrations` is absent. Confirm absence with the read-only export; do not create or repair/populate the table. Explain manually installed objects and block Supabase CLI deployment until an approved baseline/adoption path prevents replay.
2. **Base columns and types:** verify `BOOKINGS`, `VEHICLE`, `USERS`, `AUDIT_LOGS`, `BOOKING_STATUS_HISTORY`, `GEOFENCE`, and `GEOFENCE_EVENTS`, including UUID, enum, JSONB, timestamp, and nullability assumptions used by the migration preflight.
3. **Booking keys:** confirm `BOOKINGS(booking_id)` is primary, `BOOKINGS.vehicle_id` has the expected validated FK to `VEHICLE(vehicle_id)`, and no unexpected booking/vehicle key or exclusion constraint conflicts with the proposed composite key.
4. **Legacy geofence event compatibility:** confirm `GEOFENCE_EVENTS.geofence_id` is UUID, `NOT NULL`, and has its FK to legacy `GEOFENCE`. Confirm legacy constraints, indexes, triggers, and records are not targeted by the source.
5. **Lifecycle definitions and overloads:** export exact `pg_get_functiondef` for `public.gfleet_booking_pickup(uuid)`, `public.gfleet_booking_return(uuid)`, the sole owner-verified `public.gfleet_booking_cancel(uuid,text)`, and `private.gfleet_booking_transition(text,uuid,text)`. Confirm all three public functions are thin SQL wrappers calling the helper with `pickup`, `return`, and `cancel`; verify the cancellation argument names/default (`p_reason text DEFAULT NULL::text`, one default), return types, SQL language, `SECURITY DEFINER`, owners, function settings, execute ACLs, and no other public transition route. Save original wrapper source, hash, owner, settings, and ACL before deployment.
6. **Transaction helper:** record exact helper source/hash/owner/settings/grants. Confirm its authorization, row locks, overlap checks, timestamps, history, audit writes, idempotency and JSON return behavior match the approved source. The migration must leave its hash unchanged.
7. **Staff/identity RPCs:** compare `gfleet_booking_actor`, `gfleet_booking_staff_actor`, `gfleet_booking_engine_status`, `gfleet_booking_customer_create`, `gfleet_booking_staff_list`, `gfleet_booking_staff_detail`, `gfleet_booking_customer_search`, and `gfleet_booking_create_staff` definitions, overloads, owners, settings, and ACLs with the owner-approved installed versions. Do not replay the staff proposal.
8. **Grants and RLS:** confirm expected API roles, helper execution grants, base table grants, RLS enabled/forced flags, and every policy predicate. Confirm private candidate/settings objects are inaccessible to API clients and no broad policy defeats those restrictions.
9. **Constraints/indexes/triggers:** compare migration preflight targets and ensure candidate/assignment/event expected names are unused. Verify schema owner assumptions, `AUDIT_LOGS` columns, assignment immutability trigger/function name availability, and existing indexes are valid.
10. **Extensions:** record `btree_gist` and PostGIS status/schema. No PostGIS function is used by the proposal; absence is not a reason to install it.
11. **Geofence and GPS readiness:** after deployment, verify the setting row is `enabled=false`. Activation remains blocked until an authorized GPS worker is present and its real heartbeat is fresh; a heartbeat does not prove per-vehicle freshness.
12. **Event semantics:** compare the new event relation's FK identity `(assignment_id,booking_id,vehicle_id)`, active-period bounds `[activated_at,deactivated_at)`, and lock order vehicle → booking → assignment against the source. Never change the legacy event FK to make booking events fit.

If any result differs, stop and revise the source/preflight before owner review. Do not infer deployed state from a filename or task handoff alone.

## Proposed sequence after owner review

1. Owner verifies the target staging project ref and runs the read-only catalog export. Export results are stored with no customer rows or secrets.
2. Compare current staging with the clean disposable baseline and migration source using the three-way procedure. Explain manually installed functions and migration-ledger drift. Compute the frozen SQL hash again.
3. Capture and independently verify the three original wrapper definitions/ACLs and the private helper hash. If originals are missing or recovery outputs cannot be preserved, stop.
4. On a disposable project only, run the hardened rollback dry-run. Then prepare fixtures and run the guarded SQL integration and concurrency suites. They create synthetic worker readiness only after disposable identity checks and reset it on success/failure. Obtain the candidate from API instance A; exercise the API cross-instance regression. Both tests leave the feature disabled. Destroy/recreate the disposable database after committed fixture changes.
5. Obtain explicit staging/security approval for the exact checksum and change window. Do not use `supabase db push` until the migration baseline/ledger reconciliation is approved; do not use `supabase migration repair`.
6. A staging owner applies an approved booking-geofence source only after the migration baseline path is resolved. Expected result: no booking rows changed, legacy geofence/event records unchanged, the live transition helper remains byte-for-byte unchanged, three reviewed wrappers updated, additive candidate/assignment/event schema created, and feature `enabled=false`.
7. Run the read-only export again. Compare pre/post schemas and hashes. Verify expected DDL, grants, RLS, triggers, event FKs, switch false, and preserved wrapper snapshots.
8. Do not activate during deployment. Activation is a separate change after provider/worker availability is demonstrated, all Active bookings are drained or addressed, a fresh real heartbeat exists, and per-vehicle observations are validated.

## Rollback

- If migration SQL fails inside its transaction, the session must exit and PostgreSQL rolls back the open transaction.
- Before feature activation, leave the additive schema intact and keep `enabled=false`; existing booking operations continue through the existing engine.
- If a later approved activation causes problems, turn the switch off through the authorized admin RPC. The reviewed migration now allows turning it off while bookings are Active.
- If the three wrapper changes themselves need recovery, follow the wrapper recovery procedure using the exact pre-deployment source/owner/ACL capture. Restore only the three wrappers; leave the private transaction helper and additive boundary/event history untouched.
- Do not drop booking assignments/events, candidate data, or legacy geofence objects as an automatic rollback. Schema removal requires a separate export and reviewed inverse migration.

## Remaining blockers

1. **Versioned baseline is incomplete.** The captured actor/audit/eligibility source bodies compare to the tracked engine migration; staff-actor compares to the review-only staff proposal. The current transition differs from the historical migration and the owner-captured `gfleet_core_role()` source is missing from the active migration baseline. An owner-approved reproducible baseline must preserve the live transition and include the reviewed core-role dependency without replaying the incompatible historical body.
2. **The migration ledger is absent.** Do not create or repair it manually. An approved baseline/adoption path is required before any Supabase CLI deployment, otherwise existing migrations may be replayed.
3. **The migration baseline contains an incompatible historical transition body.** Never replay `202611110001_booking_transaction_engine.sql` over staging or use it to restore `private.gfleet_booking_transition`. Reconcile the absent ledger and install/adopt a reviewed baseline that preserves the live source in the evidence capture. Wrapper grants/settings/constraints still require complete catalog comparison.
4. **GPS provider is unavailable.** Tracksolid Open API access and any live worker/vehicle observations remain absent. Synthetic readiness in disposable tests is not live Tracksolid integration; activation is blocked.
5. **Boundary provider approval is outstanding.** Confirm approved provider/endpoint, service credential handling, identifying User-Agent, rate/caching policy, and required administrative-area availability.
6. **Disposable database tests were not run.** The session has no identity-verified disposable URL/project confirmation or fixture IDs, and `psql` is not available. The updated fixtures now encode current timing and vehicle-status rules. Run integration and concurrency suites only after the disposable owner confirms identity and prepares isolated fixtures.
7. **Staging security/change approval is outstanding.** Approve the exact migration checksum, sequence, window, and wrapper recovery artifact before any staging execution.

The repository can now be reviewed by the staging/database owner. This package is not deployment authorization and does not claim staging readiness.

## Verification for this review

- `npm.cmd run test:server`: passed, 137 tests, 0 failures, including the updated live-transition source/preflight contract assertions.
- `npm.cmd test -- --watchAll=false --runInBand`: passed, 19 suites / 85 tests, 0 failures. Existing React Router and asynchronous `act()` warnings were emitted.
- `npm.cmd run build`: passed; optimized production build completed. Node emitted the existing `fs.F_OK` deprecation warning.
- `powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/test-gfleet-booking-geofence-dry-run.ps1`: passed its offline success, connection failure, identity mismatch, SQL failure, transaction-control rejection, protected-project denial, secret suppression, and environment restoration cases. No database connection was made.
- PowerShell parser: dry-run runner, integration runner, concurrency runner, and offline safety test parsed without errors.
- `git diff --check`: passed with line-ending conversion warnings only.
- Both review-only SQL copies have SHA-256 `FF0AB65473A15653D71C7004FE66212664C108E10BCCAE89E541037EB155F162`. The active `supabase/migrations` directory contains only `202611090001_users_auth_uuid_link.sql` and `202611110001_booking_transaction_engine.sql`.
- No psql, Supabase CLI, staging/production database connection, migration, or database integration/concurrency test was run. The catalog export has not yet been run by the staging owner.
- The current shell had no disposable database URL/ref or fixture environment variables, and `psql` was not available; no isolated database test was attempted. Synthetic readiness is now explicitly test-only and guarded by project confirmation plus the disposable identity marker.
