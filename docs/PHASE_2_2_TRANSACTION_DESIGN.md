# G-FLEET Phase 2.2 — Transactional Booking Design

**Status:** implementation-ready design proposal conditioned on live catalog verification and client approval of [PHASE_2_2_BOOKING_RULES.md](./PHASE_2_2_BOOKING_RULES.md). No SQL is supplied or executed. No endpoint or mutation is implemented.

## Evidence boundary

### Verified repository facts

- [server.js](../server.js) currently permits GET only, verifies Supabase bearer tokens via Auth, resolves active profiles through `USERS.auth_user_id`, obtains role from the profile, and forwards the caller JWT plus anon/publishable key to PostgREST.
- Customer `GET /api/bookings` is filtered by linked profile `user_id` as `customer_id`. Existing response fields are `booking_id, customer_id, vehicle_id, start_date, end_date, total_amount, booking_status, created_at`.
- No transaction, RPC client helper, booking mutation, conflict check, or idempotency mechanism exists. The SQL migration files are proposals and do not provide full support-table DDL or prove deployment.
- Phase 1 RLS proposal content grants booking reads but no direct booking writes. Live grants/policies and whether these migrations were applied are unverified.

### Database facts not verified

**Live database facts independently verified in this task: none.** The remaining database details are supplied schema descriptions or static migration contents. No catalog query or SQL was run.

Live types and catalog evidence are unavailable for the booking columns, vehicle date/rate/status representation, history/audit fields, keys, overlap constraints, indexes, triggers, RLS, and function privileges. In particular, it is not verified whether `start_date`/`end_date` are `date`, `timestamp`, or `timestamptz`, whether `vehicle_id` has a GiST equality operator class, or whether status is a PostgreSQL enum. Do not encode assumptions into DDL.

## Recommended transaction boundary

Expose narrow PostgreSQL RPC commands through PostgREST, called using the authenticated user's JWT. Each command is one database transaction. Use separate functions or a tightly allow-listed command dispatcher for:

1. create reservation (`Pending`),
2. approve (`Pending -> Approved`),
3. reject/cancel (`Pending|Approved -> Cancelled` as allowed),
4. pickup (`Approved -> Active`),
5. return (`Active -> Completed`),
6. availability read (advisory only).

The route performs token validation and user-friendly input validation, then calls the RPC. The RPC independently derives `auth.uid()`, resolves exactly one active linked profile and trusted role, validates ownership/permission and request fields, and performs all reads/writes in the same transaction. The RPC returns a fixed allow-listed booking projection or a non-sensitive domain error. A service-role key is not used.

PostgREST calls to separate tables/functions are separate transactions; do not implement “check availability, then insert/update” as two API requests. A browser availability result is advisory and may become stale immediately.

## Atomic create operation

Proposed sequence inside `create_booking`:

1. Require non-null `auth.uid()`; resolve one `USERS` row by `auth_user_id`, require `is_active IS TRUE` and role `customer`. Reject missing, duplicate, inactive, or wrong-role profiles. Use `USERS.user_id` as the booking `customer_id`; never accept it from the request.
2. Validate required `vehicle_id`, `start`, and `end` against types confirmed from catalog. Reject unsupported fields such as customer ID, booking ID, status, total, approval actor, or audit actor. Parse timezone explicitly according to the approved request convention; reject ambiguous local timestamps.
3. Require `end > start`, minimum one billable day, approved maximum/lead-time limits, and `[start,end)` semantics. Calculate billable days as `ceil(duration / one approved day unit)`, with minimum one. For SQL dates this is whole local calendar days; for instants, normalize to the approved Asia/Manila convention before calculating elapsed duration. Do not mix these interpretations.
4. Read and validate the vehicle under a consistent lock or stable database snapshot: exists, active, and in an approved reservable state. Read `rental_rate_per_day` from the database. Compute total using the approved currency/rounding/rate snapshot rules. Do not accept a client total.
5. Insert booking with database-assigned key, derived customer ID, vehicle ID, dates, computed total, `Pending`, and database timestamp/defaults only after verified column semantics. Since Pending is nonblocking, overlapping Pending requests may be accepted under the proposed rules.
6. Insert initial `Pending` status history and any mandatory audit record in the same transaction, using actor identity derived from `auth.uid()`. Do not assume the history/audit columns; if no verified fields/triggers support this, implementation blocks until an additive schema decision is approved.
7. Return the committed booking projection. Any failure in required history/audit persistence rolls back the booking insert.

### Retry/idempotency

