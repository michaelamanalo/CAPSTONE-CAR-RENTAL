# G-FLEET Phase 2.3 — Staging Database Baseline Package

**Status: BLOCKED — no complete baseline SQL can be safely generated from the repository evidence available.** No database was contacted, no SQL was executed, no migration was applied, and no application feature switch was changed. Database readiness is not established.

> **Superseding staging update:** The project owner has since reported that the designated staging database already contains the expected 14 application tables, matching columns and enums, validated constraints/indexes, triggers, extensions, and read policies. Those counts have not been independently re-queried in this session, but they supersede this document's earlier assumption that a baseline restore may be needed. The remaining sections are historical baseline-planning context; do not follow instructions here to recreate the schema, repeat production catalog extraction, or report a missing baseline as the current blocker. Run the read-only staging preflight and reconcile only the booking-engine migration state.

## What the repository establishes

The repository identifies the 14 expected uppercase public tables and contains incremental migrations for Auth UUID linkage, Phase 1 read RLS, and the Phase 2.3 booking engine. It does not contain the original `CREATE TABLE` chain or a schema-only dump that fully defines all 14 tables. The reviewed RLS proposal is explicitly not a deployable baseline. The booking migration assumes the base objects already exist.

The migration source files are [202611090001_users_auth_uuid_link.sql](../supabase/migrations/202611090001_users_auth_uuid_link.sql), [202611090002_reviewed_rls_role_policies.sql](../supabase/migrations/202611090002_reviewed_rls_role_policies.sql), [202611090003_core_read_rls.sql](../supabase/migrations/202611090003_core_read_rls.sql), [202611110001_booking_transaction_engine.sql](../supabase/migrations/202611110001_booking_transaction_engine.sql), and [PHASE_2_3_REVIEW_ONLY_booking_engine.sql](../supabase/migrations/PHASE_2_3_REVIEW_ONLY_booking_engine.sql). None creates the full 14-table schema from an empty database.

The current repository includes the read-only inventory query [phase_2_3_baseline_catalog.sql](../supabase/tests/phase_2_3_baseline_catalog.sql) and read-only assertion query [phase_2_3_baseline_assertions.sql](../supabase/tests/phase_2_3_baseline_assertions.sql). Run the inventory on the owner-designated source in a read-only session and on staging; run assertions on staging only after an approved baseline is applied. Assertions report structural facts, not live authentication, RLS behavior, or booking behavior.

## Verified facts and limits

| Item | Evidence available here | Limit |
| --- | --- | --- |
| Table names | Phase 1/2 docs and migration object references name 14 quoted-uppercase tables | Not proof that staging currently has them or that all columns are known |
| Auth mapping | Existing identity migration adds nullable `USERS.auth_user_id`, unique partial index, FK to `auth.users(id)`; Phase 1 helper uses `auth.uid()` and active linked profile | Whether staging has applied the migration is unverified |
| Booking ownership | Supplied/live findings and later booking migration use `BOOKINGS.customer_id` against `USERS.user_id` | Complete original constraints/data are not independently inspected in this task |
| Enum labels | Owner-supplied verified values: booking `Pending, Approved, Active, Completed, Cancelled`; role `admin, staff, customer`; vehicle status `Available, Rented, Maintainance` | Recheck labels and ordering in staging with the catalog query before applying dependent SQL |
| Key booking columns | Owner-provided facts include UUID keys, `start_date`/`end_date` timestamp without time zone, `created_at` required without default, and integer vehicle daily rate | Does not establish all 14 table column definitions, defaults, FKs, indexes, or triggers |
| RLS/grants/helpers | Repository has selected Phase 1 RLS migration and booking migration checks | Not a complete per-table policy/grant baseline; actual staging catalog state is unknown |
| Migration state | Repository has filename versions; SQL Editor guidance notes history needs reconciliation | Actual staging `schema_migrations` state is unknown |

The result is insufficient for executable DDL. The baseline must not guess definitions for `TELEMETRY_LOGS`, `GEOFENCE`, `EMERGENCY_ALERTS`, `FLEET_ALERTS`, `NOTIFICATIONS`, `MESSAGES`, `BOOKING_STATUS_HISTORY`, `VEHICLE_ACTIVITY_LOGS`, `GEOFENCE_EVENTS`, or `GEOFENCE_VEHICLES`, nor fill gaps in `USERS`, `VEHICLE`, `BOOKINGS`, and `AUDIT_LOGS`.

## Required read-only evidence

1. In Supabase Dashboard, verify the selected project ref before each run. Use the owner-designated production/source project only for read-only catalog extraction; use staging for the second extraction. Do not change production.
2. In SQL Editor, open a new query, paste the complete contents of [phase_2_3_baseline_catalog.sql](../supabase/tests/phase_2_3_baseline_catalog.sql), and run it without adding statements. The file contains catalog-only `SELECT`s; it does not select application rows, credentials, Auth records, or sequence state.
3. Save/export every result grid in order with the query number, project ref, and extraction timestamp. Keep the query text alongside the results. Function definitions and policy predicates are schema metadata; share them only with authorized reviewers. Do not include API keys, tokens, customer data, or Auth data.
4. Obtain the original complete migration chain or a reviewed schema-only dump from the database owner. If production is the source, have the owner produce it without data and review for data statements, unsafe owner-specific grants, and secrets. This task has not connected to production.
5. Compare source and staging catalog packages. The query covers the expected 14 tables and discovers extra public relations, public constraints/indexes/triggers/policies/ACLs, public/private and referenced types/routines, sequences, schema/default grants, extensions, and the CLI ledger relation. The output is an inventory, not executable DDL.
6. Prepare a reproducible staging baseline only from the complete authoritative DDL/history plus reviewed catalog evidence. SQL Editor cannot turn result grids into a lossless schema dump. Do not initialize staging from reconstructed guesses; the required source definitions are currently missing.
7. After a reviewed baseline has been applied to staging in a separate approved operation, run [phase_2_3_baseline_assertions.sql](../supabase/tests/phase_2_3_baseline_assertions.sql), then rerun the catalog inventory and resolve every mismatch. The repository-presence check is not a database check.

