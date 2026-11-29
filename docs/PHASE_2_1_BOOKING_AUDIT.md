# G-FLEET Phase 2.1 Booking System Audit

**Status:** repository inspection complete; planning only. No application code, database records, migrations, React styling, or Flutter code were changed for this audit. The SQL files in the repository are proposals. Their live deployment state and the live database catalog have not been verified in this task.

## Executive summary

The Node API and React dashboard currently support authenticated, read-only booking retrieval. The API validates Supabase Auth tokens, resolves an active profile using `USERS.auth_user_id`, takes the application role from that profile, and scopes customer booking reads to `BOOKINGS.customer_id = USERS.user_id`. No booking creation, cancellation, approval, pickup, return, or availability endpoint exists. The dashboard displays the current booking snapshot and explicitly identifies changes as read-only.

The main blocker to safe implementation is incomplete database evidence. Repository SQL contains RLS proposals and selected columns, not authoritative DDL for all six booking dependencies. In particular, types, nullability, defaults, keys, indexes, exclusion constraints, triggers, status-history shape, notification shape, audit shape, grants, and deployed policy state are not established here. The plan therefore sequences a read-only live catalog inventory and business-rule decisions before migrations or mutations.

## Scope and sources inspected

Inspected the root Node API and tests, root React booking/API/auth consumers and tests, package scripts, the tracked Supabase migrations, and Phase 1/1.5 security and verification documentation. Relevant files include [server.js](../server.js), [server.test.cjs](../server.test.cjs), [package.json](../package.json), [src/services/api.js](../src/services/api.js), [src/services/normalize.js](../src/services/normalize.js), [src/hooks/useTable.js](../src/hooks/useTable.js), [src/hooks/useFleetSnapshot.js](../src/hooks/useFleetSnapshot.js), [src/pages/Bookings.jsx](../src/pages/Bookings.jsx), [src/pages/ActivityLogs.jsx](../src/pages/ActivityLogs.jsx), [src/context/AuthContext.jsx](../src/context/AuthContext.jsx), [src/App.test.js](../src/App.test.js), [202611090001_users_auth_uuid_link.sql](../supabase/migrations/202611090001_users_auth_uuid_link.sql), [202611090002_reviewed_rls_role_policies.sql](../supabase/migrations/202611090002_reviewed_rls_role_policies.sql), [202611090003_core_read_rls.sql](../supabase/migrations/202611090003_core_read_rls.sql), and [PHASE_1_5_SECURITY_MODEL.md](./PHASE_1_5_SECURITY_MODEL.md). The separate Flutter application was not present in this repository scope and was not inspected or modified.

## Verified repository behavior

### Booking routes and query layer

- `GET /api/bookings` is the only booking route. The Node server rejects every non-GET method with `405` before route dispatch; unknown paths return `404`.
- The query projects `booking_id,customer_id,vehicle_id,start_date,end_date,total_amount,booking_status,created_at`, orders by `start_date.desc`, validates `limit` (1–100) and `offset`, and accepts only `Pending`, `Approved`, `Active`, `Completed`, or `Cancelled` as the optional status filter.
- The response shape is `{ success: true, data: [...], meta: { limit, offset } }`. Selected columns are allow-listed again before returning data.
- Admin and staff pass the server's staff-role check. Customer requests receive a PostgREST `customer_id=eq.<linked USERS.user_id>` filter. The request uses the public anon/publishable key plus the caller's bearer token, so PostgreSQL RLS remains part of the effective access boundary. The server has no service-role client or booking transaction/RPC utility in the inspected route code.
- Empty query results are returned as a successful empty array. Upstream errors are converted to generic `502` responses; database error details are not returned to clients.
- Other booking behavior is not implemented: no request body parsing, insert/update/delete, state-transition validation, date overlap check, price calculation, transaction, idempotency handling, notification write, or status-history write.

### Authentication and authorization

- Protected requests call Supabase Auth `/auth/v1/user` to validate the bearer token. The API queries `USERS` by `auth_user_id = Auth user id`, requires exactly one linked profile, checks `is_active`, and accepts only the database role `admin`, `staff`, or `customer`.
- It does not use client-supplied role/email to authorize. The profile's `user_id` is the application identity used for the booking `customer_id` filter; the Auth UUID is kept separately.
- Staff/admin checks occur in the API, and the caller JWT is forwarded to PostgREST. RLS proposals repeat booking ownership and role rules. Actual live RLS behavior is not established by static inspection.
- The React [AuthContext.jsx](../src/context/AuthContext.jsx) admits admin/staff to this dashboard and sends the access token to `GET /api/session`; the web dashboard is not the customer booking application.

### React booking consumers and current response limitations

