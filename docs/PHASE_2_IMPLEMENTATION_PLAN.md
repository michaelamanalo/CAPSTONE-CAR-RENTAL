# G-FLEET Phase 2 Booking Implementation Plan

**Status:** proposed, dependency ordered. This is a design plan only; no Phase 2 booking behavior or migration is implemented by this document. Phase 1 read-only behavior must remain available throughout implementation.

## Design principles

- Use the existing Auth UUID linkage as the durable identity bridge. `auth.uid()` identifies the caller; `USERS.user_id` remains the profile key referenced by bookings. Customer ownership always comes from the verified active profile, never request data.
- Keep the Supabase anon/publishable key plus caller JWT model. Enforce role and active-profile checks in the Node API and again at the database transaction boundary. Do not add service-role access to the web server for ordinary booking operations.
- Treat each state-changing command as one database transaction. Availability prechecks are advisory; the transaction must recheck and serialize conflicts.
- Preserve uppercase quoted table names, existing primary keys, existing booking references, and current enum values. Avoid new tables unless the catalog review proves existing history/audit/notification facilities cannot meet a required use case.
- No online payments or Tracksolid dependency. Do not begin implementation until schema and policy inventory plus unresolved business rules below are approved.

## Verified facts versus proposals

Repository facts and database unknowns are documented in [PHASE_2_1_BOOKING_AUDIT.md](./PHASE_2_1_BOOKING_AUDIT.md). In brief, `GET /api/bookings` and a read-only staff dashboard already exist; there are no booking mutation endpoints or transaction helpers. The repo includes overlapping review-only RLS migration proposals, not a complete schema dump. Live grants, RLS state, constraints, triggers, and whether those migrations are deployed must be confirmed by an authorized database owner before implementation.

Everything below is a design proposal subject to database catalog findings and product decisions. Example endpoint names and contracts are not current APIs.

## Dependency-ordered phases

### Phase A — Catalog and business-rule sign-off

- [ ] Run and archive the read-only catalog inventory from [PHASE_2_1_BOOKING_AUDIT.md](./PHASE_2_1_BOOKING_AUDIT.md) for `BOOKINGS`, `VEHICLE`, `USERS`, `BOOKING_STATUS_HISTORY`, `NOTIFICATIONS`, and `AUDIT_LOGS`.
- [ ] Confirm primary/foreign keys, exclusion/unique/check constraints, indexes, triggers, enum ownership/values, RLS policies, table/column/function grants, helper functions, and migration application state.
- [ ] Verify `BOOKINGS.customer_id -> USERS.user_id`, `vehicle_id -> VEHICLE.vehicle_id`, and linked `USERS.auth_user_id -> auth.users.id` in live catalog. Verify no profile/booking ID rewrite is required.
- [ ] Decide date types/timezone, whether end date is inclusive or exclusive, booking statuses that reserve a vehicle, customer cancellation cutoff, rejection representation, staff authority, pickup/return data, late-return handling, and rate/currency/fee/rounding rules.
- [ ] Review existing Flutter and Realtime consumers with their owner. This repository does not contain the Flutter client; the shared API contract must be approved before release.
- [ ] Reconcile the two overlapping RLS proposals against the live database. Do not apply either proposal as a shortcut.

**Exit gate:** approved schema inventory and rules decision record; no unknown live grants/policies that could bypass the planned transaction path.

### Phase B — Transaction/RPC and least-privilege database design

