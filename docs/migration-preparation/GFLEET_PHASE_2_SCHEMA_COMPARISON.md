# G-FLEET Phase 2 three-way schema comparison procedure

**Status:** procedure prepared; no staging/disposable database was contacted. This document compares (A) operational staging before deployment, (B) a disposable baseline with the verified booking/staff RPC prerequisites, and (C) the exact reviewed booking-geofence SQL source.

**Owner-verified staging evidence:** the database contains exactly one `public.gfleet_booking_cancel(uuid,text)` function with `p_booking_id uuid, p_reason text DEFAULT NULL::text`, one default argument, `SECURITY DEFINER`, and SQL language. This resolves the earlier signature discrepancy and matches the migration's two-argument identity. The exact body, return type, owner, function settings, ACL, and the rest of the lifecycle catalog still require comparison from the read-only export; the evidence is owner-supplied, not queried in this workspace.

The staging owner has also supplied the six helper definitions and reported their owner/security metadata. Their source comparison is recorded in [the live source capture](GFLEET_OWNER_VERIFIED_LIVE_FUNCTION_SOURCE.md) and the reconciliation report. In particular, the current `gfleet_booking_transition` differs from the historical tracked engine migration: its live contract rejects early pickup, verifies the vehicle is Available and has no other Active booking, updates vehicle status to Rented/Available, and returns actual pickup/return timestamps. The historical migration is not a valid replay or recovery source. `gfleet_core_role()` has owner-captured source but no tracked definition in the active migration baseline.

## Inputs to freeze

1. The staging owner runs [`GFLEET_PHASE_2_STAGING_READ_ONLY_CATALOG_EXPORT.sql`](GFLEET_PHASE_2_STAGING_READ_ONLY_CATALOG_EXPORT.sql) in the Supabase SQL Editor after visually confirming project ref `aoeyobbowvqcqaspeskj`. The first result prints the expected ref and database context; the operator must independently verify the dashboard header. Do not use the failed/mismatched credentials from an earlier connection attempt.
2. Run the identical export on a dedicated disposable database prepared with the same baseline identity, booking engine, staff RPCs, roles, grants, RLS, and constraints. Record its exact project ref and label the file `disposable-pre-geofence`.
3. The export reads only migration version/name metadata and schema/security catalogs. Store complete function definitions privately because those are required for recovery. Before sharing extracts broadly, check function source for accidental inline secrets. Do not export application rows.
4. Freeze the exact source with SHA-256 immediately before review:

   ```powershell
   Get-FileHash docs/GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql -Algorithm SHA256
   Get-FileHash docs/migration-preparation/20261206000200_booking_geofence_REVIEW_ONLY.sql -Algorithm SHA256
   ```

   Both paths must have the same hash. Record the hash, Git status, commit/base identifier, file byte count, and review timestamp. Any change to the SQL invalidates previous comparisons and requires new dry-run/test review.

## Compare A (staging) with B (disposable baseline)

Compare only schema/deployment metadata; booking/customer rows are out of scope.

- **Migration ledger:** compare version/name/inserted-at/hash metadata. Identify manually installed versions or missing ledger entries; do not call `supabase migration repair` to force a match.
- **Base table columns/types/defaults:** compare `BOOKINGS`, `VEHICLE`, `USERS`, `AUDIT_LOGS`, `BOOKING_STATUS_HISTORY`, `GEOFENCE`, and `GEOFENCE_EVENTS`.
- **Constraints/indexes:** verify the booking primary key, `BOOKINGS.vehicle_id -> VEHICLE.vehicle_id`, unique/overlap constraints, `GEOFENCE_EVENTS.geofence_id` UUID/non-null/legacy FK, and index validity/definitions.
- **Functions/security:** compare exact argument types/defaults, return types, language, source text, owner, `SECURITY DEFINER`, `search_path`, `row_security`, execute ACL, and overload inventory for the actor helpers, booking transaction helper, lifecycle wrappers, and staff RPCs.
- **Current transition contract:** compare staging with the owner-captured live source, not only `202611110001_booking_transaction_engine.sql`. Verify early pickup rejection, vehicle row lock and Available status requirement, no other Active booking, vehicle status updates, actual timestamp writes/JSON keys, authorization, booking history, and audit effects. Capture a current catalog-derived fingerprint and state whether it covers `pg_get_functiondef` or `prosrc`; the older MD5 is stale for this body.
- **Missing identity dependency:** include `private.gfleet_core_role()` and its reviewed source in the owner-approved baseline artifact. Its owner-reported MD5 alone does not create a reproducible, version-controlled dependency.
- **Cancellation function identity:** confirm the owner-verified sole identity `gfleet_booking_cancel(uuid,text)` and default-argument metadata in the export. The migration preflight's `to_regprocedure`, ACL, return-type/default-count, wrapper-body, replacement, owner, and grant statements all use this two-argument identity. Compare the exact live body, owner, settings, return type, and ACL before deployment; stop on any difference.
- **RLS/grants/triggers:** compare RLS enabled/forced flags, every policy predicate, table/function ACLs, and relevant user-defined triggers/trigger function source.
- **Extensions:** record `btree_gist` and PostGIS presence/schema. PostGIS absence is acceptable because the reviewed proposal uses the server-side geometry validator; no extension is installed by this procedure.

