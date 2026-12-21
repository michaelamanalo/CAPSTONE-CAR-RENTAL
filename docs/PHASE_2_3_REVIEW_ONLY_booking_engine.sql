-- ============================================================================
-- G-FLEET PHASE 2.3 BOOKING ENGINE — REVIEW ONLY / NOT A MIGRATION TO APPLY
-- ============================================================================
-- SAFETY: This file intentionally contains only read-only SELECT statements as
-- executable SQL. Every schema/privilege/function proposal below is line-commented
-- and BLOCKED pending the owner preflight and security review. No application,
-- migration runner, Supabase CLI, or deployment automation may apply this file.
--
-- Owner-supplied schema facts are recorded in docs/PHASE_2_3_MIGRATION_PREFLIGHT.md.
-- They have not been independently queried in this task. No SQL was executed.
--
-- Required before any executable migration is authored:
-- 1) Confirm exact enum labels/schema for rental_booking_status, role, and status.
-- 2) Inspect private.gfleet_core_role() signature/body/owner/grants and prove it
--    resolves auth.uid() to exactly one active profile without email matching.
-- 3) Confirm btree_gist availability, owner-approved extension schema, UUID GiST
--    opclass schema/name, and extension installation privileges.
-- 4) Verify full live RLS predicates, force-RLS flags, inherited/default grants,
--    policies, function ownership and the updated_at trigger function.
-- 5) Approve vehicle eligibility labels, pricing precision, idempotency retention,
--    and the transaction/RPC security model.
--
-- The user-provided rules specify the existing booking labels Pending, Approved,
-- Active, Completed, Cancelled. No enum values are added or changed here.
-- ============================================================================

-- READ-ONLY PREFLIGHT: exact enum labels and order.
SELECT n.nspname AS enum_schema,
       t.typname AS enum_type,
       e.enumsortorder,
       e.enumlabel
FROM pg_type AS t
JOIN pg_enum AS e ON e.enumtypid = t.oid
JOIN pg_namespace AS n ON n.oid = t.typnamespace
WHERE n.nspname = 'public'
  AND t.typname IN ('rental_booking_status', 'role', 'status')
ORDER BY t.typname, e.enumsortorder;

-- READ-ONLY PREFLIGHT: actual columns/defaults/types used by the package.
SELECT c.relname AS table_name,
       a.attname AS column_name,
       tn.nspname AS type_schema,
       t.typname AS type_name,
       format_type(a.atttypid, a.atttypmod) AS formatted_type,
       a.attnotnull AS not_null,
       pg_get_expr(d.adbin, d.adrelid) AS default_expr,
       a.attidentity AS identity_kind
FROM pg_attribute AS a
JOIN pg_class AS c ON c.oid = a.attrelid
JOIN pg_namespace AS n ON n.oid = c.relnamespace
JOIN pg_type AS t ON t.oid = a.atttypid
JOIN pg_namespace AS tn ON tn.oid = t.typnamespace
LEFT JOIN pg_attrdef AS d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
WHERE n.nspname = 'public'
  AND c.relname IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY c.relname, a.attnum;

-- READ-ONLY PREFLIGHT: core role helper, exact signature/owner/settings/grants.
SELECT p.oid::regprocedure AS function_signature,
       pg_get_userbyid(p.proowner) AS owner_name,
       p.prosecdef AS security_definer,
       p.proconfig AS function_settings,
       pg_get_function_result(p.oid) AS result_type,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_can_execute,
       pg_get_functiondef(p.oid) AS definition
FROM pg_proc AS p
JOIN pg_namespace AS n ON n.oid = p.pronamespace
WHERE n.nspname = 'private' AND p.proname = 'gfleet_core_role';

-- READ-ONLY PREFLIGHT: table owner and RLS/force-RLS flags.
SELECT c.oid::regclass AS table_name,
       pg_get_userbyid(c.relowner) AS owner_name,
       c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS force_rls
FROM pg_class AS c
JOIN pg_namespace AS n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY c.relname;

-- READ-ONLY PREFLIGHT: all current RLS policies (names alone are insufficient).
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY tablename, policyname;