- [ ] Select one atomic mechanism after reviewing actual types and constraints: preferably a narrowly scoped PostgreSQL RPC for creation and each state transition, with transaction-local validation and row locking; alternatively a transaction-capable server database client only if it preserves caller identity/RLS without elevating privileges. Supabase PostgREST calls made separately are not a transaction.
- [ ] Prefer a database exclusion constraint on vehicle plus date range for the agreed blocking statuses if the schema supports it (for example a `daterange`/`tstzrange`, suitable GiST operator class, and a `btree_gist` dependency). Confirm status and range semantics first. If a suitable exclusion constraint cannot be used, lock the vehicle row or use a consistent transaction-scoped advisory lock before overlap check and write. Every booking writer/transition must use the same serialization rule.
- [ ] Ensure status transitions lock the booking row and the vehicle availability domain in a consistent lock order. Recheck current state under lock; return conflict for stale/competing actions.
- [ ] Create only additive, reviewable migrations after preflight checks establish expected tables, columns, types, constraints, and helper/function names. Include explicit grants/revokes, fixed `search_path` for any `SECURITY DEFINER` function, restricted `EXECUTE`, and checks that caller Auth UUID maps to one active profile/role. Keep existing IDs and enum values.
- [ ] Apply no migration automatically. Deploy only after review, backup/change plan, approved test database rehearsal, and explicit production change procedure.
- [ ] Decide whether existing history/audit triggers already record transitions. If not, write the required history/audit event in the same transaction as the booking mutation. Reuse existing tables only after verifying their definitions. Add no notification write until ownership/columns and delivery approach are known.
- [ ] Design retry/idempotency behavior for mobile/network retries. Prefer an existing unique request/reference field if catalog shows one; otherwise decide whether to add a narrowly scoped idempotency field/table or document conflict-and-retry behavior. Never create a second booking merely because the client timed out after commit.

**Candidate future migration:** `supabase/migrations/<timestamp>_booking_workflow.sql`. This is a filename placeholder, not a file created in this audit. It may be split into constraints/RPC and RLS grants if reviewability requires it. Do not draft executable SQL until Phase A closes.

### Phase C — API implementation, preserving read paths

Files expected to change:

- [server.js](../server.js): bounded JSON body parsing, strict schema validation, command routes, transition authorization, request correlation, safe domain error mapping. Keep existing Auth middleware, profile lookup, public-key/caller-JWT forwarding, GET `/api/bookings`, generic error redaction, and retired routes intact.
- [server.test.cjs](../server.test.cjs): mock Auth/RPC calls and validate route authorization, payload rejection, status transitions, error contracts, and that ownership is derived from the profile. Include static checks for SQL/RLS contract where useful, but do not call mock tests live database proof.
- Potential small extracted helper, only if it meaningfully clarifies the built-in server: e.g. `bookingValidation.js` or `bookingRepository.js`. Keep current minimal Node setup unless repository complexity warrants extraction; do not add an ORM by default.
- [supabase/migrations/](../supabase/migrations): future additive booking transaction/RLS migration(s), only after Phase A/B review.

Proposed API contract (not implemented):

| Method/path | Role | Request | Success | Failure cases |
| --- | --- | --- | --- | --- |
| Existing `GET /api/bookings?limit=&offset=&status=` | Admin/staff: operational scope; customer: own only | Existing bounded query. Keep current status filter/response compatibility. | Existing `{success:true,data:[booking...],meta:{limit,offset}}` | Existing auth/forbidden/query/upstream errors. |
| Proposed `GET /api/vehicles/:vehicleId/availability?start_date=&end_date=` | Customer for a visible/eligible vehicle, plus staff/admin | Validated date interval. Do not reveal other customers or booking details. | `{success:true,data:{available:boolean}}` or a minimal available-slot result after business rules settle. | `400` invalid range, `404` unknown/ineligible vehicle, generic upstream failure. This is advisory only. |
| Proposed `POST /api/bookings` | Customer | `{vehicle_id,start_date,end_date}` only. Reject unknown fields or ignore only where consistent with API conventions; never accept `customer_id`, role, status, `total_amount`, approval, audit actor, or booking ID. | `201 {success:true,data:<booking projection>}` with DB-assigned ID/status/total. | `400` invalid input; `401/403`; `409` unavailable/conflict; `422` policy/eligibility; generic `5xx`. |
| Proposed `POST /api/bookings/:bookingId/actions/:action` | Customer only for own cancellation if approved; staff/admin for delegated operational actions | Explicit action (`approve`, `reject`, `cancel`, `activate`, `complete`); optional reason only after a verified history/audit field and rule exist. Use expected-state/ETag if chosen. | `200 {success:true,data:<booking projection>}` reflecting committed state. | `403` unauthorized, `404` absent/out-of-scope without leaking ownership, `409` stale/invalid transition or availability conflict, `400` malformed body. |

For every create/action call, API checks the bearer token and active linked profile first. The database RPC also derives Auth UUID via `auth.uid()`, resolves role/profile, validates allowed command and owns all protected fields. Response projections remain an allow-list of documented columns. Do not return raw SQL errors or other customer's details.

