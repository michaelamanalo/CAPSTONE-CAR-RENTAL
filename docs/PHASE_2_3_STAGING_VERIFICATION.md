# G-FLEET Phase 2.3 Staging Verification Procedure

**Current result: STAGING NOT VERIFIED.** The owner supplied the staging URL/ref and schema findings; diagnostics in this session found that the staging API hostname returned DNS NXDOMAIN. `psql` and `pg_dump` 19.0 were detected, but PostgreSQL startup timed out on both pooler ports. No database query, mutation, migration, or authenticated API request succeeded. Local environment configuration was inspected with secrets redacted; no credential values were used. The Node harness still requires explicitly named staging variables and an operator-set disposable-project marker.

> **Superseding staging update:** The owner has reported that the designated staging database is already structurally populated; no fresh schema restore is indicated. The supplied catalog findings and candidate booking migration deployment state remain unverified. Confirm the Dashboard project reference and connection details, then use the read-only staging preflight; do not repeat production extraction.

The procedure below was originally written for a new disposable project or sanitized isolated restore. The reported staging schema is already populated, so do not restore/recreate it. For the existing stage, first verify the Dashboard project ref and inspect the read-only catalog/migration state; apply the booking migration only if absent, reviewed, and separately approved. Never run this procedure against production or a production-data branch. Supabase notes that Dashboard SQL Editor changes bypass migration history and can cause later CLI migration synchronization errors; reconcile the migration ledger before any later `db push`. [Supabase migration deployment guidance](https://supabase.com/docs/guides/deployment/database-migrations). Supabase documents enabling extensions from Database > Extensions and that most extensions are installed in `extensions`. [Supabase extension guidance](https://supabase.com/docs/guides/database/extensions?database-method=dashboard).

## Remaining prerequisites

1. The owner-designated dedicated Supabase staging project; independently verify the Dashboard project ref matches the prepared local environment before any operator-run SQL. No production data unless sanitized and approved.
2. Owner approval of provisional rules: Manila wall-time interpretation, one-day minimum, daily rate rounding upward, vehicle eligibility (`is_active IS TRUE`, Available/Rented), Pending non-blocking, cancellation/rejection behavior, and staff permissions.
3. Disposable linked test identities: active admin, active staff, customer A, customer B, inactive linked user, and Auth user with no linked profile. Keep credentials in local process environment only.
4. An active staging vehicle with a known `rental_rate_per_day` and `vehicle_id`.
5. An operator with staging SQL Editor access capable of applying the migration as `postgres`/the approved migration owner and temporarily enabling/disabling the private staging feature switch.
6. A clean schema/grant/policy snapshot and confirmation that the candidate migration version has not already been applied. The old Phase 2 review-only SQL is not a migration to run.

## Migration order

The candidate migration is a single transaction and has internal guards. Its order is:

1. Assert required uppercase tables, public enums, enum values, table owners/RLS flags, core role helper security configuration, existing intervals, and absence of blocking overlaps.
2. Verify `btree_gist` availability/namespace, install it in `extensions` if absent, and assert `extensions.gist_uuid_ops` for UUID.
3. Add nullable `BOOKINGS.idempotency_key` and the partial unique index.
4. Add the Approved/Active partial GiST exclusion constraint over `vehicle_id` and `tsrange(start_date,end_date,'[)')`.
5. Revoke only direct client write privileges and anonymous reads listed in the migration, preserving authenticated SELECT and existing RLS policies.
6. Add a private booking feature switch initialized false, internal actor/audit/transition functions, and the seven public RPCs.
7. Revoke default function execution and grant the exact public RPC signatures to `authenticated`; commit.

## Safe Supabase SQL Editor procedure

1. In Supabase Dashboard, create/select the disposable project. Before opening SQL Editor, compare its displayed project ref with `GFLEET_STAGING_PROJECT_REF` prepared for tests. Cancel if it is a production project, a production-linked branch, or the ref does not match. Do not assume that a project called “staging” is disposable.
2. In that project only, use **Database → Extensions** to inspect `btree_gist`. If absent, enable it in the `extensions` schema through the dashboard before migration. Do not change its namespace. If the dashboard cannot install it, or it already exists outside `extensions`, stop for DBA review. The migration independently verifies the UUID GiST operator class and aborts on mismatch.
3. Open a new SQL Editor tab and run the read-only preflight queries from [PHASE_2_3_MIGRATION_PREFLIGHT.md](./PHASE_2_3_MIGRATION_PREFLIGHT.md). Save result summaries without credentials or customer PII. Confirm enum/helper/grant/RLS/trigger/object-name results and zero blocking overlaps.
4. Save the pre-change grants, policies, constraints, indexes, functions, triggers, owners, and RLS flags using the same read-only preflight queries. Check external consumers before revoking writes to `USERS` and `VEHICLE`.
5. Open [202611110001_booking_transaction_engine.sql](../supabase/migrations/202611110001_booking_transaction_engine.sql), copy the **entire file**, and execute it once in a new SQL Editor tab. Do not execute selected fragments. Do not edit enum values or replace any `public` object from older review migrations. If any guard fails or the result is ambiguous, stop and inspect the transaction/catalog before attempting a retry; the migration is not idempotent by design.
6. Run the read-only assertions in [phase_2_3_staging_catalog.sql](../supabase/tests/phase_2_3_staging_catalog.sql). They must all pass while the booking switch remains disabled.
7. Keep both switches false until business approval. When the owner explicitly approves staging behavior tests, manually run this **only in the confirmed disposable staging project**:

   ```sql
   UPDATE private.gfleet_booking_engine_settings
   SET enabled = true
   WHERE singleton = true;
   ```

   Confirm exactly one row changed. The Node staging harness separately requires `BOOKING_ENGINE_ENABLED=true` for its in-process server. Neither switch is enabled automatically by this procedure.

8. Run the authenticated tests below. After all tests, set the database switch back to false in the same staging project and rerun the read-only catalog assertion; it requires false. Do not enable production.
9. Record project ref (not credentials), migration file/hash, operator, time, pre/post catalog checks, test summary, and any failures. Since SQL Editor bypasses Supabase migration history, do not later run `supabase db push` until the DBA reconciles the applied version with migration history.

## Staging API acceptance harness

The harness creates real Pending/Approved/Cancelled/Completed staging bookings and **does not delete them**. Run only on the disposable project after backup/snapshot and after the database switch has been manually enabled. It requires project-ref match and `GFLEET_STAGING_DISPOSABLE=YES`; it never reads or accepts a service-role key.

Set the following in the process environment, using staging-only values and never committing them:

```text
GFLEET_STAGING_DISPOSABLE=YES
GFLEET_STAGING_PROJECT_REF=<dashboard project ref>
GFLEET_STAGING_SUPABASE_URL=https://<same project ref>.supabase.co
GFLEET_STAGING_ANON_KEY=<staging publishable or anon key>
GFLEET_STAGING_ADMIN_TOKEN=<dedicated staging admin access token>
GFLEET_STAGING_STAFF_TOKEN=<dedicated staging staff access token>
GFLEET_STAGING_CUSTOMER_A_TOKEN=<dedicated staging customer A access token>
GFLEET_STAGING_CUSTOMER_B_TOKEN=<dedicated staging customer B access token>
GFLEET_STAGING_INACTIVE_TOKEN=<Auth token whose linked profile is inactive>
GFLEET_STAGING_UNLINKED_TOKEN=<Auth token with no linked USERS profile>
GFLEET_STAGING_VEHICLE_ID=<active staging vehicle UUID>
```

Then run:

```powershell
npm run test:booking-staging
```

The suite checks real Auth/profile roles, inactive/unlinked denial, Phase 1 reads, customer A/B booking isolation, trusted one-day price, same-key replay and different-input key reuse, direct BOOKINGS REST write denial, parallel overlapping approvals (one winner/one conflict), adjacent approval, role-gated approval/pickup/return/reject/cancel, and terminal-state rejection. It prints test results only; it does not print tokens or key values. A skipped test means prerequisites were missing and is not a pass.

## Atomic history/audit failure probe

The harness validates successful transitions but does not inject a database failure. To verify rollback in staging, use a controlled temporary trigger. This probe requires a real customer request through the API and an owner SQL Editor session. Keep the probe window short; it intentionally makes booking audit inserts fail for the duration.

1. Enable both switches in disposable staging as above.
2. Add the temporary trigger from SQL Editor:

   ```sql
   CREATE OR REPLACE FUNCTION private.gfleet_staging_abort_booking_audit()
   RETURNS trigger
   LANGUAGE plpgsql
   SET search_path = ''
   AS $$
   BEGIN
     IF NEW.entity_type = 'BOOKINGS' THEN
       RAISE EXCEPTION 'staging atomicity probe';
     END IF;
     RETURN NEW;
   END;
   $$;

   CREATE TRIGGER gfleet_staging_abort_booking_audit
   BEFORE INSERT ON public."AUDIT_LOGS"
   FOR EACH ROW EXECUTE FUNCTION private.gfleet_staging_abort_booking_audit();
   ```

3. Through authenticated `POST /api/bookings`, send a valid one-day staging booking with a fresh `Idempotency-Key`; expect a generic 502. No SQL details should be returned.
4. In SQL Editor, substitute the same non-secret idempotency key used in the request and verify zero booking rows:

   ```sql
   SELECT count(*) AS booking_rows
   FROM public."BOOKINGS"
   WHERE idempotency_key = '<same staging probe key>';
   ```

   Expected `booking_rows=0`. Since `BOOKING_STATUS_HISTORY.booking_id` is a foreign key to the absent booking, there must be no related history row. This confirms the failed audit insert rolled back both the booking and its initial history insert.
5. Drop the trigger and function immediately:

   ```sql
   DROP TRIGGER gfleet_staging_abort_booking_audit ON public."AUDIT_LOGS";
   DROP FUNCTION private.gfleet_staging_abort_booking_audit();
   ```

6. Retry the same request/key; it should create one Pending booking and one initial history/audit record. Query only counts/status as the staging database owner:

   ```sql
   SELECT b.booking_status, count(*) AS booking_rows,
          (SELECT count(*) FROM public."BOOKING_STATUS_HISTORY" h WHERE h.booking_id=b.booking_id) AS history_rows,
          (SELECT count(*) FROM public."AUDIT_LOGS" a WHERE a.entity_type='BOOKINGS' AND a.entity_id=b.booking_id::text) AS audit_rows
   FROM public."BOOKINGS" b
   WHERE b.idempotency_key = '<same staging probe key>'
   GROUP BY b.booking_id,b.booking_status;
   ```

   Expected: one `Pending` row, one history row, and one audit row. Do not return customer PII.

For post-run status/history/audit consistency in an isolated stage, this aggregate returns only status/counts:

```sql
SELECT b.booking_status,
       count(DISTINCT b.booking_id) AS bookings,
       count(DISTINCT h.history_id) AS history_rows,
       count(DISTINCT a.audit_id) AS audit_rows
FROM public."BOOKINGS" b
LEFT JOIN public."BOOKING_STATUS_HISTORY" h ON h.booking_id=b.booking_id
LEFT JOIN public."AUDIT_LOGS" a ON a.entity_type='BOOKINGS' AND a.entity_id=b.booking_id::text
WHERE b.created_at >= (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila') - INTERVAL '1 hour'
GROUP BY b.booking_status
ORDER BY b.booking_status;
```

Because the staging project must be disposable and isolated, the one-hour window should contain only this acceptance run. Compare its row counts and transitions against the test output; investigate any mismatch before cleanup/reset.

Do not attempt this probe in production. If the audit table has an existing insert trigger, stop and redesign the probe rather than stacking unknown trigger behavior.

## Concurrent approval and result inspection

The Node suite sends two overlapping approval requests concurrently using the same staff token. Expected: exactly one HTTP 200 and one sanitized HTTP 409; the exclusion constraint must prevent two approved/active overlapping rows even if the precheck races. For independent SQL inspection in staging after the harness:

```sql
SELECT a.booking_id AS first_booking, b.booking_id AS second_booking,
       a.booking_status AS first_status, b.booking_status AS second_status
FROM public."BOOKINGS" a
JOIN public."BOOKINGS" b ON a.vehicle_id = b.vehicle_id AND a.booking_id < b.booking_id
 AND pg_catalog.tsrange(a.start_date,a.end_date,'[)') && pg_catalog.tsrange(b.start_date,b.end_date,'[)')
WHERE a.booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status)
  AND b.booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status);
```

Expected: zero rows. Inspect `BOOKING_STATUS_HISTORY` and `AUDIT_LOGS` as the staging owner and confirm each successful state change has exactly one matching history and audit event, with profile `user_id` actor; do not query or export names/emails.

## Exact current blockers

- The provided staging API key type is unverified and was not stored or used. The local file has the staging URL/ref and disabled feature flag, but no key or dedicated test-account tokens.
- No database CLI/client is installed, and no Supabase database plugin/tool is available.
- Owner approval of provisional booking rules remains required. Confirm the Dashboard project ref before any SQL; the target is owner-designated but not independently verified by this session.
- There are no executed PostgreSQL catalog, migration, HTTP integration, concurrency, rollback, or direct-write denial results yet.
- The `.env.server` file was not read for values or used. The isolated staging file is ignored by Git; test tokens and a fixture vehicle still need to be supplied locally.

Until these are resolved, report staging verification as **NOT RUN**, not passed; leave both booking switches disabled.