-- READ-ONLY PREFLIGHT: effective table-level grants; also inspect column grants,
-- role membership and default privileges using the accompanying preflight guide.
SELECT grantee, table_name, privilege_type, is_grantable
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY table_name, grantee, privilege_type;

-- READ-ONLY PREFLIGHT: btree_gist extension schema and UUID GiST operator classes.
SELECT e.extname, e.extversion, n.nspname AS extension_schema,
       pg_get_userbyid(e.extowner) AS extension_owner
FROM pg_extension AS e
JOIN pg_namespace AS n ON n.oid = e.extnamespace
WHERE e.extname IN ('pgcrypto','btree_gist');
SELECT n.nspname AS opclass_schema, o.opcname, a.amname,
       format_type(o.opcintype, NULL) AS input_type
FROM pg_opclass AS o
JOIN pg_am AS a ON a.oid = o.opcmethod
JOIN pg_namespace AS n ON n.oid = o.opcnamespace
WHERE a.amname = 'gist' AND o.opcintype = 'uuid'::regtype;

-- READ-ONLY PREFLIGHT: existing booking trigger definitions (including updated_at).
SELECT c.oid::regclass AS table_name,
       t.tgname,
       pg_get_triggerdef(t.oid, true) AS trigger_definition,
       p.oid::regprocedure AS function_signature,
       pg_get_functiondef(p.oid) AS function_definition
FROM pg_trigger AS t
JOIN pg_class AS c ON c.oid = t.tgrelid
JOIN pg_namespace AS n ON n.oid = c.relnamespace
JOIN pg_proc AS p ON p.oid = t.tgfoid
WHERE n.nspname = 'public'
  AND c.relname IN ('BOOKINGS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS','VEHICLE','USERS')
  AND NOT t.tgisinternal
ORDER BY table_name::text, t.tgname;

-- READ-ONLY DATA PREFLIGHT: expected zero invalid intervals and zero pairs.
SELECT count(*) AS invalid_interval_count
FROM public."BOOKINGS"
WHERE start_date >= end_date;

SELECT count(*) AS approved_active_overlap_pairs
FROM public."BOOKINGS" AS a
JOIN public."BOOKINGS" AS b
  ON a.vehicle_id = b.vehicle_id
 AND a.booking_id < b.booking_id
 AND tsrange(a.start_date, a.end_date, '[)') && tsrange(b.start_date, b.end_date, '[)')
WHERE a.booking_status::text IN ('Approved','Active')
  AND b.booking_status::text IN ('Approved','Active');

-- READ-ONLY PREFLIGHT: detect a key/index name collision before considering the
-- additive idempotency column/index shown in the blocked template below.
SELECT column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'BOOKINGS'
  AND column_name = 'idempotency_key';
SELECT indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public' AND tablename = 'BOOKINGS'
  AND indexname = 'bookings_customer_idempotency_key_unique';

-- ============================================================================
-- BLOCKED MIGRATION TEMPLATES — DO NOT UNCOMMENT/APPLY AS WRITTEN
-- All statements below are comments and are not executable. The schema/type facts
-- permit design, but extension namespace/opclass, helper security, exact role and
-- vehicle status labels, RLS force state, grants, and product approval remain open.
-- Final migration must add guarded preconditions, exact object-name collision checks,
-- a transaction strategy compatible with hosted extension operations, and review.
-- ============================================================================

-- BLOCKED A — guarded btree_gist installation proposal.
-- Owner must select/approve the target schema and install privileges. Do not assume
-- `public`, `extensions`, or the current search_path. If already installed, retain
-- its existing schema and verify that the UUID GiST opclass is present there.
-- Guarded proposal shape (schema identifier must be safely quoted by reviewed DDL):
-- DO $install_btree_gist$
-- BEGIN
--   IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname='btree_gist') THEN
--     IF current_user <> '<OWNER_APPROVED_EXTENSION_INSTALLER>' THEN
--       RAISE EXCEPTION 'BLOCKED: btree_gist installation requires approved owner';
--     END IF;
--     EXECUTE 'CREATE EXTENSION btree_gist WITH SCHEMA <OWNER_APPROVED_EXTENSION_SCHEMA>';
--   END IF;
-- END
-- $install_btree_gist$;
-- Prefer extension installation as a separate owner-reviewed step. `CREATE EXTENSION`
-- must not be attempted until the hosted platform's privilege/schema rules are known.

