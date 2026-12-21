-- G-FLEET Phase 2 staging catalog export — READ ONLY.
-- Intended target: operational staging project aoeyobbowvqcqaspeskj.
-- This file contains SELECTs and a read-only DO block only. It does not read
-- application rows, customer details, telemetry, credentials, or secrets.
-- Before running in the Supabase SQL Editor, visually verify the selected
-- project ref in the dashboard. The server cannot expose the project ref as a
-- universally available SQL identity field, so compare that dashboard ref with
-- the expected ref printed in the first result.
-- Export results are schema/security metadata. Store them owner-only and inspect
-- function source for any accidental inline secrets before sharing.

-- 1. Operator target assertion and database instance context. Confirm the
-- dashboard project ref is exactly the expected value before continuing.
SELECT 'aoeyobbowvqcqaspeskj'::text AS expected_project_ref,
       current_database() AS database_name,
       current_user AS session_role,
       inet_server_addr()::text AS server_address,
       current_setting('server_version') AS server_version,
       current_setting('application_name', true) AS application_name;

-- 2. Supabase migration ledger metadata only. `statements` and all other
-- migration SQL/body columns are deliberately excluded.
DO $migration_ledger$
DECLARE
  v_ledger regclass := pg_catalog.to_regclass('supabase_migrations.schema_migrations');
  v_versions jsonb;
BEGIN
  IF v_ledger IS NULL THEN
    RAISE NOTICE 'MIGRATION_LEDGER: supabase_migrations.schema_migrations is absent';
  ELSE
    EXECUTE $query$
      SELECT coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'version', to_jsonb(m)->'version',
        'name', to_jsonb(m)->'name',
        'inserted_at', to_jsonb(m)->'inserted_at',
        'hash', to_jsonb(m)->'hash',
        'id', to_jsonb(m)->'id'
      )) ORDER BY coalesce(to_jsonb(m)->>'version', to_jsonb(m)->>'id')), '[]'::jsonb)
      FROM supabase_migrations.schema_migrations AS m
    $query$ INTO v_versions;
    RAISE NOTICE 'MIGRATION_LEDGER_METADATA: %', v_versions;
  END IF;
END
$migration_ledger$;

-- 3. Relevant base/additive table column names, types, defaults, and nullability.
SELECT n.nspname AS schema_name, c.relname AS table_name,
       a.attnum AS ordinal_position, a.attname AS column_name,
       pg_catalog.format_type(a.atttypid,a.atttypmod) AS column_type,
       a.attnotnull AS not_null,
       pg_catalog.pg_get_expr(d.adbin,d.adrelid) AS default_expression
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
JOIN pg_catalog.pg_attribute a ON a.attrelid=c.oid
LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid=c.oid AND d.adnum=a.attnum
WHERE n.nspname IN ('public','private')
  AND c.relname IN (
    'BOOKINGS','VEHICLE','USERS','AUDIT_LOGS','BOOKING_STATUS_HISTORY',
    'GEOFENCE','GEOFENCE_EVENTS','GEOFENCE_VEHICLES',
    'gfleet_engine_settings','gfleet_booking_engine_settings',
    'gfleet_booking_geofence_settings','gfleet_booking_boundary_candidates',
    'BOOKING_GEOFENCE_ASSIGNMENTS','BOOKING_GEOFENCE_EVENTS'
  )
  AND a.attnum>0 AND NOT a.attisdropped
ORDER BY n.nspname,c.relname,a.attnum;

