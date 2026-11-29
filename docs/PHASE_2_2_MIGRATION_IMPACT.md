# G-FLEET Phase 2.2 — Migration Impact Assessment

**Status:** impact assessment only. No migration SQL has been generated, run, or applied. Do not treat this document as deployment authorization.

## Current evidence

The repository contains [202611090001_users_auth_uuid_link.sql](../supabase/migrations/202611090001_users_auth_uuid_link.sql), [202611090002_reviewed_rls_role_policies.sql](../supabase/migrations/202611090002_reviewed_rls_role_policies.sql), and [202611090003_core_read_rls.sql](../supabase/migrations/202611090003_core_read_rls.sql). The Phase 2.1 audit finds these are identity/RLS proposals and selected access definitions, not full DDL for `BOOKINGS`, `VEHICLE`, `USERS`, `BOOKING_STATUS_HISTORY`, `AUDIT_LOGS`, or `NOTIFICATIONS`. Prior documentation says their live state is unverified. The current directory listing confirms no booking workflow migration exists.

**Live database facts independently verified in this task: none.** No authorized catalog output was available and no SQL was run. The lists below are user-supplied schema facts or repository evidence; they do not certify production schema or migration state.

### Known fields and values (not complete DDL)

- Supplied `BOOKINGS`: `booking_id`, `customer_id`, `vehicle_id`, `start_date`, `end_date`, `total_amount`, `booking_status`, `created_at`; statuses `Pending`, `Approved`, `Active`, `Completed`, `Cancelled`.
- Supplied `VEHICLE`: includes `vehicle_id`, `rental_rate_per_day`, `status`, `is_active` and descriptive fields. Types/status domain and keys are not confirmed from live catalog.
- Supplied `USERS`: includes `user_id`, `auth_user_id`, `role`, `is_active` and profile fields; roles `admin`, `staff`, `customer`. The Auth UUID migration proposes a nullable unique link/FK but does not prove it was deployed.
- `BOOKING_STATUS_HISTORY`, `AUDIT_LOGS`, and `NOTIFICATIONS` are table names only in repository evidence; their columns, constraints, ownership semantics, triggers, RLS, and grants are unknown.

## No migration SQL until this preflight is available

An authorized owner must provide read-only catalog results for:

1. Exact columns, SQL type/enum type, nullability, default, generated/identity properties, and collations as relevant.
2. Primary/foreign/check/unique/exclusion constraints (including validated state) and inbound references.
3. All indexes and definitions; existing overlapping Approved/Active data; duplicates of any proposed idempotency key.
4. Triggers and called function definitions; function owners, `SECURITY DEFINER`, `search_path`, `row_security`, and grants.
5. Current enum values and ordering for booking, user role, and relevant vehicle/status types.
6. `relrowsecurity`/`relforcerowsecurity`, complete `pg_policies`, table/column/function grants for `PUBLIC`, `anon`, `authenticated`, service roles, and role inheritance.
7. Auth UUID linkage existence, unique/FK status, actual link coverage, and whether identity/RLS migrations are recorded/applied.
8. Existing row counts and minimal conflict/duplicate aggregates needed for preflight, without exporting unnecessary personal data.

The Phase 2.1 audit provides read-only catalog query examples in [PHASE_2_1_BOOKING_AUDIT.md](./PHASE_2_1_BOOKING_AUDIT.md). No live catalog result was accessible during this design turn, and no query was executed.

## Potential additive schema impact, conditional on catalog results