Expected result: relevant base-schema and booking/staff behavior matches. Any difference is categorized as **already deployed**, **manual drift**, **proposal-only**, or **unknown** and resolved by the staging owner before the geofence migration is considered. Do not hide differences by editing or replaying historical proposals.

## Compare C (reviewed source) with A and B

For each SQL statement in `docs/GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql`, map its precondition and expected postcondition to the catalog export and source text:

| Migration contract | Required evidence |
|---|---|
| Thin wrappers and unchanged transaction engine | Exact A/B wrapper definitions match `private.gfleet_booking_transition` calls in the preflight. Save wrapper source/ACL/hash using the recovery procedure before any deployment. Compare the live helper with the owner-captured current source, never the historical migration; the helper source/hash must remain byte-identical before and after. |
| Booking/vehicle references | A/B show booking PK and booking-to-vehicle FK; C adds only a unique `(booking_id,vehicle_id)` reference key and composite assignment FK. No booking row update is permitted. |
| Legacy geofence compatibility | A/B retain non-null `GEOFENCE_EVENTS.geofence_id` FK to `GEOFENCE`; C adds separate booking event relation and must not alter legacy rows/constraints. |
| RPC execution boundary | A/B grants match the exact wrapper contract. C revokes direct authenticated geometry registration/worker table access and exposes only the reviewed opaque candidate ID assignment RPC. |
| Default-off behavior | C creates `enabled=false`; the setting is not activated by migration. The active-booking drain guard applies only when enabling, so switch-off remains available for recovery. |
| Event concurrency | C checks event timestamp in `[activated_at,deactivated_at)`, locks vehicle -> booking -> assignment, and records the assignment's booking and vehicle identity. |
| Geometry/provider contract | C itself does not validate authoritative geometry in SQL; the server service-role registration RPC receives provider-canonical, topology-validated geometry. Direct authenticated clients cannot execute that registration RPC. |
| GPS monitoring | C separates `enabled` from worker readiness. Isolated disposable tests may create synthetic readiness only after host/ref and identity-marker checks, and must reset it on completion/failure. Live staging activation still requires a real authorized Tracksolid worker and vehicle observations; synthetic readiness is never live monitoring. |

Then inspect the SQL mechanically for every DDL/RPC/GRANT statement and confirm each has a corresponding post-deployment catalog assertion or an explicit owner sign-off. The rollback dry-run is a syntax/transaction/fingerprint check; because it rolls back, it does not produce an applied post-migration schema snapshot.

## Disposable post-migration comparison (owner-run later)

Only after separate disposable-owner authorization, apply the exact frozen source to a disposable copy with the same baseline. Run the catalog export again and label it `disposable-post-geofence`. Compare it to `disposable-pre-geofence`:

- New objects and grants must equal the DDL/RPC inventory in C.
- Existing base columns, legacy `GEOFENCE`/`GEOFENCE_EVENTS` constraints/indexes/policies/triggers and booking transaction helper definition/hash remain unchanged.
- The three public wrapper changes must match C exactly and their old definitions remain recoverable from the saved pre-export.
- Feature `enabled` is false; no booking rows or customer information were selected or rewritten.
- Geometry candidate and booking event tables have the expected keys, foreign keys, checks, privileges, RLS, and immutable snapshot trigger.

Do not apply SQL to operational staging during this comparison. No output from this document constitutes a staging deployment approval.

## Stop conditions

Stop if the dashboard project ref and URL do not match; ledger state cannot be explained; a live wrapper/helper body, owner, ACL, constraint, policy, or trigger differs unexpectedly; the original wrapper definitions were not saved; the switch is not false; or a real fresh worker is unavailable for tests that require enablement. Do not use `supabase db push`, `supabase migration repair`, or destructive cleanup.
