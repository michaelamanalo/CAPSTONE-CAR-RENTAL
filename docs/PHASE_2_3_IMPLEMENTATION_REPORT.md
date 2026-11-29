# G-FLEET Phase 2.3 Implementation Report

**Assessment: BLOCKED / NOT READY FOR DEPLOYMENT.** The repository implementation and opt-in application layer are prepared, but staging API DNS and PostgreSQL pooler startup currently block authenticated integration tests. The business rules remain provisional, so booking mutations stay disabled by default. Nothing was applied to production.

The current connectivity/configuration investigation and test results are documented in [PHASE_2_3_DEBUG_REPORT.md](./PHASE_2_3_DEBUG_REPORT.md). The owner reports an existing populated staging schema; no fresh schema restore or production catalog extraction is indicated. The local staging API hostname currently returns DNS NXDOMAIN. PostgreSQL client tools 19.0 were detected, but both pooler ports time out before authentication.

## Changes

- Added the versioned migration [202611110001_booking_transaction_engine.sql](../supabase/migrations/202611110001_booking_transaction_engine.sql).
- Added transaction RPCs for create, availability, approve, reject, cancel, pickup, and return.
- Added a nullable `BOOKINGS.idempotency_key` and partial unique index on `(customer_id, idempotency_key)`. Existing rows remain unchanged.
- Added a partial GiST exclusion constraint on vehicle UUID and half-open `tsrange` for Approved/Active rows. The migration verifies the UUID GiST operator class after proposing `btree_gist` in `extensions`.
- Added `server.booking.test.cjs`; the server test command now runs the original Phase 1 tests and these booking contract tests.
- Added the opt-in real-account staging harness [server.booking.staging.test.cjs](../server.booking.staging.test.cjs) and read-only post-migration catalog assertions at [phase_2_3_staging_catalog.sql](../supabase/tests/phase_2_3_staging_catalog.sql). They require a manually confirmed disposable project; the API harness creates durable test bookings and never deletes records.
- Added the `BOOKING_ENGINE_ENABLED=false` example setting and a private database-side kill switch initialized false. The server only calls new RPCs when explicitly enabled, and direct PostgREST calls are denied by the database switch until an owner enables it; existing Phase 1 GET handlers remain on their current path.
- No Flutter, production database, service-role credential, or existing booking record was changed. A later local frontend staging-selection fix is documented in the debugging report.

## Database transaction behavior

- Every RPC derives identity from `auth.uid()`, resolves one active `USERS.auth_user_id` link, compares role with `private.gfleet_core_role()`, and stores the profile `user_id` in booking/history/audit actor fields.
- Create accepts only vehicle and interval plus an idempotency key. It derives the customer, trusted vehicle daily rate, billable days, total, Pending status, and Manila-local `created_at` in the database.
- All transition operations lock the vehicle row before the booking row. Approval rechecks availability, and the GiST exclusion constraint is the final concurrency guard. The exclusion constraint also allows adjacent `[start,end)` periods.
- Status history and audit writes are in the same transaction as the booking update. `AUDIT_LOGS.audit_id` is omitted.
- The feature expects empty function `search_path`, `SECURITY DEFINER` ownership by `postgres`, RLS enabled with FORCE RLS disabled, and authenticated-only RPC execution. It does not add client table-write grants or change existing RLS policies.
- Narrow revokes remove direct client writes to the booking/supporting tables and `USERS`/`VEHICLE`, plus anonymous reads, while retaining authenticated SELECT grants. This matches the repository's existing read-only Phase 1 API. Consumers outside the inspected backend must be checked before a real deployment.

## Provisional behavior requiring owner approval

The implementation encodes the proposed Asia/Manila wall-time interpretation, one-day minimum rental duration, upward daily rounding, Pending not blocking, Approved/Active blocking, `is_active IS TRUE`, and vehicle statuses Available/Rented as eligible. It does not change vehicle status during pickup/return. A completed rental's exact amount and currency policy, cancellation reason policy, permitted staff scope, and partial-day billing must receive explicit business approval before enabling the flag.

## Verification results

| Check | Result | Evidence / limitation |
|---|---|---|
| Existing database schema findings | PASS as owner-supplied facts | Not independently queried this turn. |
| Server route and SQL contract tests | PASS: 39/39 | `npm run test:server`; includes mocked API behavior and static migration shape assertions, not PostgreSQL execution. |
| Frontend tests | PASS: 7/7 | `CI=true npm test -- --watchAll=false`; existing React Router/`act()` warnings remain. |
| Production build | PASS | `npm run build`; CRA reports compiled successfully. |
| Node syntax check | PASS | `node --check server.js`. |
| PostgreSQL migration apply | NOT RUN | Staging DNS/pooler startup is blocked; `psql` 19.0 is installed but no PostgreSQL startup/query succeeded. No migration was applied. |
| Live Auth/RLS/RPC tests | NOT RUN | Staging API DNS fails and required test-account tokens are empty. Production received only unauthenticated/read-only connection probes; no production query or mutation succeeded. |
| Extension/opclass availability | NOT VERIFIED live | Migration aborts unless `btree_gist` installs in `extensions` and `extensions.gist_uuid_ops` exists for UUID. |
| Concurrency and atomic-write integration | NOT VERIFIED | Requires two authorized staging sessions and inspection of persisted booking/history/audit rows. |
| Staging harness execution | SKIPPED: 1 | `npm run test:booking-staging` skipped because required `GFLEET_STAGING_*` account tokens are empty. It made no live requests. |

