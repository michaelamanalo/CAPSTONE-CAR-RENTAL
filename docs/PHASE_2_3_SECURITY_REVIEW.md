# G-FLEET Phase 2.3 — Booking Security Review

**Status:** review proposal based on owner-supplied database findings and repository inspection. No database change is applied or considered ready for production.

## Verified repository facts

- [server.js](../server.js) retains Phase 1 GET routes and now includes opt-in booking mutation/availability routes. It verifies Supabase access tokens, resolves profiles by `auth_user_id`, uses the database role, requires an active profile, filters customer booking reads using linked `USERS.user_id`, and sends the public anon/publishable key plus caller JWT to PostgREST/RPCs.
- Booking mutations remain disabled unless `BOOKING_ENGINE_ENABLED=true`; no service-role booking client or service-role key path is used.
- Migration 002 and 003 are review proposals, not safe replay scripts. They create public role/profile helpers with names that differ from the owner-reported live `private.gfleet_core_role()`; migration 003 includes broad table revokes/regrants and must not be applied over current state without reconciliation.

## Owner-supplied live security findings

- RLS is enabled on `BOOKINGS`, `AUDIT_LOGS`, `BOOKING_STATUS_HISTORY`, `NOTIFICATIONS`, `USERS`, and `VEHICLE`.
- `BOOKINGS` currently grants authenticated SELECT only, with no direct INSERT/UPDATE/DELETE. Policy is `gfleet_bookings_read`.
- `USERS` policies are reported as `gfleet_staff_profiles_read` and `gfleet_users_read_own`; `VEHICLE` policy is `gfleet_vehicles_read_staff`.
- The three support tables (`BOOKING_STATUS_HISTORY`, `AUDIT_LOGS`, `NOTIFICATIONS`) have no listed RLS policies.
- Broad table-level SELECT/INSERT/UPDATE grants to both anon and authenticated are reported on USERS, VEHICLE, and the three support tables. No direct DELETE was reported.
- Existing role helper is `private.gfleet_core_role()`.

These are owner-provided results. Exact policy expressions, `FORCE ROW LEVEL SECURITY`, role inheritance, helper definition/owner/grants, and effective privileges have not been independently re-read. Broad SQL grants do not alone prove a caller can read/write through RLS; absent write policies may currently block writes. The grants nevertheless create excess capability if policies change, RLS is disabled/bypassed, or functions expose it.

## Role and mutation matrix

| Operation | Customer | Staff | Admin |
| --- | --- | --- | --- |
| Create booking | Create for self only; active linked profile required; customer ID derives from Auth mapping | Denied unless separately approved assisted booking | Denied by default unless separately approved assisted booking |
| Approve Pending | Denied | Allowed under approved business permissions | Allowed |
| Reject Pending as Cancelled | Denied | Allowed, reason required and persisted | Allowed, reason required and persisted |
| Cancel Pending | Own booking only | Allowed operational cancellation | Allowed |
| Cancel Approved | Denied | Allowed under approved cancellation rule | Allowed |
| Pickup Approved -> Active | Denied | Allowed | Allowed |
| Return Active -> Completed | Denied | Allowed | Allowed |
| Read bookings | Own bookings only | Rows allowed by current read policy | Rows allowed by current read policy |
| Direct table writes | Denied | Denied | Denied; use RPC only |

The staff/admin scope above follows the supplied provisional rules; assignment-scoped permissions and overrides remain client decisions. No client role, customer ID, approval actor, status, total, or audit values are trusted.

## Identity and database-boundary enforcement

Each of create/approve/reject/cancel/pickup/return must:

1. Require a request JWT with a valid `auth.uid()`; deny null identity.
2. Resolve exactly one active `USERS` row by `auth_user_id = auth.uid()`. Use `user_id` for `BOOKINGS.customer_id`, `BOOKING_STATUS_HISTORY.changed_by`, `AUDIT_LOGS.actor_id`, and `BOOKINGS.approved_by`. Never compare Auth UUID to profile primary key or match by email.
3. Re-check the database role inside the transaction. Inspect and validate `private.gfleet_core_role()` before relying on it: exact signature/result, handling of duplicate/missing/inactive profiles, `SECURITY DEFINER`, owner, `search_path`, RLS behavior, and execute grants. If unsuitable, transaction function performs a safe profile lookup using a trusted definer owner under explicit fail-closed conditions.
4. For customer commands, prove booking owner by the resolved profile `user_id`; return the same non-disclosing result for absent and non-owned bookings.
5. Use the database transaction as authoritative authorization boundary; server role checks remain defense in depth.

## RPC security model

Use one narrowly scoped PostgreSQL function per command (or a dispatcher with a closed action enum). Recommended PostgREST calls carry the caller JWT and public anon/publishable key. No service-role key is used for ordinary requests.

If `SECURITY DEFINER` is required to write while direct table writes remain denied:

- Owner must be a dedicated trusted non-login role with only required rights; inspect `relowner`, `relforcerowsecurity`, function owner, table grants, and RLS behavior before writing code. The owner must be able to access required tables; if RLS is forced, test/design an explicit safe path rather than assuming table-owner bypass.
- Use `SET search_path = ''`; schema-qualify all objects (`public."BOOKINGS"`, `public."USERS"`, `private.gfleet_core_role`, `auth.uid()`, `pg_catalog` functions). Avoid dynamic SQL and caller-controlled identifiers.
- Revoke function execution from `PUBLIC` and `anon`; grant execution only to `authenticated`, after exact function signatures are confirmed. Use no overly broad function grant.
- Explicitly validate active linked user and role in every public RPC, even if the helper returns a role. An RPC's definer status is a privilege boundary, not a substitute for RLS or authorization.
- Whitelist input fields and transitions. Set `created_at`, `approved_by`, `approved_at`, pickup/return times, status, and price from trusted function logic. Never accept arbitrary JSON patches.
- Use explicit exception handling: map exclusion violation `23P01` to sanitized `BOOKING_UNAVAILABLE`; map invalid state to `INVALID_TRANSITION`; do not return SQL details or conflicting booking identity.
- Keep all booking, history, audit writes in the same transaction. Leave notifications untouched until their exact schema and delivery semantics are reviewed.

### RLS interaction

Do not turn RLS off and do not add blanket policies. Keep RLS enabled and preserve the existing Phase 1 read policies. A definer RPC may execute with the owner's RLS bypass, so each function must enforce the precise identity/role/owner restrictions itself and must return only a fixed projection. If using invoker functions instead, required write policies must be command-specific and do not grant arbitrary column updates; this path requires separate policy design because support tables currently have no policies. Never assume function writes are automatically safe just because RLS is enabled.

## Narrow privilege remediation

The stated broad table grants should be reconciled without the blanket `REVOKE ALL` pattern in migration 003:

1. Snapshot current table/column grants and policies, including inherited grants and default privileges. Confirm which `authenticated` SELECT grants support current Phase 1 reads.
2. Preserve `authenticated` SELECT on `BOOKINGS`, `USERS`, and `VEHICLE` required by current Phase 1 APIs and staff UI. Preserve telemetry/alerts grants separately because those are outside this booking migration.
3. Remove `anon` direct SELECT from these identity/operational tables unless a documented anonymous use case exists. Keep anon from reading profile, booking, history, audit, and notification data.
4. Revoke direct `INSERT` and `UPDATE` from anon and authenticated on `BOOKINGS`, `BOOKING_STATUS_HISTORY`, `AUDIT_LOGS`, and `NOTIFICATIONS`. Reconfirm no direct `DELETE` is granted. Grant only the narrow RPC owner the required table privileges, not the client roles.
5. For `USERS` and `VEHICLE`, remove broad direct INSERT and UPDATE grants from anon. Revoke broad authenticated INSERT/UPDATE and preserve their authenticated SELECT. The currently reported RLS policy names are read policies only; if a separately approved Phase 1 admin edit path exists outside this repo, replace the broad grant with its exact column-level privilege and restrictive policy after consumer review. This booking package does not grant such edits.
6. Do not alter existing policies in this migration unless catalog results show a policy bypass; any policy repair requires a separate explicit diff. RLS enabled without a policy currently denies ordinary table access but does not justify leaving broad grants in place.
7. Do not revoke existing Phase 1 SELECT or replace policy sets wholesale. Re-test anonymous denial, authenticated role scoping, and direct PostgREST writes after the narrow changes.

These are proposed operations, not executable SQL in the review-only migration. Exact current grants and dependent clients must be confirmed before any revoke.

## Timestamp and generated-column safeguards

- `BOOKINGS.created_at` is `timestamp without time zone NOT NULL` with no default. Create RPC must explicitly insert `(pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')`; do not omit it and do not pass a client timestamp.
- `start_date`/`end_date` are timestamp without time zone. Their values are Manila local wall times under the provisional rule. The API must parse a strict documented Manila-local format; do not let database session timezone interpret ambiguous strings. `tsrange(...,'[)')` matches these column types. Do not silently convert stored historic values.
- `approved_at`, `actual_pickup_at`, and `actual_return_at` are `timestamptz`; set these from a trusted database transaction timestamp. Actor UUIDs are profile `user_id` values.
- `BOOKING_STATUS_HISTORY.changed_at` and `AUDIT_LOGS.created_at` have defaults; omit them unless the reviewed consistency policy requires explicitly passing one trusted transaction timestamp.
- `AUDIT_LOGS.audit_id` is `GENERATED ALWAYS AS IDENTITY`; always omit it from INSERT. The existing booking `updated_at` trigger should remain; inspect its function before relying on it and do not disable it.

## Security acceptance checks

- Direct anon/authenticated table INSERT/UPDATE on all in-scope mutation tables returns permission denied, while Phase 1 authenticated reads and current RLS scopes still work.
- Each of the six RPC commands rejects missing/invalid Auth UUID, missing/duplicate/inactive profile, wrong role, and forged customer/actor/status/price input.
- Customer A cannot create/cancel as customer B or infer whether a foreign booking exists. Customer cannot invoke staff actions.
- Staff/admin operations enforce the approved transition graph at the database boundary, not only in Node routes.
- Definer owner, `search_path`, `row_security`, RLS behavior, execute grants, and output fields match the reviewed design.
- No anonymous read of sensitive data; no broad `PUBLIC`/`anon` function execution; no service-role credential in ordinary request path.
- Concurrency conflict is a stable `409`, and history/audit rollback is atomic with booking state.