Require a bounded `Idempotency-Key` for POST create (for example a client-generated opaque UUID). Durable idempotency requires a database uniqueness boundary scoped to the customer. First inspect whether an equivalent key already exists. If none exists, likely additive option is a nullable key on `BOOKINGS` plus a unique partial index over `(customer_id, idempotency_key)`; do not create it until the actual schema and retention rules are reviewed. On a retry with the same key and same normalized vehicle/interval, return the original booking and original computed price. Reuse of the key for different inputs returns `409 IDEMPOTENCY_KEY_REUSED`. Concurrent identical requests serialize on the unique constraint; translate the uniqueness race to replay of the winner. Never trust a client-supplied booking ID.

If the client does not send the key, the safest design is to reject create rather than claim exactly-once safety. HTTP retries after a successful commit but lost response otherwise can create duplicate Pending bookings. The required key policy and retention duration remain client decisions.

## Approval and availability concurrency

Only `Approved` and `Active` block intervals; Pending does not. The approval operation is the moment a pending request acquires a blocking slot. Concurrent approval is the primary race, and create can race with approval only for reads/reporting because new rows remain Pending.

### Preferred: exclusion constraint plus row locks

After catalog confirmation, prefer a database exclusion constraint over `(vehicle_id equality, interval overlap)` with a partial predicate limited to `Approved` and `Active`, using `[start,end)` ranges. This is the strongest final integrity guard: PostgreSQL checks concurrent transactions atomically, even if an application path forgets a precheck. A suitable `GiST` equality operator class and range expression must match the real `vehicle_id` and date/time types. For UUID equality this commonly needs `btree_gist`; whether the extension is available/approved is unverified. An expression such as `daterange(start_date,end_date,'[)')` is valid only when the actual columns and domain are dates; timestamp columns require a compatible timestamp range and explicit timezone policy.

The exclusion constraint cannot replace authorization, vehicle eligibility checks, state validation, audit writes, or predictable conflict handling. Before adding it, detect all existing overlapping Approved/Active rows, define a manual remediation plan, check required extension privileges, and estimate index build/lock impact. Do not create it if existing records violate it.

Approval transaction sequence:

1. Resolve and validate an active staff/admin identity from `auth.uid()` inside the function.
2. Read the booking's `vehicle_id` to identify the lock domain; lock the vehicle row `FOR UPDATE` (or the documented transaction-scoped advisory lock fallback). Then lock the booking row `FOR UPDATE`. Re-read/revalidate current vehicle and booking state under lock. All write functions use the same lock order: vehicle, then booking. If the vehicle association can ever change, verify it still matches after both locks.
3. Require current state `Pending`. Check vehicle eligibility and search for a different Approved/Active booking with overlapping `[start,end)` interval. Exclude this booking ID. The precheck provides a business response, while the exclusion constraint is the integrity backstop.
4. Update only `booking_status` to Approved and any verified approval metadata field(s); actor UUID and timestamp are derived in the database. If there is no booking metadata column, record actor/time in verified status-history/audit columns in the same transaction. Do not add client-supplied approval metadata.
5. Insert the status history (Pending -> Approved), plus required audit record, in the same transaction.
6. If exclusion constraint SQLSTATE `23P01` fires, roll back the attempted update and return a sanitized `BOOKING_UNAVAILABLE` domain error mapped by API to `409`. Do not expose constraint names, SQL text, conflicting booking IDs, or another customer's data.
7. Commit and return the current booking projection.

Same vehicle bookings lock on the same vehicle row, serializing approval checks. The exclusion constraint still protects against accidental alternate writers and races beyond the lock convention. A unique/constraint error maps to the same predictable `409` regardless of which concurrent request wins.

### Fallback when exclusion is incompatible

If date/vehicle types, extension policy, existing data, or the required partial predicate make an exclusion constraint unsuitable, use one transaction-scoped vehicle-row lock (`SELECT ... FOR UPDATE`) before checking overlaps and changing any booking into a blocking state. Use an advisory transaction lock only if no stable row can be locked; derive its key from a collision-safe representation of the vehicle ID and document hash collision behavior. Every code path and operational writer must acquire the same lock. Keep direct table updates unavailable to clients. This is weaker than a declarative exclusion constraint because any writer that skips the lock can violate the invariant; integration tests and grant review must prove every writer uses the RPC.

**Recommendation under present evidence:** target exclusion constraint plus locks when actual types/extensions/data permit; the live schema is unavailable, so it is not possible to certify that this is compatible today. Do not generate executable DDL until catalog results exist. If incompatible, use the row-lock RPC fallback and record why.

## Other state transitions

Every command locks the relevant vehicle row first when it affects availability, then the booking row, checks the locked current state, verifies the database role/ownership, applies one explicit transition, records history/audit atomically, and returns a sanitized result. No arbitrary status field update exists.