-- 4. Lifecycle, booking/staff, authorization, and geofence function definitions
-- and security metadata. Function source is required to compare wrappers and to
-- preserve the exact pre-deployment pickup/return/cancel recovery definitions.
SELECT n.nspname AS schema_name, p.proname AS function_name,
       pg_catalog.pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_catalog.pg_get_function_arguments(p.oid) AS declared_arguments_and_defaults,
       p.pronargdefaults AS default_argument_count,
       pg_catalog.pg_get_function_result(p.oid) AS result_type,
       l.lanname AS language, p.prosecdef AS security_definer,
       p.provolatile AS volatility, p.proowner::regrole::text AS owner,
       p.proconfig AS function_settings,
       coalesce(array_agg(
         CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END
         || ':' || acl.privilege_type
         || CASE WHEN acl.is_grantable THEN ':grantable' ELSE '' END
         ORDER BY CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END,
                  acl.privilege_type
       ) FILTER (WHERE acl.grantee IS NOT NULL),ARRAY[]::text[]) AS execute_acl,
       pg_catalog.md5(pg_catalog.pg_get_functiondef(p.oid)) AS function_definition_md5,
       pg_catalog.md5(p.prosrc) AS function_body_md5,
       pg_catalog.pg_get_functiondef(p.oid) AS definition
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
JOIN pg_catalog.pg_language l ON l.oid=p.prolang
CROSS JOIN LATERAL pg_catalog.aclexplode(coalesce(p.proacl,pg_catalog.acldefault('f',p.proowner))) acl
LEFT JOIN pg_catalog.pg_roles grantee ON grantee.oid=acl.grantee
WHERE n.nspname IN ('public','private')
  AND (p.proname IN (
    'gfleet_booking_actor','gfleet_booking_write_audit','gfleet_vehicle_eligible',
    'gfleet_booking_transition','gfleet_booking_staff_actor','gfleet_core_role'
  ) OR p.proname LIKE 'gfleet_booking_%')
GROUP BY n.nspname,p.proname,p.oid,l.lanname
ORDER BY n.nspname,p.proname,pg_catalog.pg_get_function_identity_arguments(p.oid);

-- 5. All lifecycle RPC overloads and public execution grants, including any
-- unexpected overload that could bypass the reviewed wrappers.
SELECT n.nspname AS schema_name,p.proname AS function_name,
       pg_catalog.pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       p.proowner::regrole::text AS owner,
       p.prosecdef AS security_definer,
       coalesce(array_agg(
         CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END
         || ':' || acl.privilege_type
         || CASE WHEN acl.is_grantable THEN ':grantable' ELSE '' END
         ORDER BY CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END,
                  acl.privilege_type
       ) FILTER (WHERE acl.grantee IS NOT NULL),ARRAY[]::text[]) AS privileges
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(coalesce(p.proacl,pg_catalog.acldefault('f',p.proowner))) acl
LEFT JOIN pg_catalog.pg_roles grantee ON grantee.oid=acl.grantee
WHERE p.proname IN (
  'gfleet_booking_pickup','gfleet_booking_return','gfleet_booking_cancel',
  'gfleet_booking_transition','gfleet_booking_approve','gfleet_booking_reject',
  'gfleet_booking_staff_list','gfleet_booking_staff_detail','gfleet_booking_create_staff',
  'gfleet_booking_customer_create','gfleet_booking_customer_search','gfleet_booking_engine_status'
)
GROUP BY n.nspname,p.proname,p.oid
ORDER BY n.nspname,p.proname,pg_catalog.pg_get_function_identity_arguments(p.oid);

-- 6. Relevant primary, unique, foreign-key, check, and exclusion constraints.
SELECT n.nspname AS schema_name,c.relname AS table_name,
       con.conname AS constraint_name,con.contype AS constraint_type,
       con.convalidated AS validated,con.condeferrable AS deferrable,
       pg_catalog.pg_get_constraintdef(con.oid,true) AS definition
FROM pg_catalog.pg_constraint con
JOIN pg_catalog.pg_class c ON c.oid=con.conrelid
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname IN ('public','private')
  AND c.relname IN (
    'BOOKINGS','VEHICLE','USERS','AUDIT_LOGS','BOOKING_STATUS_HISTORY',
    'GEOFENCE','GEOFENCE_EVENTS','GEOFENCE_VEHICLES',
    'gfleet_booking_engine_settings','gfleet_booking_geofence_settings',
    'gfleet_booking_boundary_candidates','BOOKING_GEOFENCE_ASSIGNMENTS','BOOKING_GEOFENCE_EVENTS'
  )
