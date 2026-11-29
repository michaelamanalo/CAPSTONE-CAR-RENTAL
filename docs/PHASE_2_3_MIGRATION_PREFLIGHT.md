# G-FLEET Phase 2.3 — Booking Migration Preflight

**Status:** catalog evidence and review queries. No SQL in this document was executed. The supplied live findings are treated as owner-provided evidence, not independently queried evidence. Follow-up owner verification supplied enum labels, table ownership, RLS/FORCE-RLS state, and role-helper security attributes; live staging confirmation remains pending.

## Evidence classes

### Owner-supplied live findings

The owner later reported a staging inventory of 14 public application tables with expected column counts, six matching PostgreSQL enums, 44 validated constraints, 30 valid/ready indexes, five `gfleet_updated_at` triggers, two existing G-FLEET functions, six authenticated SELECT policies, and six extensions including `btree_gist` 1.7. These structural counts are not independently re-queried here. They supersede the earlier statement below that `btree_gist` was not listed; extension namespace, UUID GiST opclass, exact policy/grant state, and whether the booking migration is applied still require staging verification. Do not use this document to justify a fresh schema restore or repeat production extraction.

The owner supplied the following findings for this design:

- `BOOKINGS`: UUID key with `gen_random_uuid()` default; UUID customer/vehicle foreign keys; non-null timestamp-without-time-zone start/end; numeric non-null total; `rental_booking_status`; non-null `created_at` without a default; nullable pickup/return timestamptz, approval actor/time, rejection/cancellation reason, notes, and nullable `updated_at` default now().
- `BOOKING_STATUS_HISTORY`: UUID key default, FK booking ID, previous status text nullable, new status text not null, changed-by UUID FK to `USERS.user_id`, reason text, changed-at timestamptz default now().
- `AUDIT_LOGS`: bigint identity audit key; UUID actor FK to `USERS.user_id`; action/entity text; old/new JSONB; created-at timestamptz default now(). `audit_id` must be omitted from inserts.
- `VEHICLE`: UUID PK; integer daily rate; `status` enum; nullable `is_active`; non-null tracker ID; existing indexes/unique identifiers preserved.
- `USERS`: UUID PK; nullable `auth_user_id` with partial unique index and FK; role enum; nullable is_active.
- Exact enum value sets supplied by the owner: `rental_booking_status` = Pending, Approved, Active, Completed, Cancelled; `role` = admin, staff, customer; `status` = Available, Rented, Maintainance. Enum ordinal order was not supplied and must not be inferred.
- `NOTIFICATIONS`: existing user/booking references and notification fields, exact definitions not supplied.
- No Approved/Active overlaps and no invalid intervals; no exclusion constraint; existing B-tree index `(vehicle_id,start_date,end_date)`; booking updated-at trigger exists; no status-history trigger; `pgcrypto` installed. Earlier findings did not list `btree_gist`; a later staging inventory reports it at version 1.7.
- All six tables have RLS enabled and FORCE RLS disabled; their owner is `postgres`. `BOOKINGS` has authenticated SELECT only and no direct writes. `AUDIT_LOGS`, `BOOKING_STATUS_HISTORY`, `NOTIFICATIONS`, `USERS`, and `VEHICLE` reportedly have table-level SELECT/INSERT/UPDATE grants to anon and authenticated; no DELETE was reported. Supporting tables have no listed RLS policies. Existing policy names are `gfleet_bookings_read`, `gfleet_staff_profiles_read`, `gfleet_users_read_own`, and `gfleet_vehicles_read_staff`. `private.gfleet_core_role()` is reported SECURITY DEFINER, owned by postgres, fixed empty search path, active-profile/Auth UUID resolver; authenticated can execute and anon cannot.

These facts substantially narrow the design, but the live catalog has not been queried in this work. Exact policy predicates, extension install privilege/namespace/opclass, complete notification columns, migration ledger state, and full inherited/default grants still require staging preflight.

### Verified repository facts