-- BLOCKED B — additive idempotency storage. Existing supplied BOOKINGS inventory has
-- no idempotency field. This nullable column and per-customer unique partial index are
-- justified to prevent retries from creating duplicate Pending bookings. Confirm the
-- column/index do not already exist and approve key length/retention first.
-- ALTER TABLE public."BOOKINGS" ADD COLUMN idempotency_key text;
-- CREATE UNIQUE INDEX bookings_customer_idempotency_key_unique
--   ON public."BOOKINGS" (customer_id, idempotency_key)
--   WHERE idempotency_key IS NOT NULL;
-- RPC replay semantics: same profile+key+vehicle+normalized interval returns the first
-- booking and stored total; same key with different request data -> 409
-- IDEMPOTENCY_KEY_REUSED. Concurrent same-key inserts rely on this unique index.

-- BLOCKED C — half-open Approved/Active overlap constraint. Actual columns are
-- timestamp without time zone, so tsrange is the matching range type. The UUID GiST
-- operator class must be schema-qualified using the exact catalog result. The enum
-- must be confirmed to be public.rental_booking_status with the existing labels.
-- Preflight says no current overlap pairs; repeat immediately before applying.
-- ALTER TABLE public."BOOKINGS"
--   ADD CONSTRAINT bookings_no_approved_active_overlap
--   EXCLUDE USING gist (
--     vehicle_id <VERIFIED_EXTENSION_SCHEMA>.gist_uuid_ops WITH =,
--     tsrange(start_date, end_date, '[)') WITH &&
--   )
--   WHERE (booking_status IN (
--     'Approved'::public.rental_booking_status,
--     'Active'::public.rental_booking_status
--   ));
-- If opclass/schema or enum differs, stop and revise; do not use an unqualified opclass
-- or text predicate. Keep existing btree(vehicle_id,start_date,end_date) index.