ORDER BY n.nspname,c.relname,con.conname;

-- 7. Relevant index definitions and validity/readiness flags.
SELECT n.nspname AS schema_name,t.relname AS table_name,i.relname AS index_name,
       ix.indisprimary AS primary_index,ix.indisunique AS unique_index,
       ix.indisvalid AS valid,ix.indisready AS ready,
       pg_catalog.pg_get_indexdef(ix.indexrelid) AS definition
FROM pg_catalog.pg_index ix
JOIN pg_catalog.pg_class t ON t.oid=ix.indrelid
JOIN pg_catalog.pg_class i ON i.oid=ix.indexrelid
JOIN pg_catalog.pg_namespace n ON n.oid=t.relnamespace
WHERE n.nspname IN ('public','private')
  AND t.relname IN (
    'BOOKINGS','VEHICLE','USERS','AUDIT_LOGS','BOOKING_STATUS_HISTORY',
    'GEOFENCE','GEOFENCE_EVENTS','GEOFENCE_VEHICLES',
    'gfleet_booking_engine_settings','gfleet_booking_geofence_settings',
    'gfleet_booking_boundary_candidates','BOOKING_GEOFENCE_ASSIGNMENTS','BOOKING_GEOFENCE_EVENTS'
  )
ORDER BY n.nspname,t.relname,i.relname;

-- 8. RLS enabled/forced state and table-level grants; no table rows are read.
SELECT n.nspname AS schema_name,c.relname AS table_name,
       c.relrowsecurity AS rls_enabled,c.relforcerowsecurity AS force_rls,
       c.relowner::regrole::text AS owner,
       coalesce(array_agg(
         CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END
         || ':' || acl.privilege_type
         || CASE WHEN acl.is_grantable THEN ':grantable' ELSE '' END
         ORDER BY CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END,
                  acl.privilege_type
       ) FILTER (WHERE acl.grantee IS NOT NULL),ARRAY[]::text[]) AS table_acl
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(coalesce(c.relacl,pg_catalog.acldefault('r',c.relowner))) acl
LEFT JOIN pg_catalog.pg_roles grantee ON grantee.oid=acl.grantee
WHERE n.nspname IN ('public','private')
  AND c.relname IN (
    'BOOKINGS','VEHICLE','USERS','AUDIT_LOGS','BOOKING_STATUS_HISTORY',
    'GEOFENCE','GEOFENCE_EVENTS','GEOFENCE_VEHICLES',
    'gfleet_booking_engine_settings','gfleet_booking_geofence_settings',
    'gfleet_booking_boundary_candidates','BOOKING_GEOFENCE_ASSIGNMENTS','BOOKING_GEOFENCE_EVENTS'
  ) AND c.relkind IN ('r','p')
GROUP BY n.nspname,c.relname,c.relrowsecurity,c.relforcerowsecurity,c.relowner
ORDER BY n.nspname,c.relname;

-- 9. RLS policy predicates and commands, which contain policy SQL only.
SELECT schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check
FROM pg_catalog.pg_policies
WHERE schemaname IN ('public','private')
  AND tablename IN (
    'BOOKINGS','VEHICLE','USERS','AUDIT_LOGS','BOOKING_STATUS_HISTORY',
    'GEOFENCE','GEOFENCE_EVENTS','GEOFENCE_VEHICLES',
    'gfleet_booking_engine_settings','gfleet_booking_geofence_settings',
    'gfleet_booking_boundary_candidates','BOOKING_GEOFENCE_ASSIGNMENTS','BOOKING_GEOFENCE_EVENTS'
  )
ORDER BY schemaname,tablename,policyname;

-- 10. User-defined triggers and trigger function definitions for relevant tables.
SELECT n.nspname AS schema_name,c.relname AS table_name,t.tgname AS trigger_name,
       t.tgenabled AS enabled_state,pg_catalog.pg_get_triggerdef(t.oid,true) AS trigger_definition,
       pn.nspname AS function_schema,p.proname AS function_name,
       pg_catalog.pg_get_function_identity_arguments(p.oid) AS function_arguments,
       pg_catalog.pg_get_functiondef(p.oid) AS trigger_function_definition