- Existing migration files are the Auth UUID proposal [202611090001_users_auth_uuid_link.sql](../supabase/migrations/202611090001_users_auth_uuid_link.sql), reviewed role RLS proposal [202611090002_reviewed_rls_role_policies.sql](../supabase/migrations/202611090002_reviewed_rls_role_policies.sql), and core-read RLS proposal [202611090003_core_read_rls.sql](../supabase/migrations/202611090003_core_read_rls.sql). They do not implement booking mutations.
- Both RLS proposals define public `gfleet_current_user_profile_id()` / `gfleet_current_app_role()` helpers, unlike the owner-reported live helper `private.gfleet_core_role()`. Migration 002 also defines admin updates to USERS/VEHICLE and staff emergency-alert updates. Migration 003 revokes broad client grants across many tables and rebuilds core grants. Neither is a safe replay against the owner-reported current catalog without explicit reconciliation.
- The Phase 1 Node API uses the caller JWT plus anon/publishable key. Current `server.js` also contains opt-in booking API routes and RPC forwarding guarded by `BOOKING_ENGINE_ENABLED`; it has no service-role booking path.

## Read-only enum and helper preflight

Run with an authorized database-owner session. Save results, and compare them with the exact expected labels in the approved rules. This is read-only.

```sql
-- Exact enum labels and sort order for the named booking/role/vehicle types.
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

-- Confirm column-to-type mapping, not merely that enum types exist.
SELECT c.relname AS table_name,
       a.attname AS column_name,
       tn.nspname AS type_schema,
       t.typname AS type_name,
       format_type(a.atttypid, a.atttypmod) AS formatted_type,
       a.attnotnull AS not_null,
       pg_get_expr(d.adbin, d.adrelid) AS default_expr
FROM pg_attribute AS a
JOIN pg_class AS c ON c.oid = a.attrelid
JOIN pg_namespace AS n ON n.oid = c.relnamespace
JOIN pg_type AS t ON t.oid = a.atttypid
JOIN pg_namespace AS tn ON tn.oid = t.typnamespace
LEFT JOIN pg_attrdef AS d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
WHERE n.nspname = 'public'
  AND c.relname IN ('BOOKINGS','VEHICLE','USERS')
  AND a.attname IN ('booking_status','role','status','start_date','end_date','vehicle_id','is_active','auth_user_id')
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY c.relname, a.attnum;

-- Discover exact private helper signatures, owner, security mode, configuration,
-- and definition. This avoids assuming gfleet_core_role() has no arguments.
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

-- Confirm helper schema access and role ownership context separately.
SELECT r.rolname, r.rolsuper, r.rolbypassrls, r.rolcanlogin,
       has_schema_privilege(r.rolname, 'private', 'USAGE') AS private_schema_usage
FROM pg_roles AS r
WHERE r.rolname IN ('anon','authenticated','service_role','postgres');
```

**Block condition:** before applying the migration in staging, query the live catalog and confirm the owner-supplied enum sets and `private.gfleet_core_role()` signature/result/body, missing/inactive/duplicate-link behavior, execute grants, owner, and schema privileges. The migration also asserts several of these conditions, but an assertion is not evidence that staging preflight was reviewed. Every RPC resolves the active `USERS` profile by `auth.uid()` and records `USERS.user_id`; it must not rely on email.

## Read-only structure, extension, policy, and grant checks