- [api.js](../src/services/api.js) calls `GET /api/bookings?limit=100`; it does not expose a booking mutation or an offset/pagination control.
- [useTable.js](../src/hooks/useTable.js) turns failed requests into an error state and successful missing/non-array data into an empty array.
- [normalize.js](../src/services/normalize.js) maps `booking_id`, `customer_id`, `vehicle_id`, `start_date`, `end_date`, `total_amount`, `created_at`, and `booking_status` into UI properties. The customer display is currently `Customer <profile UUID>` and vehicle display is the vehicle ID; the API does not join customer/vehicle names.
- [Bookings.jsx](../src/pages/Bookings.jsx) provides Pending, Active, and Completed display tabs; cancelled rows are excluded from those tabs. It renders loading/error/empty states through `DataState` and has a read-only footer. It is not an operational workflow UI.
- [useFleetSnapshot.js](../src/hooks/useFleetSnapshot.js) also consumes up to 100 bookings for dashboard metrics. [ActivityLogs.jsx](../src/pages/ActivityLogs.jsx) synthesizes entries from current booking rows and emergency alerts; it does not read `BOOKING_STATUS_HISTORY` or `AUDIT_LOGS`. That feed is not a durable booking audit trail. Its comment says there is no dedicated activity table, but the repository's known table list includes history/audit tables; their schemas and access are unverified.
- Frontend tests cover login/role gating, dashboard failure/empty handling, and normalization of documented booking fields. They do not exercise a booking screen mutation flow, because no such flow exists.

### Existing tests

[server.test.cjs](../server.test.cjs) uses mocked Auth/PostgREST responses for bearer-token failures, linked roles, inactive/missing/duplicate profiles, customer booking ownership filtering, staff permissions, response field projection, and generic upstream error handling. Its booking tests prove the API query/response contract against fixtures, not live PostgreSQL/RLS behavior. [src/App.test.js](../src/App.test.js) covers React auth/dashboard behavior and normalization. There are no booking workflow, transaction, locking, race, or live-account tests in the inspected suite. Tests were not run for this inspection-only deliverable.

## Database dependency audit

### Facts available from supplied schema and repository files

These are known field names, not a complete DDL inventory. Exact SQL types, nullability, defaults, constraints and deployed state must be read from the live catalog before designing migration statements.

| Table | Repository/supplied field evidence | Type/default/constraint evidence available here |
| --- | --- | --- |
| `public."BOOKINGS"` | `booking_id`, `customer_id`, `vehicle_id`, `start_date`, `end_date`, `total_amount`, `booking_status`, `created_at`. The supplied status vocabulary is `Pending`, `Approved`, `Active`, `Completed`, `Cancelled`. | Phase 1.5 SQL preflights `customer_id` as UUID; other field types, defaults, nullability, PK/FKs, uniqueness/exclusion constraints, indexes and triggers are not established. The existing read grants select the listed columns. |
| `public."VEHICLE"` | Supplied schema: `vehicle_id`, `plate_number`, `model_name`, `brand`, `vehicle_type`, `rental_rate_per_day`, `status`, `tracker_device_id`, `model_year`, `description`, `image_url`, `is_active`, `updated_at`. | No full type/nullability/default/key/constraint/index/trigger definition is present in the inspected migration set. Phase 1.5 read grant includes these fields. `status` vocabulary and the semantics of `is_active` versus `status` need confirmation. |
| `public."USERS"` | Supplied schema and SQL reference `user_id`, `auth_user_id`, `name`, `email`, `phone_number`, `role`, `is_active`, `created_at`, `updated_at`; roles `admin`, `staff`, `customer`. | The identity proposal preflights `user_id` as UUID/primary key and adds nullable `auth_user_id uuid`, a partial unique index, and FK to `auth.users(id)` if approved/applied. This is not proof it is deployed. Full remaining DDL and live mapping state are unverified. |
| `public."BOOKING_STATUS_HISTORY"` | Table name appears in the known 14-table list and RLS proposals. No column list or consumer is present in the booking API. | Columns, types, keys, defaults, indexes, triggers, grants, and policies are unavailable. Do not assume it has actor, old/new status, timestamp, or reason fields. |
| `public."NOTIFICATIONS"` | Table name appears in the known table list and RLS proposals. No booking API consumer is present. | Columns, ownership key, channel/status semantics, constraints, triggers, grants, and policies are unavailable. Customer access is not established. |
| `public."AUDIT_LOGS"` | Table name appears in the known table list and RLS proposals. No booking API consumer is present. | Columns, actor/entity representation, append-only behavior, retention, triggers, grants, and policies are unavailable. Do not assume arbitrary insert is safe. |

