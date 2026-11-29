# G-FLEET Phase 2.3 — Booking Migration Review Runbook

**Status:** implementation prepared; staging execution remains blocked. No SQL was executed in this session. The versioned migration is not approved for production and business rules remain provisional. See [PHASE_2_3_IMPLEMENTATION_REPORT.md](./PHASE_2_3_IMPLEMENTATION_REPORT.md) for actual code and test results.

> **2026-11-29 update:** The owner reports that the existing staging database is already structurally populated (14 application tables, expected column counts/enums, constraints, indexes, triggers, policies, and extensions). This inventory is not independently queried. Do not restore or recreate the schema and do not repeat production extraction. Current blockers are staging API DNS and PostgreSQL pooler startup; see [PHASE_2_3_DEBUG_REPORT.md](./PHASE_2_3_DEBUG_REPORT.md).

The executable candidate is [202611110001_booking_transaction_engine.sql](../supabase/migrations/202611110001_booking_transaction_engine.sql). It contains catalog and data guards, but those guards do not replace staging review. It aborts when the extension namespace/opclass, enum labels, required tables, or existing intervals do not match. `BOOKING_ENGINE_ENABLED` remains false by default.

## Readiness decision

**Migration readiness: BLOCKED.** The owner has supplied substantial live findings, but the following inputs still block executable DDL/RPC definitions:

- Recheck enum and helper catalog details in the disposable staging target against the owner-supplied facts; do not infer live catalog state from this prompt.
- Verify the extension namespace/opclass and staging install privilege. The migration deliberately aborts if `btree_gist` exists outside `extensions` or UUID GiST support is missing.
- Snapshot live grants, policies, RLS flags, trigger definitions, ownership, and defaults; review consumers outside this repository before applying the direct-write revocations on `USERS` and `VEHICLE`.
- Obtain product approval for provisional pricing, currency, timezone, vehicle eligibility, cancellation, and staff-scope rules.
- Run concurrent overlap/adjacency tests and verify history/audit atomicity with dedicated staging identities.

The owner-supplied values and repository facts are separately listed in [PHASE_2_3_MIGRATION_PREFLIGHT.md](./PHASE_2_3_MIGRATION_PREFLIGHT.md). The versioned SQL now implements the mutation DDL, but application remains blocked pending the staging checks above.

## Application order after blockers are resolved

### 0. Review-only inspection

1. Have the database owner run the read-only queries in `PHASE_2_3_MIGRATION_PREFLIGHT.md` using an authorized SQL Editor session.
2. Compare exact enum labels, FK definitions, unique indexes, extension namespace/opclass, helper function, grants, RLS predicates, owner/force-RLS state, triggers, and existing schema migration history with the owner-supplied findings.
3. Save a pre-change snapshot of constraints, indexes, table/column/function grants, policies, triggers, functions, table owners, extension inventory, and migration ledger. Do not export credentials or unnecessary customer PII.
4. Run data-only interval/overlap/identity checks. Owner already reports zero invalid intervals and zero blocking overlaps; independently repeat immediately before DDL. If nonzero, stop and request a reviewed remediation plan. Do not rewrite production records in this package.

### 1. Existing staging verification

1. Verify the selected Dashboard project ref and connection details. Use the already populated staging schema; do not restore/recreate it. Only use a separate disposable clone if an approved rehearsal specifically requires one.
2. Confirm `btree_gist` install rights. If missing, owner chooses approved schema and installs/approves extension in a separately controlled step. If extension is already present, verify its namespace and exact `gist_uuid_ops` opclass through catalogs. The migration must schema-qualify the opclass or deliberately set a safe search path; do not rely on a developer session's search path.
3. Rehearse idempotency column/index, exclusion constraint, and RPC DDL in a transaction on staging. Verify no existing overlapping Approved/Active rows and no name collisions. Ensure extension creation side effects are understood; extension DDL may have privilege/transaction restrictions in some hosted environments.
4. Reconcile current grants narrowly. Preserve authenticated Phase 1 SELECT. Remove anon read/write and direct client writes only as reviewed in [PHASE_2_3_SECURITY_REVIEW.md](./PHASE_2_3_SECURITY_REVIEW.md). Do not apply the blanket revokes from migration 003.
5. Create RPCs with controlled owner, empty/fixed safe search path, full object qualification, reviewed RLS interaction, exact input/output types, and execute grants only to `authenticated`. Verify direct table writes stay denied.
6. Run all staging acceptance tests below, capture result sets/logs with tokens and customer PII excluded, and request security/database-owner sign-off.

### 2. Production change preparation

1. Review the exact final diff and confirm no enum alterations, primary-key changes, booking data updates, broad policies, or service-role use.
2. Confirm backup/restore point, change window, expected lock duration, extension approval, app release compatibility, monitored rollback owner, and support contacts.
3. Ensure the app/server release does not call new RPCs until migration and grants are verified. Existing Phase 1 GET routes remain available and unchanged.
4. Apply only the approved SQL in the Supabase migration workflow, not the review-only file as-is. Run statements with fail-fast behavior and record migration hash/version.

### 3. Post-apply verification