-- BLOCKED D — six narrow transaction RPC functions (no body is executable here).
-- Provisional signatures use supplied field types; confirm them and exact helper
-- semantics before emitting CREATE FUNCTION statements. Each function must be
-- SECURITY DEFINER only if required, owned by the reviewed non-login DB role, set
-- `search_path = ''`, and (only after owner/RLS review) `row_security = off` so the
-- function fails if the owner cannot safely bypass applicable RLS. Schema-qualify every
-- object, derive auth.uid(), resolve exactly
-- one active linked USERS profile, validate role/action/ownership, and return a fixed
-- projection. Do not expose arbitrary row JSON or permit a generic update payload.
--
-- create:
--   gfleet_booking_create(p_vehicle_id uuid, p_start timestamp, p_end timestamp,
--                         p_idempotency_key text)
--   Customer role only. Derive customer_id/profile actor from USERS.auth_user_id.
--   Validate start < end, minimum 1 billable day, is_active IS TRUE and the exact
--   owner-approved reservable VEHICLE.status label(s). A NULL is_active fails closed.
--   Compute ceil((end-start) / 24 hours), minimum 1, times trusted integer daily rate;
--   require final pricing/currency precision approval. Insert Pending, use database
--   UUID default, explicitly set created_at to
--   (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila'), write initial
--   BOOKING_STATUS_HISTORY (NULL -> Pending, changed_by profile user_id), and AUDIT_LOGS
--   (omit audit_id; actor_id profile user_id; JSONB old/new). Atomic rollback on failure.
--
-- approve:
--   gfleet_booking_approve(p_booking_id uuid)
--   Staff/admin from validated database role. Lock vehicle row FOR UPDATE, then
--   booking row FOR UPDATE; re-check Pending, vehicle eligibility, and current overlap.
--   Update booking_status Approved, approved_by=profile.user_id, approved_at=DB now;
--   append history Pending -> Approved and audit atomically. Exclusion violation 23P01
--   becomes sanitized BOOKING_UNAVAILABLE / HTTP 409.
--
-- reject:
--   gfleet_booking_reject(p_booking_id uuid,p_reason text)
--   Lock vehicle row then booking row. Staff/admin only, Pending -> Cancelled. Require bounded reason, set
--   rejection_reason, append history reason/new status and audit atomically.
--
-- cancel:
--   gfleet_booking_cancel(p_booking_id uuid,p_reason text DEFAULT NULL)
--   Lock vehicle row then booking row. Owning customer may cancel own Pending only; staff/admin may cancel Pending or
--   Approved under approved permission. Set Cancelled and cancellation_reason as
--   allowed, append history/audit. No Active -> Cancelled transition.
--
-- pickup:
--   gfleet_booking_pickup(p_booking_id uuid)
--   Staff/admin only, Approved -> Active. Lock vehicle then booking; set
--   actual_pickup_at from database timestamptz; append history/audit atomically.
--
-- return:
--   gfleet_booking_return(p_booking_id uuid)
--   Staff/admin only, Active -> Completed. Lock vehicle then booking; set actual_return_at from DB timestamptz;
--   append history/audit atomically. No payment fields or side effect.
--
-- In every RPC, use BOOKING_STATUS_HISTORY columns (booking_id, previous_status,
-- new_status, changed_by, reason; omit history_id/changed_at to use defaults) and
-- AUDIT_LOGS columns (actor_id, action, entity_type, entity_id, old_values, new_values;
-- omit audit_id/created_at). Verify exact remaining nullability/constraints first.
-- Do not write NOTIFICATIONS until its exact schema and delivery semantics are reviewed.
--
-- Each function must map unsupported state to 409 INVALID_TRANSITION, not-found/nonowner
-- to a non-disclosing result, and database details to generic errors. All mutation
-- commands acquire locks in consistent vehicle-then-booking order when applicable.

-- BLOCKED E — narrow grants only after capturing the live grant baseline and dependent
-- client inventory. Preserve Phase 1 authenticated SELECT. Do not use migration 003's
-- blanket REVOKE ALL pattern. Existing bookings already report authenticated SELECT
-- only; assert no direct INSERT/UPDATE/DELETE instead of changing its read policy.
-- Revoke anon SELECT/INSERT/UPDATE on USERS, VEHICLE, BOOKING_STATUS_HISTORY, AUDIT_LOGS,
-- and NOTIFICATIONS unless a documented anonymous consumer is found. Preserve the
-- required authenticated SELECT on USERS/VEHICLE and existing booking SELECT policy.
-- Revoke anon/authenticated direct INSERT/UPDATE on BOOKING_STATUS_HISTORY, AUDIT_LOGS,
-- and NOTIFICATIONS; these functions use their restricted owner privileges. For USERS
-- and VEHICLE, remove broad INSERT/UPDATE only after confirming no separately approved
-- edit consumer; this booking package does not grant profile/vehicle update capability.
-- Example shape only (do not run without exact preflight and change approval):
-- REVOKE INSERT, UPDATE ON public."BOOKING_STATUS_HISTORY", public."AUDIT_LOGS",
--   public."NOTIFICATIONS" FROM anon, authenticated;
-- REVOKE INSERT, UPDATE ON public."USERS", public."VEHICLE" FROM anon, authenticated;
-- REVOKE SELECT ON public."USERS", public."VEHICLE", public."BOOKING_STATUS_HISTORY",
--   public."AUDIT_LOGS", public."NOTIFICATIONS" FROM anon;
-- Do not revoke authenticated SELECT or alter RLS policies in this package.

-- BLOCKED F — function execute grants. Exact signatures and owner must be known first.
-- For each approved function:
-- REVOKE ALL ON FUNCTION <exact_schema>.<exact_function>(<exact_arg_types>) FROM PUBLIC, anon;
-- GRANT EXECUTE ON FUNCTION <exact_schema>.<exact_function>(<exact_arg_types>) TO authenticated;
-- Never grant EXECUTE to anon or expose the functions through a service-role shortcut.

-- END REVIEW-ONLY FILE. No executable DDL below this line.
