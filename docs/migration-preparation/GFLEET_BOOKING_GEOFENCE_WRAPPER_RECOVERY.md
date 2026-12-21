# Booking lifecycle wrapper recovery procedure (review only)

**Purpose:** preserve a reviewed recovery path for the three public booking lifecycle wrappers replaced by the booking-geofence proposal. This procedure is a template. It has not been executed and must not be run until the staging owner approves a recovery window.

**Owner-verified cancellation identity:** operational staging has exactly one `public.gfleet_booking_cancel(uuid,text)` with arguments `p_booking_id uuid, p_reason text DEFAULT NULL::text`, one default argument, `SECURITY DEFINER`, and SQL language. The migration and this recovery procedure use the correct two-argument identity. The exact source, return type, owner, function settings, and ACL must still be captured from the read-only catalog export before deployment.

## Capture before any migration

1. Run `GFLEET_PHASE_2_STAGING_READ_ONLY_CATALOG_EXPORT.sql` against the intended staging project after manually verifying the dashboard project ref is `aoeyobbowvqcqaspeskj`.
2. Save the exact `pg_get_functiondef` outputs from section 4 for the three deployed wrapper identities as an owner-only, immutable pre-deployment artifact:
   - `public.gfleet_booking_pickup(uuid)`
   - `public.gfleet_booking_return(uuid)`
   - the sole owner-verified `public.gfleet_booking_cancel(uuid,text)` overload, including its exact default and definition.
3. From section 5, preserve each function's owner, security-definer flag and complete execute ACL. Record SHA-256 hashes of the exact function-definition text, retaining a separate file with the original output for exact restoration. Do not reconstruct source from the repository unless its hash matches the live output.
4. Preserve the owner-captured live definition and current catalog hash of `private.gfleet_booking_transition(text,uuid,text)` separately, using [the source capture](GFLEET_OWNER_VERIFIED_LIVE_FUNCTION_SOURCE.md) as the semantic reference and the read-only export as the exact catalog capture. Record whether the hash covers `pg_get_functiondef` or `prosrc`; the previously reported MD5 is stale for the current source. The old tracked `202611110001_booking_transaction_engine.sql` helper is not a recovery source; it lacks the live early-pickup, vehicle-availability/status, and timestamp-return behavior. The geofence migration must leave the live helper unchanged.
5. Save pre-deployment values for current booking/legacy geofence schema metadata and the feature switch. Do not include booking/customer rows.

Without these owner-captured definitions and hashes, wrapper recovery is not ready. The tracked booking migration source is not proof of the current staging wrapper text because those functions were manually installed and the migration ledger has not been reconciled.

## Recovery trigger and sequence

Use this only if an approved staging deployment changes lifecycle behavior and switching the feature off does not restore the required behavior.

1. Stop new booking lifecycle writes through the staging API using the owner-approved application control. Wait for in-flight pickup, return, cancel, and geofence event transactions to finish. Keep the booking engine itself enabled unless the booking owner explicitly approves otherwise.
2. Through an authenticated admin session, call `public.gfleet_booking_geofence_set_enabled(false)`. The reviewed migration now limits the Active-booking drain guard to enablement, so disabling remains available while a booking is Active. Record the returned JSON and audit event. Confirm status reports `enabled=false` and monitoring is not presented as operational.
3. Preserve the post-deployment wrapper definitions, grants, and helper hash for the incident record.
4. In one owner-approved SQL transaction, paste the exact pre-deployment definitions captured above for only the three deployed wrapper identities, including `public.gfleet_booking_cancel(uuid,text)`. Do not edit argument names, defaults, return types, language, `SECURITY DEFINER`, `search_path`, or `row_security` settings. Restore owner and function execute ACL exactly from the captured catalog output. The owner evidence says no extra cancellation overload exists; if the export contradicts this or deployment introduced any unexpected overload, stop for a separately reviewed recovery script. Do not replace or alter `private.gfleet_booking_transition`.
5. Before committing the recovery transaction, compare the restored definition hashes, owners, settings, and ACLs to the captured values. Confirm the live helper hash still matches the pre-deployment capture, `enabled=false`, no booking rows or booking-status history were rewritten by recovery, and legacy `GEOFENCE`/`GEOFENCE_EVENTS` objects are unchanged. If the helper differs, roll back this wrapper recovery and prepare a separate repair from the owner-captured live source; never restore the older repository transition snapshot.
6. Commit the recovery transaction only after the comparisons pass. If any check differs, roll back that recovery transaction and stop for database-owner review.
7. Keep additive `BOOKING_GEOFENCE_ASSIGNMENTS`, candidate, and event structures in place during recovery. Do not drop snapshots or event history. Re-enabling geofencing requires a separate review after the wrapper recovery is closed.

## Recovery transaction skeleton (not executable as written)

This skeleton intentionally omits function bodies and ACL statements. The owner must insert exact definitions and grants from the preserved catalog export. It is not safe to run with placeholders.

```sql
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';

-- INSERT EXACT captured CREATE OR REPLACE FUNCTION definition for pickup.
-- INSERT EXACT captured CREATE OR REPLACE FUNCTION definition for return.
-- INSERT EXACT captured CREATE OR REPLACE FUNCTION public.gfleet_booking_cancel(uuid,text)
-- definition, preserving p_reason text DEFAULT NULL::text.
-- Restore exact owners and execute ACLs captured before deployment.

-- Compare pg_get_functiondef(), owner, security settings and ACL to the
-- captured pre-deployment hashes before COMMIT. Raise an exception on mismatch.
-- Confirm the owner-captured live transition helper hash is unchanged. Never use
-- the historical booking migration body as its recovery definition.

COMMIT;
```

The disable call is deliberately not embedded in this SQL transaction: `auth.uid()`-based authorization must be provided by an authenticated admin RPC request, not simulated by a direct SQL Editor session. If that RPC cannot be called safely, stop and ask the database owner to restore the flag through the approved authenticated route.

## Limits

- This is a function-level recovery procedure, not an inverse migration. It leaves additive schema and its history intact.
- An exact rollback cannot be prepared from repository files alone; live staging definitions, owners, ACLs, and hashes are not in this checkout.
- No lifecycle wrapper recovery SQL has been executed.