- Re-query exact constraint definition and `convalidated`; confirm range uses `tsrange(start_date,end_date,'[)')`, vehicle equality, and partial Approved/Active predicate.
- Confirm idempotency column nullable, unique index valid/ready and partial, no historical key values created by migration.
- Confirm all seven public RPC signatures, ownership, `SECURITY DEFINER`, fixed `search_path`, `row_security` setting, and `EXECUTE` grants to authenticated only; no PUBLIC/anon execution.
- Confirm direct `INSERT`/`UPDATE` is unavailable to anon/authenticated for bookings/history/audit/notifications; confirm authenticated Phase 1 SELECT still works under existing policies.
- Confirm no RLS was disabled, no broad policy was added, no user or booking IDs changed, no values/enums were modified, and no audit identity key was explicitly inserted.
- Run API and direct PostgREST/RPC tests with dedicated authorized admin, staff, customer A/B, inactive, and unlinked accounts; never print access tokens.
- Refresh PostgREST schema cache only if the approved deployment procedure requires it, then recheck RPC discovery.

## Staging acceptance tests

### Schema and migration

- A clean staging database with matching enum labels passes preflight. Any missing enum label, helper function mismatch, extension/opclass mismatch, existing object name collision, or invalid interval aborts before mutation.
- `tsrange` exclusion permits adjacent half-open intervals and rejects true overlaps only when both rows are Approved/Active; Pending overlaps remain permitted.
- Existing B-tree index remains present; existing FK/unique indexes and identifiers remain unchanged.
- `btree_gist` setup is tested in the approved extension schema with schema-qualified UUID opclass. If not installable, fallback lock strategy is approved instead; no unsafe search-path workaround.

### Create/idempotency/pricing

- Create requires active linked customer role and persists profile `user_id`, never Auth UUID, into `customer_id`.
- `created_at` is always set from transaction time interpreted as Asia/Manila local wall time; client timestamp is ignored/rejected.
- Valid interval and minimum/partial-day rounding yield the approved integer billable-day count and `rental_rate_per_day * billable_days`, with no client-supplied total accepted. Currency/scale must have prior approval.
- Vehicle must satisfy approved `is_active` and status conditions; `NULL is_active` fails closed unless owner decides otherwise.
- Initial history row is written with `previous_status NULL`, `new_status Pending`, `changed_by` profile ID, optional reason null; audit event omits `audit_id`, uses actor profile ID, JSONB old/new values and entity ID text.
- Two simultaneous same-key/same-input requests create one booking/history event and replay same booking; same key/different input returns `409`; different keys can create overlapping Pending records.
- Failure in history or required audit insert rolls back the booking insert.

### Approval, transitions, concurrency

- Two concurrent overlapping Pending approvals for the same vehicle yield one `Approved` and one sanitized `409 BOOKING_UNAVAILABLE` (`23P01` or lock-precheck conflict); no two Approved/Active overlaps can commit.
- Nonoverlapping and adjacent `[start,end)` approvals both succeed; Pending overlap never blocks. Existing Active/Approved blocks.
- Lock order is vehicle then booking for approval/cancel/pickup/return, preventing inconsistent lock ordering. Concurrent duplicate transition has one winner; the other receives `409 INVALID_TRANSITION`.
- Approval writes `approved_by` as `USERS.user_id`, `approved_at` from DB timestamptz, status history and audit atomically. Reject writes `Cancelled` and reason to `rejection_reason` plus history/audit. Cancel writes `cancellation_reason` only when provided/approved. Pickup and return use `actual_pickup_at`/`actual_return_at` as DB timestamptz.
- Completed/Cancelled terminal; all unsupported transitions fail without data changes.
- Updated-at trigger remains active and updates `updated_at`; no duplicate status-history trigger exists or is added.

### Authorization and grants

- All six RPCs reject missing/null Auth identity, missing/duplicate/inactive link, wrong role, role spoof, body actor spoof, and invalid transition.
- Customer A creates/cancels only own Pending booking; cannot access customer B booking or any staff action. Staff/admin commands follow approved permissions.
- Direct PostgREST writes as anon/authenticated fail; intended RPC calls work as authenticated caller JWT. No service-role token is present in backend request path or logs.
- Existing Phase 1 authenticated SELECT of profiles permitted to role, vehicles, own/operational bookings, telemetry and alerts remains unchanged; anonymous reads fail.
- Raw constraint SQL, customer names, booking IDs from collisions, and tokens do not appear in API errors or logs.

## Rollback

Do not promise a fully reversible rollback after live writes begin. A safe rollback plan is:

1. Set the database-side feature switch false, disable the application feature flag/route use, and keep Phase 1 GET routes enabled.
2. Revoke only the newly granted RPC `EXECUTE` permissions from `authenticated` and retain pre-change SELECT grants/policies. If needed, `CREATE OR REPLACE` a reviewed safe-denial RPC before dropping functions; avoid dropping a function still referenced by PostgREST or clients.
3. Remove the exclusion constraint only through an approved owner operation if business operation requires restoring previous behavior; this re-enables overlap risk and must not be done while mutation clients remain active.
4. Do not drop `idempotency_key` or its index after keys have been written without preserving/reconciling retry history. Prefer leaving the nullable column/index in place during app rollback. If no data has ever been written and owner approves, a later migration may remove it.
5. Do not uninstall `btree_gist` if any other database object depends on it. Extension rollback is separate and owner-managed.
6. Restore grant/policy state from the reviewed pre-change snapshot, not a blanket grant or guessed inverse. Verify RLS and Phase 1 reads after rollback.

## Explicit non-actions

No SQL was run and no production rows were modified in this work. The current server now contains opt-in booking API routes, and the versioned migration candidate is [202611110001_booking_transaction_engine.sql](../supabase/migrations/202611110001_booking_transaction_engine.sql). The separate [PHASE_2_3_REVIEW_ONLY_booking_engine.sql](../supabase/migrations/PHASE_2_3_REVIEW_ONLY_booking_engine.sql) remains documentation/preflight material and is not executable implementation SQL.