### Phase D — State machine and permissions

Use only the existing enum labels. Proposed state-transition graph, subject to business approval:

```text
Pending ──approve──> Approved ──pickup──> Active ──return──> Completed
   │                     │
   └──cancel─────────────┴──cancel──> Cancelled
```

`reject` is not a current enum value. The proposal is to represent a declined reservation as `Cancelled` with a separately persisted reason/audit record, if the verified history schema supports it. If not, a business-approved additive design is required; do not alter the enum silently. `Completed` and `Cancelled` are terminal. No transition should skip directly to `Active` or `Completed`. A delayed return is a derived condition based on an approved due-time rule, not a new booking status unless a separate reviewed enum migration is explicitly approved.

| Operation/data | Admin | Staff | Customer |
| --- | --- | --- | --- |
| Read bookings | All rows allowed by RLS | Operational rows allowed by RLS | Own rows only (`customer_id` from linked profile) |
| Submit reservation | No customer identity impersonation; optional assisted booking only if an audited admin workflow is expressly approved | Same; do not silently allow staff to book for customer | Create for self only; only vehicle/date inputs |
| Approve / reject / activate / complete | Allowed if business policy permits | Allowed only within explicitly delegated operations | Denied |
| Cancel | Administrative override only if approved and audited | Operational cancellation only if approved and audited | Own reservation only within approved cancellable states/window |
| Edit total, customer, vehicle, actor, status directly | Denied as arbitrary field update; trusted transaction derives each | Denied as arbitrary field update | Denied |
| Read fleet/admin audit data | Current approved policy | Current approved operational scope | Denied |

The backend API role guard and database function/RLS must enforce the same matrix. RLS ownership must use `auth.uid()` to reach the linked `USERS.user_id`, never a client body ID. Preserve fail-closed behavior for inactive, unlinked, duplicated, or unsupported-role accounts.

### Phase E — React dashboard and Flutter contract integration

Files potentially changed after backend contract review:

- [src/services/api.js](../src/services/api.js): add typed-by-convention API calls for availability and approved commands; preserve token attachment and common error shape.
- [src/services/normalize.js](../src/services/normalize.js): normalize only server-returned, verified columns; do not infer customer/vehicle names unless an approved API projection supplies them.
- [src/hooks/useTable.js](../src/hooks/useTable.js) and [src/hooks/useFleetSnapshot.js](../src/hooks/useFleetSnapshot.js): refresh affected data after successful actions and handle `409`/permission/network results without treating them as empty success.
- [src/pages/Bookings.jsx](../src/pages/Bookings.jsx): add only approved workflow controls while preserving page/component structure, existing loading/error/empty handling, and role restrictions. Coordinate ownership with the React dashboard maintainer; no styling changes are part of this plan.
- [src/App.test.js](../src/App.test.js), and a focused booking page test if appropriate: verify role visibility, API result updates, empty/error/conflict states, and no duplicate submissions.
- Flutter application (separate repository/team): share the same request/response examples, token requirements, role errors, and idempotency/conflict behavior. No Flutter file path can be named until that repository is identified; no Flutter change is included in this repository plan.

### Phase F — Verification and controlled rollout

- [ ] Run existing backend tests (`npm run test:server`) and frontend tests (`npm test -- --watchAll=false`) plus relevant focused cases.
- [ ] Run `node --check server.js` and `npm run build` after changes. Record actual command output; do not report mocked tests as live RLS verification.
- [ ] Test race conditions against disposable integration data: simultaneous same-vehicle overlapping creates result in at most one reservation in a blocking status; adjacent non-overlapping intervals behave according to the approved boundary rule; transition races permit one valid winner.
- [ ] Run authorized live tests with dedicated linked admin, staff, customer A/B, inactive, and unlinked accounts. Verify changed Auth email still resolves via UUID; customer A cannot read/cancel customer B's booking; customer cannot invoke staff transition; staff/admin scope matches policy; inactive/unlinked are denied.
- [ ] Test invalid dates, unknown/disabled vehicle, invalid transition, stale transition, retry/idempotency, empty tables, generic errors, and rollback if history/audit write fails.
- [ ] Verify deployed RLS/grants/functions after migration, and test both API path and caller-JWT direct PostgREST/RPC behavior. No direct REST write should bypass the intended command validation.
- [ ] Deploy migration and application through the approved change process only after backup, staging rehearsal, owner review, and verified rollback plan.