```sql
-- All relevant column types, defaults and nullability.
SELECT table_name, ordinal_position, column_name, data_type, udt_schema, udt_name,
       is_nullable, column_default, numeric_precision, numeric_scale
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY table_name, ordinal_position;

-- Constraints, inbound/outbound FKs, and validation state.
SELECT conrelid::regclass AS table_name, conname, contype,
       confrelid::regclass AS referenced_table, convalidated,
       pg_get_constraintdef(oid, true) AS definition
FROM pg_constraint
WHERE connamespace = 'public'::regnamespace
  AND (conrelid IN ('public."BOOKINGS"'::regclass,'public."VEHICLE"'::regclass,
                    'public."USERS"'::regclass,'public."BOOKING_STATUS_HISTORY"'::regclass,
                    'public."AUDIT_LOGS"'::regclass,'public."NOTIFICATIONS"'::regclass)
       OR confrelid IN ('public."BOOKINGS"'::regclass,'public."VEHICLE"'::regclass,
                        'public."USERS"'::regclass,'public."BOOKING_STATUS_HISTORY"'::regclass,
                        'public."AUDIT_LOGS"'::regclass,'public."NOTIFICATIONS"'::regclass))
ORDER BY table_name::text, conname;

-- Current indexes and table ownership/RLS mode.
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY tablename,indexname;
SELECT c.oid::regclass AS table_name, pg_get_userbyid(c.relowner) AS owner_name,
       c.relrowsecurity AS rls_enabled, c.relforcerowsecurity AS force_rls
FROM pg_class AS c JOIN pg_namespace AS n ON n.oid=c.relnamespace
WHERE n.nspname='public' AND c.relname IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS');

-- Full policies and exact effective role grants; do not rely on policy names alone.
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname='public'
  AND tablename IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY tablename,policyname;
SELECT grantee, table_name, privilege_type, is_grantable
FROM information_schema.role_table_grants
WHERE table_schema='public'
  AND table_name IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY table_name,grantee,privilege_type;
SELECT grantee, table_name, column_name, privilege_type, is_grantable
FROM information_schema.column_privileges
WHERE table_schema='public'
  AND table_name IN ('BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS')
ORDER BY table_name,grantee,column_name,privilege_type;

-- Extensions and GiST operator classes. The owner later reported btree_gist
-- 1.7; extension schema and UUID opclass still need live staging verification.
SELECT e.extname, e.extversion, n.nspname AS extension_schema,
       pg_get_userbyid(e.extowner) AS extension_owner
FROM pg_extension AS e JOIN pg_namespace AS n ON n.oid=e.extnamespace
WHERE e.extname IN ('pgcrypto','btree_gist');
SELECT n.nspname AS opclass_schema, o.opcname, a.amname,
       format_type(o.opcintype,NULL) AS input_type
FROM pg_opclass AS o
JOIN pg_am AS a ON a.oid=o.opcmethod
JOIN pg_namespace AS n ON n.oid=o.opcnamespace
WHERE a.amname='gist' AND o.opcintype='uuid'::regtype;

-- Relevant triggers and their called functions.
SELECT c.oid::regclass AS table_name, t.tgname,
       pg_get_triggerdef(t.oid,true) AS trigger_definition,
       p.oid::regprocedure AS function_signature,
       pg_get_functiondef(p.oid) AS function_definition
FROM pg_trigger AS t
JOIN pg_class AS c ON c.oid=t.tgrelid
JOIN pg_namespace AS n ON n.oid=c.relnamespace
JOIN pg_proc AS p ON p.oid=t.tgfoid
WHERE n.nspname='public' AND NOT t.tgisinternal
  AND c.relname IN ('BOOKINGS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS','VEHICLE','USERS')
ORDER BY table_name::text,t.tgname;
```

## Data-only preflight checks

Run in the existing staging project using a read-only SQL Editor session; these queries read no customer names/emails. Compare enum values with the owner-supplied sets above. Do not repeat production extraction.

```sql
-- Invalid or zero/negative booking intervals; expected zero rows.
SELECT count(*) AS invalid_interval_count
FROM public."BOOKINGS"
WHERE start_date >= end_date;

-- Existing Approved/Active overlaps; expected zero pairs before exclusion DDL.
SELECT count(*) AS overlapping_pair_count
FROM public."BOOKINGS" AS a
JOIN public."BOOKINGS" AS b
  ON a.vehicle_id=b.vehicle_id AND a.booking_id < b.booking_id
 AND tsrange(a.start_date,a.end_date,'[)') && tsrange(b.start_date,b.end_date,'[)')
WHERE a.booking_status::text IN ('Approved','Active')
  AND b.booking_status::text IN ('Approved','Active');

-- Current key/identity duplicate aggregates; expected zero duplicate Auth UUIDs.
SELECT count(*) AS duplicate_auth_uuid_groups
FROM (SELECT auth_user_id FROM public."USERS"
      WHERE auth_user_id IS NOT NULL GROUP BY auth_user_id HAVING count(*) > 1) AS d;

-- Before the proposed key is added, verify no similarly named column or index exists.
SELECT column_name, data_type
FROM information_schema.columns
WHERE table_schema='public' AND table_name='BOOKINGS' AND column_name='idempotency_key';
SELECT indexname,indexdef FROM pg_indexes
WHERE schemaname='public' AND tablename='BOOKINGS' AND indexname='bookings_customer_idempotency_key_unique';
```

**Block condition:** overlaps, invalid intervals, duplicate identity links, missing support columns, conflicting index/function/policy names, or unreviewed grant/policy differences stop migration drafting. Resolve through an approved data-specific plan; do not silently repair live rows.