The automated tests deliberately separate mocked HTTP/API behavior from database guarantees. The SQL static contract assertion checks migration shape only; it is not a database execution test.

## Security notes and remaining risks

- The transition RPCs use `SECURITY DEFINER` owned by `postgres`, which bypasses non-FORCE RLS. Authorization is reimplemented at the transaction boundary, RPC results are fixed projections, and the private DB switch starts disabled. This must be confirmed in staging with direct table writes denied and caller-JWT RPCs working.
- The migration calls the existing core helper but its body/signature was not independently retrieved during this turn. It fails closed if its return differs from the linked active row's role, but helper behavior must be checked in staging.
- The partial exclusion constraint needs a live extension/opclass check; if unavailable, do not apply this file. A reviewed advisory/vehicle-row lock-only alternative must be tested for every write path before use.
- `REVOKE INSERT, UPDATE, DELETE` on `USERS` and `VEHICLE` can affect direct Supabase consumers outside the backend. A repository scan found no direct browser `.from(...)` calls, but external clients and database consumers remain unverified.
- The migration currently assumes an `extensions` schema and privilege to install `btree_gist`. It aborts for a different installed extension namespace rather than relocating it.
- Server-side role checks and client JWT forwarding are defense in depth; the database must remain the source of role/identity truth.

## Exact staging procedure

1. Obtain explicit approval for the provisional billing, date, availability, cancellation, and staff rules. Until then, leave both the app `BOOKING_ENGINE_ENABLED=false` and `private.gfleet_booking_engine_settings.enabled=false`.
2. Verify the existing staging project's Dashboard ref and connection details. Do not recreate/restore its 14-table schema. When approved, provide dedicated linked admin, staff, customer A/B, inactive, and unlinked Auth/profile fixtures, plus an active vehicle with a known daily rate.
3. Run the read-only catalog and data checks in [PHASE_2_3_MIGRATION_PREFLIGHT.md](./PHASE_2_3_MIGRATION_PREFLIGHT.md), including helper definition/grants, policies, table/function privileges, RLS flags, enum labels, current overlaps, and extension catalogs.
4. Apply the migration only to that disposable target. Inspect the resulting constraint, function ownership/configuration, authenticated-only grants, and preserved Phase 1 read policies.
5. After explicit approval, manually enable the private switch in the disposable target and run `npm run test:booking-staging`; this checks real accounts, ownership, idempotency, direct-write denial, transitions, Phase 1 reads, adjacent periods, and concurrent approval. It leaves test rows in the disposable database.
6. Run the temporary audit-trigger rollback probe, inspect the migration catalog using `supabase/tests/phase_2_3_staging_catalog.sql`, verify persisted history/audit counts, then set the database switch back to false. The exact sequence is in [PHASE_2_3_STAGING_VERIFICATION.md](./PHASE_2_3_STAGING_VERIFICATION.md).
7. Run the local checks listed below against a clean checkout. Capture results without tokens or customer PII.
8. Keep both feature switches false until business approval and staging acceptance are recorded. Only the database owner should enable the private switch after staging review. This report is not deployment approval.

## Rollback

For this prepared migration, rollback means set `private.gfleet_booking_engine_settings.enabled=false`, set `BOOKING_ENGINE_ENABLED=false`, and stop calling RPCs first. Do not drop `idempotency_key` or its index after any retries have been recorded. Remove the exclusion constraint only under an approved maintenance decision because that reopens overlap risk. Revoke RPC EXECUTE grants or replace functions with reviewed deny behavior before removing RPC definitions. Restore grants from the pre-migration privilege snapshot, not guessed inverse grants. Keep `btree_gist` installed if any database object still depends on it. Do not use a broad grant or disable RLS as rollback.

## Definition of done

- [x] Repository code, opt-in feature flag, versioned SQL, and local test coverage prepared.
- [ ] Business rules approved.
- [ ] Migration applied and reviewed in disposable staging.
- [ ] Authenticated database integration, concurrency, grants, RLS, history/audit atomicity tests pass in staging.
- [ ] Server tests, frontend tests, syntax check, and production build pass.
- [ ] Owner approves a separate production deployment plan.

Phase 2.3 is **not complete** until every unchecked item is satisfied. No production deployment is authorized by this implementation report.