## Required automated test matrix

| Area | Required cases |
| --- | --- |
| Auth/identity | Missing, malformed, invalid, expired token; linked admin/staff/customer; inactive profile; missing/duplicate link; changed Auth email preserving UUID mapping; client role spoof ignored. |
| Customer create | Profile ID comes from Auth link; body cannot override customer/status/total/actor; date and vehicle validation; quote is server/database-derived; disabled vehicle denied. |
| Availability/concurrency | Overlap conflicts; adjacent ranges per agreed convention; competing concurrent create; concurrent transition into a blocking status; same lock ordering; retry after unknown client outcome. |
| Transition matrix | Every allowed edge; every forbidden edge; rejection maps only to approved representation; terminal states; role/state/ownership enforcement; stale expected-state conflict. |
| Data consistency | Mutation + history/audit atomicity; rollback on history failure; exact allowlisted response; no raw database details; no duplicate notifications/events on retry. |
| RLS | Customer own read only, no cross-customer read/write; staff operational permissions; admin approved scope; direct caller-JWT path; no anonymous access or broad direct booking writes. |
| API/UI contract | Empty arrays; validation/conflict/permission/network errors; pagination; frontend refresh and no double-submit; existing read-only endpoints and Phase 1 contracts remain green. |

Mocks are appropriate for unit and API contract tests. They do not prove database locking, constraint behavior, function grants, RLS, or live role linkage. Those require disposable-database integration tests and authorized real-account checks.

## Unresolved business rules / blockers

1. Are booking dates SQL `date`, timestamps, or another type? Which timezone governs pickup/return? Is the end date exclusive (recommended for range arithmetic) or inclusive?
2. Which statuses reserve a vehicle: Pending, Approved, Active, or another reviewed subset? Should Pending expire, and after how long?
3. Is there a grace period or cancellation fee? Can customers cancel Approved reservations, and until when?
4. How is rejection represented without a `Rejected` enum value? Which role may reject and what reason must be retained?
5. Which staff can approve/handle bookings? Is staff assignment represented in an existing verified column/table?
6. How is total computed: rate snapshot, daily rounding, tax/fees, discounts, deposit, currency, and rate changes after booking?
7. What data must be captured at pickup/return (actual timestamps, odometer, condition, signatures/photos), and do existing columns/tables support it?
8. How are delayed returns surfaced, and is a scheduler/notification system already deployed?
9. What are the exact columns/ownership policies for status history, notifications, and audit log? Are database triggers already writing these entries?
10. Are the repository's Auth UUID/RLS migrations applied? What are the exact live role grants and policies? Which Flutter/Realtime consumers depend on current grants?

These are product/database decisions, not assumptions to bury in the implementation.

## Definition of done for Phase 2 booking foundation

- Approved live schema/policy inventory and signed business rules exist; no guessed columns or enum values remain.
- A database-enforced atomic availability/transition mechanism prevents overlap under concurrent requests and preserves existing profile/booking IDs.
- Only authenticated active linked identities can invoke commands; role and customer ownership are verified in both API and transaction boundary; RLS/direct caller-JWT behavior matches the permission matrix.
- Create and each transition validate an explicit state edge, compute totals from trusted rules, and persist history/audit atomically using verified schema. Retries do not create duplicate bookings.
- API contracts are documented and consumed by dashboard/mobile clients without exposing secrets or raw database errors; current GET read contracts remain compatible.
- Automated tests pass, staging race/rollback tests pass, authorized live account/RLS checks pass, and the production migration/application rollout and rollback are reviewed.
- No online payment or Tracksolid work is included. Phase 2 booking release is not declared ready while live RLS/integration checks or unresolved business rules remain open.

## Exact first implementation task

Start with Phase A: capture the authorized, read-only database catalog inventory and resolve the ten business-rule questions with the product owner. The next code/database task after that is to design and review the single atomic booking create/transition RPC plus its least-privilege grant/RLS diff against the real catalog, in a disposable development database. Do not begin booking route mutations before those gates close.