The repository has three migrations, but none creates the six tables or supplies their full schema. The Phase 1.5 report/model documents that the migrations are review proposals and that live policy/grant state is not established. The user-provided context says linkage/RLS exist; the exact live catalog and whether these repository proposals were applied still require owner-side verification. `202611090002_reviewed_rls_role_policies.sql` and `202611090003_core_read_rls.sql` overlap and differ in scope: the former includes selected admin/alert update grants/policies and enables RLS on the 14 known tables; the latter describes core read policy/grants. Do not apply either blindly or infer that either is current production state.

### Required authorized live catalog inventory

Run with an authorized database-owner/SQL-editor identity, save the output for review, and redact any unrelated sensitive rows. These are read-only inspection queries; they do not modify database state.

```sql
-- Columns, exact types, defaults and nullability for booking dependencies.
SELECT table_name, ordinal_position, column_name, data_type, udt_schema, udt_name,
       is_nullable, column_default, character_maximum_length,
       numeric_precision, numeric_scale
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','NOTIFICATIONS','AUDIT_LOGS')
ORDER BY table_name, ordinal_position;

-- PK/FK/unique/check/exclusion constraints on these tables, plus inbound FKs.
SELECT conrelid::regclass AS table_name, conname, contype,
       confrelid::regclass AS referenced_table, convalidated,
       pg_get_constraintdef(oid, true) AS definition
FROM pg_constraint
WHERE connamespace = 'public'::regnamespace
  AND (conrelid IN (
    'public."BOOKINGS"'::regclass, 'public."VEHICLE"'::regclass,
    'public."USERS"'::regclass, 'public."BOOKING_STATUS_HISTORY"'::regclass,
    'public."NOTIFICATIONS"'::regclass, 'public."AUDIT_LOGS"'::regclass
  ) OR confrelid IN (
    'public."BOOKINGS"'::regclass, 'public."VEHICLE"'::regclass,
    'public."USERS"'::regclass, 'public."BOOKING_STATUS_HISTORY"'::regclass,
    'public."NOTIFICATIONS"'::regclass, 'public."AUDIT_LOGS"'::regclass
  ))
ORDER BY table_name::text, conname;

-- Index definitions (including partial and exclusion support indexes).
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','NOTIFICATIONS','AUDIT_LOGS')
ORDER BY tablename, indexname;

-- Table RLS state and policies. A policy may be permissive or restrictive.
SELECT c.oid::regclass AS table_name, c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS force_rls, p.policyname, p.permissive,
       p.roles, p.cmd, p.qual, p.with_check
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
LEFT JOIN pg_policies p ON p.schemaname = n.nspname AND p.tablename = c.relname
WHERE n.nspname = 'public' AND c.relkind IN ('r','p')
  AND c.relname IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','NOTIFICATIONS','AUDIT_LOGS')
ORDER BY table_name::text, p.policyname;

-- Effective table and column grants for client/service roles.
SELECT grantee, table_name, privilege_type, is_grantable
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','NOTIFICATIONS','AUDIT_LOGS')
ORDER BY table_name, grantee, privilege_type;
SELECT grantee, table_name, column_name, privilege_type, is_grantable
FROM information_schema.column_privileges
WHERE table_schema = 'public'
  AND table_name IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','NOTIFICATIONS','AUDIT_LOGS')
ORDER BY table_name, grantee, column_name, privilege_type;

-- Triggers and executable definitions.
SELECT t.event_object_table AS table_name, t.trigger_name, t.action_timing,
       t.event_manipulation, t.action_statement, pg_get_triggerdef(g.oid, true) AS definition
FROM information_schema.triggers t
JOIN pg_trigger g ON g.tgname = t.trigger_name
JOIN pg_class c ON c.oid = g.tgrelid AND c.relname = t.event_object_table
JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = t.trigger_schema
WHERE t.trigger_schema = 'public'
  AND t.event_object_table IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','NOTIFICATIONS','AUDIT_LOGS')
ORDER BY table_name, t.trigger_name;
SELECT p.oid::regprocedure AS function_name, r.rolname AS owner,
       p.prosecdef AS security_definer, p.proconfig,
       pg_get_functiondef(p.oid) AS definition
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
JOIN pg_roles r ON r.oid = p.proowner
WHERE n.nspname IN ('public','auth')
ORDER BY function_name::text;

-- Enum values; use the returned schema/type names to identify the booking, role,
-- vehicle and supporting-table enums actually used by the columns above.
SELECT ns.nspname AS enum_schema, t.typname AS enum_name,
       e.enumsortorder, e.enumlabel
FROM pg_type t JOIN pg_enum e ON e.enumtypid = t.oid
JOIN pg_namespace ns ON ns.oid = t.typnamespace
WHERE ns.nspname IN ('public','auth')
ORDER BY enum_schema, enum_name, e.enumsortorder;
```