| Command | Transition | Permissions | Atomic work |
| --- | --- | --- | --- |
| approve | Pending -> Approved | staff/admin | availability lock and conflict check; set state; record derived actor/time in verified history/metadata; history and audit |
| reject | Pending -> Cancelled | staff/admin | require approved reason; set state; persist rejection reason in verified history/audit; history and audit |
| customer cancel | Pending -> Cancelled | owning customer only | enforce `auth.uid()` -> `USERS.user_id` -> booking customer ownership; set state; history; audit if required |
| staff/admin cancel | Pending or Approved -> Cancelled | staff/admin | enforce action permission and cancellation policy; set state; persist optional approved reason; history/audit |
| pickup | Approved -> Active | staff/admin | lock/check vehicle and booking; record actor/time only in verified fields; history/audit |
| return | Active -> Completed | staff/admin | lock/check booking; store verified return facts; history/audit |

Requests against a different state return `409 INVALID_TRANSITION`; unauthorized identity/role returns `403`; an absent or non-owned customer booking returns `404` or another policy-approved non-disclosing response. Repeated command requests are not silently applied to a terminal/changed state. `Completed` and `Cancelled` cannot transition further.

## SECURITY DEFINER, RLS, and grants

The simplest safe transaction path may require a narrowly scoped `SECURITY DEFINER` RPC because ordinary callers must not have arbitrary booking INSERT/UPDATE. If used:

- Use a dedicated trusted, non-login database owner role with only the rights needed by the function; verify ownership and RLS behavior before deployment. Never use an application service-role key as a substitute.
- Set `search_path` to an empty/fixed safe path and schema-qualify every table, helper, and non-`pg_catalog` function. Avoid dynamic SQL and caller-controlled object names.
- Explicitly derive `auth.uid()` from the request JWT within the function. Do not accept a profile ID or role as authorization input. Re-check active profile and exact allowed role at the transaction boundary.
- Revoke `EXECUTE` from `PUBLIC` and `anon`, grant only to `authenticated`, and grant no client direct `INSERT`, `UPDATE`, or `DELETE` on bookings/history/audit. Keep existing Phase 1 `SELECT` grants/policies as currently approved.
- Validate function parameters strictly, own only the listed columns and transitions, and write minimal audit information from trusted identity/time. Use fixed return types/projection; do not expose `SETOF` arbitrary rows.
- Carefully decide whether the function should bypass RLS as owner. If its owner bypasses RLS, all security is explicit within function code and must be covered by direct caller-JWT integration tests. If invoker/forced RLS is used, verify row policies allow only the function's intended updates without granting broad writes. Avoid recursive role lookup; existing helper functions and ownership must be reviewed.
- Do not add broad permissive policies. Do not alter Phase 1 authentication or read policies without a catalog-based reason and a separate review.

The API still validates Auth first and forwards caller JWT to RPC. API role checks are defense in depth; the RPC is authoritative for write authorization. Existing GET reads, response fields, role checks, and RLS must remain compatible.

## Acceptance tests

### Unit/API mocks

- Missing, invalid, expired token; active linked customer/staff/admin; inactive, unlinked, duplicate link; changed Auth email still resolves by immutable Auth UUID.
- Customer cannot set `customer_id`, `total_amount`, status, staff actor, or another protected field; extra body fields are rejected or safely ignored per the final contract.
- Invalid/missing vehicle and dates, malformed timezone, end <= start, under-one-day duration, invalid eligibility, server-derived price, status is Pending.
- Same idempotency key/same request replays the first booking; same key/different request conflicts; no duplicate history on replay.
- Transition matrix tests every permitted and forbidden edge, every role, own-vs-other customer, and sanitized `409` conflict.
- No raw SQL/PostgREST detail leaks; history/audit failure means no partial booking/transition result.
- Existing Phase 1 read tests remain green; no service-role secret enters API/browser code.

### Database/integration

- Against disposable PostgreSQL/Supabase with actual extensions/types: simultaneous overlapping approvals yield exactly one Approved and one `409`; non-overlap and adjacent half-open intervals both succeed; Pending overlaps do not block; Active and Approved block; cancellation/completion release future interval according to the rule.
- Concurrent same-key create produces one row/history event; same key with different body conflicts.
- Simultaneous transition requests cannot both apply; stale or wrong-state action returns `409`.
- Direct caller-JWT RPC execution enforces linked identity/role; direct PostgREST table write is denied; customer A cannot create/cancel for customer B; customer cannot approve/pickup/return; inactive/unlinked account denied.
- Constraint conflict mapping is tested with actual `23P01`; history/audit failure rolls back booking and status update.
- Live account tests are run only with authorized dedicated accounts and do not expose tokens or unrelated customer data. Mock tests are not evidence of live RLS correctness.

## Readiness gates

Implementation must wait for: authorized live catalog results; resolved business questions; overlap preflight; idempotency decision; status history/audit field confirmation; RLS/grant reconciliation; disposable-database concurrency tests. No migration or endpoint is ready for production while any of these remain unknown.