| Candidate change | Why it may be required | Preflight / risks | Recommendation |
| --- | --- | --- | --- |
| Booking interval exclusion constraint | Enforce no overlapping Approved/Active bookings for one vehicle despite concurrent approvals/writers. | Must confirm vehicle key operator class, date/timestamp types, status enum predicate, GiST support/extension availability, and no existing conflicting rows. Existing overlaps need owner-approved remediation. Index/constraint build can lock or fail on production data. | Preferred integrity guard if compatible. Define `[)` interval and partial predicate only after approval. No SQL now. |
| Narrow RPC functions and grants | Atomic create/transition plus no arbitrary client booking writes. | Need owner model, caller-JWT/Auth claim behavior, RLS recursion/bypass analysis, exact table fields, `EXECUTE` grants, and behavior with forced RLS. SECURITY DEFINER elevates privileges and must have a fixed safe path and explicit authorization. | Likely needed if Supabase PostgREST remains the API path. Revoke PUBLIC/anon execute; grant only authenticated. Never grant table-wide writes. |
| Remove/reconcile direct booking writes | Ensure no direct PostgREST update can bypass transitions, pricing, history, or overlap checks. | Inspect actual table/column grants and existing policies; do not assume repository proposals were applied. Revokes can break unknown clients. | Keep direct client INSERT/UPDATE/DELETE unavailable. Only the narrowly scoped RPC should mutate. Preserve current SELECT path. |
| History/audit support columns or trigger | Record transition actor, timestamp, old/new state, reason; preserve atomic trace. | Table definitions and existing triggers are unknown. Avoid duplicate history writes if trigger already records them. `AUDIT_LOGS` may have global retention/ownership rules. | Reuse verified existing schema. If insufficient, propose a separate additive migration only after a focused design review. Do not create a table by default. |
| Booking idempotency storage | Make network retries return the original booking instead of creating duplicates. | Inspect `BOOKINGS` and related tables for an existing request token; decide key scope/retention and request fingerprint. Unique constraints must support concurrent retries. | Prefer existing facility; otherwise consider nullable `idempotency_key` on BOOKINGS with partial uniqueness scoped by `customer_id`, if it fits verified schema. Adding a new idempotency table is fallback only if column design is unsuitable. |
| Pricing snapshot field(s) | Protect quoted total/rate from later vehicle-rate changes if business rule requires a reproducible quote. | `BOOKINGS` currently only has documented `total_amount`; no unit rate/currency/tax snapshot is verified. Need accounting rule. | Do not add fields until product approves snapshot semantics. Do not recompute old bookings from current vehicle rate. |
| Approval/pickup/return metadata | Requirements call for actor/time and may require condition/odometer details. | No such columns are verified in BOOKINGS or history. Approval actor/time may belong in status-history, not the booking row. | Prefer verified history record. If absent, design additive fields/table only after inspecting existing audit/history schema; never fabricate values. |
| Notification/outbox write | Notify customer/staff after state change. | NOTIFICATIONS columns, ownership, delivery mechanism, triggers, RLS, and client dependencies unknown. An external delivery cannot be made atomic with PostgreSQL without an outbox/retry design. | Defer notification writes until schema and delivery system are verified. Booking transaction must not claim delivery that did not occur. |

No table, column, enum, key, grant, or policy change is confirmed necessary before catalog review. The only established fact is that current repository migration proposals have no booking mutation path and no booking write permission in their defined core read policy.

## Concurrency impact recommendation

1. **Preferred:** partial PostgreSQL exclusion constraint on vehicle equality and half-open range overlap for `booking_status IN ('Approved','Active')`, backed by a transactional RPC that locks vehicle then booking, validates state/role, checks availability for a clear response, and records history/audit atomically. Constraint violation `23P01` maps to sanitized `409 BOOKING_UNAVAILABLE`.
2. **If exclusion cannot fit actual types or extension policy:** transaction-scoped `SELECT ... FOR UPDATE` on the vehicle row, followed by locked booking state and overlap query, with every mutation restricted to the same RPC. Advisory lock only if no stable vehicle row exists.
3. Availability GET is advisory; it is never the enforcement point. Pending overlaps are allowed by the provisional rule. Approval is the state transition that reserves the interval.

This assessment does not certify which option fits the live database. The actual date type, vehicle key type/operator support, extension availability, table ownership, existing data, and direct-writer inventory are prerequisites.

## Rollback and operational implications

- Keep any future migration additive and split schema/function/grant work if that makes review and rollback clearer. Do not alter primary keys, booking references, or enum values; do not drop existing policies without individual review.
- Before adding the exclusion constraint, preflight and resolve existing overlapping Approved/Active records. Constraint addition can fail or require significant locking/index work; rehearse against a production-like copy and schedule a reviewed window.
- New RPCs require an owner/grant model and safe function ownership review. Rolling back route code while leaving a nullable idempotency column is usually safer than dropping a column after data is written. Function privilege revocation must not disrupt existing Phase 1 GET reads.
- Preserve a pre-change snapshot of RLS, grants, constraints, indexes, triggers, and function definitions. Verify exact post-deployment catalog and run direct caller-JWT checks.
- Existing React/Flutter/Realtime consumers may rely on grants on support tables; inspect them before changing RLS. This repository does not include Flutter.

## Migration-readiness checklist

- [ ] Client approves provisional timezone/date/price/cancellation/role rules.
- [ ] Authorized catalog inventory and current migration state are saved and reviewed.
- [ ] Auth UUID mapping is verified; no account or booking IDs will be rewritten.
- [ ] Existing overlap/duplicate preflight and remediation plan is approved.
- [ ] History/audit storage and trigger behavior are known; no duplicate events.
- [ ] Idempotency key scope/retention and field/table option are decided.
- [ ] RPC owner, `SECURITY DEFINER` decision, fixed search path, RLS behavior, and execute grants are reviewed.
- [ ] Narrow RLS/grant delta is reviewed against all existing client consumers.
- [ ] Disposable database tests prove concurrency, rollback, RLS, direct table-write denial, and stable conflict mapping.
- [ ] Staging rehearsal, backup, rollout window, and rollback procedure are approved.

**Current assessment:** migration readiness **BLOCKED** on live catalog and client decisions. No executable migration SQL should be authored from the evidence currently in the repository.