Also have the owner verify whether `auth_user_id` exists and is unique/foreign-keyed, whether all expected accounts are linked to the intended immutable Auth UUIDs, and whether the migrations above are recorded/applied. Do not select or export passwords, tokens, or unrelated customer data. Catalog output for constraints/indexes is also needed to choose a safe concurrency mechanism; current `information_schema` output alone is insufficient.

## Booking workflow and risks

| Workflow | Current state | Requirements / risk before implementation |
| --- | --- | --- |
| Customer reservation submission | Not implemented. | Derive `customer_id` from the authenticated linked profile; accept only vehicle and requested dates from the customer. Validate date range and vehicle eligibility on the server/database. Never trust client role, customer ID, status, approval actor, or total. Decide whether a reservation holds availability while Pending. |
| Availability | No booking availability endpoint or overlap query. Vehicle list is read-only. | Define half-open versus inclusive date semantics and status set that blocks a vehicle. A preflight UI/GET check improves usability only; it cannot prevent races. The write transaction must recheck and serialize/conflict-check at commit. |
| Double-booking prevention | No constraint, lock, or transaction visible in repository. | Concurrent requests can both see a free vehicle. Select database-enforced exclusion where the existing types and status model support it, or a single transactional RPC with a vehicle-row/advisory lock used by every booking write path. Confirm no legacy writer bypasses the mechanism. |
| Approve/reject/cancel | Not implemented. | Existing status vocabulary has no `Rejected`; do not add/change enum values without an approved migration. Decide whether rejection is represented by `Cancelled` plus a reason in verified history/audit fields. Define who can cancel at each state and whether staff approval is delegated. |
| Pickup/activation | Not implemented. | Transition to `Active` should be an authorized staff/admin command with a locked current row, valid prior state, actor from Auth, and audit/history committed atomically. Pickup checks/condition records are unresolved and must not be inferred from absent columns. |
| Return/completion | Not implemented. | Transition to `Completed` should record an authorized actor and return time/condition through verified fields. Decide whether the current schema supports actual return timestamp and inspection data. |
| Delayed returns | Not implemented. | Define due-time timezone/precision and grace period. The current five-value booking enum has no overdue state. Prefer a derived overdue condition or reviewed operational alert/job; do not add a state or fabricate return data. |
| Price | Existing read field `total_amount`; no calculation exists. | Define daily boundary/partial-day rules, rate snapshot behavior, currency, tax/fees/discounts, deposits, and rounding. Compute on trusted server/database data in the same transaction; do not accept client totals. No online payment is in scope. |
| History/audit/notifications | Tables are named but schema and API use are unverified; current React activity feed is synthetic from snapshots. | Verify columns, ownership, trigger behavior, and grants. Write booking, initial history, audit, and any notification in one transaction (or use a durable outbox only if existing schema warrants it); failed side effects must not leave untraceable state. Do not grant broad direct writes. |

## Security findings and constraints

1. Preserve the distinction between Supabase Auth UUID (`auth_user_id`) and profile primary key (`USERS.user_id`). Existing booking FK/customer linkage is expected to reference the profile key; verify the live FK before implementation. Never rewrite existing IDs or infer account links from email.
2. The API's role source is the linked database profile, and customer reads use the authenticated profile ID. Mutation commands must do the same inside the database transaction/RPC so a caller cannot spoof `customer_id` or race a role/profile change.
3. Continue forwarding the caller JWT with the anon/publishable key to ordinary user-scoped reads/writes. No service-role credential should be introduced for convenience. If a narrowly scoped `SECURITY DEFINER` RPC is required, fix `search_path`, restrict execute grants, validate `auth.uid()` and active linked role inside it, and review its owner/RLS behavior.
4. The current core read migration grants only booking SELECT; the review RLS proposal also lacks booking insert/update grants/policies. New booking behavior therefore requires a specifically reviewed database transaction mechanism plus narrow RLS/execute permissions. Do not add blanket authenticated INSERT/UPDATE or public policies.
5. `202611090002_reviewed_rls_role_policies.sql` and `202611090003_core_read_rls.sql` overlap. Static content does not establish which one ran or whether live additional permissive policies/grants exist. Inventory first; PostgreSQL permissive policies OR together.
6. Customer access should remain own profile and own bookings. No customer fleet, all-booking, staff, or administrative audit access. Staff/admin business permission needs explicit endpoint authorization and matching RLS/RPC authorization.
7. Error responses should continue to omit raw SQL/PostgREST details. Use stable domain errors for invalid transitions, unavailable dates, forbidden owner access, and conflicts without disclosing another customer's booking details.

## Exact first implementation task

Obtain and review the authorized read-only catalog inventory in the preceding section, alongside business-owner decisions for date inclusivity/timezone, which statuses reserve a vehicle, rejection/cancellation rules, rental price calculation, pickup/return data, and staff delegation. No booking mutation or migration should be designed as executable SQL until these inputs are documented and the current deployed RLS/grants are reconciled.