FROM pg_catalog.pg_trigger t
JOIN pg_catalog.pg_class c ON c.oid=t.tgrelid
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
JOIN pg_catalog.pg_proc p ON p.oid=t.tgfoid
JOIN pg_catalog.pg_namespace pn ON pn.oid=p.pronamespace
WHERE NOT t.tgisinternal
  AND n.nspname IN ('public','private')
  AND c.relname IN (
    'BOOKINGS','VEHICLE','USERS','AUDIT_LOGS','BOOKING_STATUS_HISTORY',
    'GEOFENCE','GEOFENCE_EVENTS','GEOFENCE_VEHICLES',
    'BOOKING_GEOFENCE_ASSIGNMENTS','BOOKING_GEOFENCE_EVENTS'
  )
ORDER BY n.nspname,c.relname,t.tgname;

-- 11. Relevant extension presence and namespace. This does not install anything.
SELECT e.extname AS extension_name,n.nspname AS extension_schema,
       e.extversion AS version
FROM pg_catalog.pg_extension e
JOIN pg_catalog.pg_namespace n ON n.oid=e.extnamespace
WHERE e.extname IN ('postgis','btree_gist')
ORDER BY e.extname;

-- 12. Explicit column-level grants on reviewed base and geofence tables.
SELECT n.nspname AS schema_name,c.relname AS table_name,a.attname AS column_name,
       CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END AS grantee,
       acl.privilege_type,acl.is_grantable
FROM pg_catalog.pg_attribute a
JOIN pg_catalog.pg_class c ON c.oid=a.attrelid
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(coalesce(a.attacl,ARRAY[]::pg_catalog.aclitem[])) acl
LEFT JOIN pg_catalog.pg_roles grantee ON grantee.oid=acl.grantee
WHERE n.nspname IN ('public','private')
  AND c.relname IN (
    'BOOKINGS','VEHICLE','USERS','AUDIT_LOGS','BOOKING_STATUS_HISTORY',
    'GEOFENCE','GEOFENCE_EVENTS','GEOFENCE_VEHICLES',
    'gfleet_booking_engine_settings','gfleet_booking_geofence_settings',
    'gfleet_booking_boundary_candidates','BOOKING_GEOFENCE_ASSIGNMENTS','BOOKING_GEOFENCE_EVENTS'
  ) AND a.attnum>0 AND NOT a.attisdropped
ORDER BY n.nspname,c.relname,a.attnum,grantee,acl.privilege_type;

-- 13. Role memberships affecting API and database owner permissions.
SELECT granted.rolname AS granted_role,member.rolname AS member_role,
       grantor.rolname AS grantor,am.admin_option
FROM pg_catalog.pg_auth_members am
JOIN pg_catalog.pg_roles granted ON granted.oid=am.roleid
JOIN pg_catalog.pg_roles member ON member.oid=am.member
JOIN pg_catalog.pg_roles grantor ON grantor.oid=am.grantor
WHERE granted.rolname IN ('anon','authenticated','service_role','postgres','supabase_admin')
   OR member.rolname IN ('anon','authenticated','service_role','postgres','supabase_admin')
ORDER BY granted.rolname,member.rolname;

-- 14. public/private schema usage/create grants.
SELECT n.nspname AS schema_name,n.nspowner::regrole::text AS owner,
       CASE WHEN acl.grantee=0 THEN 'PUBLIC' ELSE grantee.rolname END AS grantee,
       acl.privilege_type,acl.is_grantable
FROM pg_catalog.pg_namespace n
CROSS JOIN LATERAL pg_catalog.aclexplode(coalesce(n.nspacl,pg_catalog.acldefault('n',n.nspowner))) acl
LEFT JOIN pg_catalog.pg_roles grantee ON grantee.oid=acl.grantee
WHERE n.nspname IN ('public','private')
ORDER BY n.nspname,grantee,acl.privilege_type;