These queries are read-only and select catalog metadata only. Function definitions and policy predicates can reveal implementation details; share sanitized outputs with authorized reviewers. They do not select customer or booking records.

## Migration order after a reviewed baseline exists

1. **Baseline first:** apply the owner-approved, versioned schema creation chain for the 14 public tables, exact enums, constraints, indexes, triggers, RLS/policies, privileges, helper functions, and required schemas/extensions. This file does not yet exist; stop until it has been prepared and independently reviewed.
2. **Auth UUID link:** apply [202611090001_users_auth_uuid_link.sql](../supabase/migrations/202611090001_users_auth_uuid_link.sql) only if the baseline does not already create the nullable `auth_user_id`, FK, and unique partial index. It preserves `USERS.user_id` and does not auto-link profiles.
3. **Core Phase 1 read RLS:** review staging's actual policies and grants. Apply [202611090003_core_read_rls.sql](../supabase/migrations/202611090003_core_read_rls.sql) only if the baseline does not already provide the reviewed equivalent and its preconditions pass. Do not replay against existing policies blindly.
4. **Do not apply** [202611090002_reviewed_rls_role_policies.sql](../supabase/migrations/202611090002_reviewed_rls_role_policies.sql) (review proposal) or [PHASE_2_3_REVIEW_ONLY_booking_engine.sql](../supabase/migrations/PHASE_2_3_REVIEW_ONLY_booking_engine.sql) (review-only package).
5. Re-run catalog inventory and preflight. Verify Auth linkage structure, exact enum labels, Phase 1 grants/predicates, role helper, extension/opclass, and absence of incompatible object names.
6. Only after all prerequisites and business-rule approval, stage the versioned [202611110001_booking_transaction_engine.sql](../supabase/migrations/202611110001_booking_transaction_engine.sql) as a separate later change. This task does not authorize or apply it.

### SQL Editor and migration history

SQL Editor execution does not automatically make a file part of the repository's migration history. Before applying any SQL, record the staging project ref, reviewed SQL filename and SHA-256, operator, timestamp, and result. Inspect the staging migration ledger using the catalog query. Do not fabricate ledger rows or assume a filename means applied. Have the database owner reconcile SQL Editor-applied changes with the Supabase CLI history before any later `supabase db push`; use the reviewed migration workflow for subsequent changes. Stop if the ledger is absent, unexpected, or already records a conflicting version.

### Current manual stop point

Run only the read-only inventory query on the owner-confirmed source and staging projects, and save the result grids as described above. Do not paste or execute a baseline migration: no verified complete baseline exists here. Once the database owner supplies the complete source DDL/history, prepare a staging-specific migration, review it for production data and secrets, record its SHA-256, and have the owner apply it in staging in a separately approved operation. This preparation stops before SQL execution or migration application.

## Synthetic staging fixtures and test accounts

Do not copy production customer data. After the baseline is agreed, create dedicated synthetic Auth accounts in staging for:

- one active `admin`, one active `staff`, customer A, and customer B;
- one inactive linked profile;
- one Auth account with no linked `USERS` profile.

Create/link profiles only through an owner-reviewed staging-only procedure. Preserve profile `user_id` values and set `auth_user_id` only after confirming the matching staging Auth account. Do not match users based on email, and do not reuse production auth UUIDs. Store credentials/tokens only in the ignored local staging environment or ephemeral process environment; never in SQL files, fixtures committed to Git, logs, or reports.

For booking tests, create one synthetic active vehicle with a known nonnegative daily rental rate and availability state supported by the verified enum. Use generated staging-only UUIDs and obviously synthetic values. Prepare two non-overlapping periods and two overlapping periods to test adjacency and race conflicts. Start with no customer/booking fixtures if a complete baseline is not yet applied. The exact INSERT statements are intentionally withheld: column requirements, defaults, triggers, and constraints for several fixture tables are not fully established. The Phase 2.3 API harness creates durable booking rows and is not a baseline test; run it only after a separate explicit staging test approval, with both booking switches intentionally managed for that test and returned to false. In this task both switches remain untouched and disabled.

## Remaining blockers and readiness

- Complete authoritative definitions for all 14 tables and supporting schema objects.
- Staging catalog inventory and migration-ledger state.
- Reviewed, reproducible baseline SQL generated from that evidence.
- Staging application and successful read-only structural assertions.
- A synthetic account/vehicle fixture process compatible with the exact staging schema.
- Separate approval and staging execution for the booking migration and mutation tests.

**Readiness: FAIL / BLOCKED.** No complete baseline migration is supplied, applied, or verified. Staging database readiness and Phase 2.3 booking readiness remain unproven. The local application switch is `false`; the database switch was not queried and may not exist before baseline setup. Keep it disabled and verify that state before any later booking migration or test.
