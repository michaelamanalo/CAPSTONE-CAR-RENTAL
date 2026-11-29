-- READ ONLY catalog inventory for the G-FLEET staging baseline.
-- Run manually in the designated staging SQL Editor (and, if authorized,
-- against a schema-only source snapshot). This is NOT a migration.
-- No application rows or secrets are selected.

-- 1) Required public tables and exact columns/types/nullability/defaults.
WITH required(table_name) AS (
  SELECT unnest(ARRAY[
    'USERS','VEHICLE','BOOKINGS','TELEMETRY_LOGS','GEOFENCE',
    'EMERGENCY_ALERTS','FLEET_ALERTS','NOTIFICATIONS','MESSAGES',
    'BOOKING_STATUS_HISTORY','VEHICLE_ACTIVITY_LOGS','GEOFENCE_EVENTS',
    'GEOFENCE_VEHICLES','AUDIT_LOGS'
  ])
)
SELECT r.table_name,
       a.attnum AS ordinal_position,
       a.attname AS column_name,
       pg_catalog.format_type(a.atttypid, a.atttypmod) AS data_type,
       a.attnotnull AS not_null,
       pg_catalog.pg_get_expr(d.adbin, d.adrelid) AS default_expression,
       a.attidentity AS identity_kind,
       a.attgenerated AS generated_kind
FROM required r
LEFT JOIN pg_catalog.pg_class c
  ON c.relnamespace = 'public'::regnamespace
 AND c.relname = r.table_name
 AND c.relkind IN ('r','p')
LEFT JOIN pg_catalog.pg_attribute a
  ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped
LEFT JOIN pg_catalog.pg_attrdef d
  ON d.adrelid = a.attrelid AND d.adnum = a.attnum
ORDER BY r.table_name, a.attnum;

-- Also return columns for every public table/view, including objects not in the
-- expected 14-table list above, so extra dependencies are not silently missed.
SELECT c.relname AS object_name, c.relkind AS object_kind,
       a.attnum AS ordinal_position, a.attname AS column_name,
       pg_catalog.format_type(a.atttypid,a.atttypmod) AS data_type,
       a.attnotnull AS not_null,
       pg_catalog.pg_get_expr(d.adbin,d.adrelid) AS default_expression,
       a.attidentity AS identity_kind, a.attgenerated AS generated_kind
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
JOIN pg_catalog.pg_attribute a ON a.attrelid=c.oid
LEFT JOIN pg_catalog.pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
WHERE n.nspname='public' AND c.relkind IN ('r','p','v','m','f')
  AND a.attnum>0 AND NOT a.attisdropped
ORDER BY c.relname,a.attnum;

-- 2) Enum labels and sort order for every enum used in public tables.
SELECT tn.nspname AS type_schema, t.typname AS type_name,
       e.enumsortorder, e.enumlabel
FROM pg_catalog.pg_type t
JOIN pg_catalog.pg_namespace tn ON tn.oid=t.typnamespace
JOIN pg_catalog.pg_enum e ON e.enumtypid=t.oid
WHERE t.typtype='e'
  AND (tn.nspname IN ('public','private') OR EXISTS (
    SELECT 1 FROM pg_catalog.pg_attribute a
    JOIN pg_catalog.pg_class c ON c.oid=a.attrelid
    WHERE c.relnamespace='public'::regnamespace
      AND a.atttypid=t.oid AND a.attnum>0 AND NOT a.attisdropped
  ))
ORDER BY tn.nspname,t.typname,e.enumsortorder;

-- 3) Table relation properties and ownership.
SELECT c.relname AS table_name, owner.rolname AS owner,
       c.relkind, c.relpersistence,
       c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS force_rls
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_roles owner ON owner.oid=c.relowner
WHERE c.relnamespace='public'::regnamespace
ORDER BY c.relname;

-- 4) Primary, foreign, unique, check, exclusion and other constraints.
SELECT c.relname AS table_name, con.conname AS constraint_name,
       con.contype AS constraint_kind, con.convalidated AS validated,
       pg_catalog.pg_get_constraintdef(con.oid, true) AS definition
FROM pg_catalog.pg_constraint con
JOIN pg_catalog.pg_class c ON c.oid=con.conrelid
WHERE c.relnamespace='public'::regnamespace
ORDER BY c.relname, con.conname;

-- 5) Indexes, including unique/partial indexes and exact predicates.
SELECT c.relname AS table_name, i.relname AS index_name,
       x.indisprimary AS is_primary, x.indisunique AS is_unique,
       x.indisvalid AS is_valid, x.indisready AS is_ready,
       pg_catalog.pg_get_indexdef(x.indexrelid) AS definition
FROM pg_catalog.pg_index x
JOIN pg_catalog.pg_class c ON c.oid=x.indrelid
JOIN pg_catalog.pg_class i ON i.oid=x.indexrelid
WHERE c.relnamespace='public'::regnamespace
ORDER BY c.relname,i.relname;

-- 6) Triggers, enabled state and trigger function definitions.
SELECT c.relname AS table_name, t.tgname AS trigger_name,
       t.tgenabled AS enabled_state,
       pg_catalog.pg_get_triggerdef(t.oid, true) AS trigger_definition,
       p.oid::regprocedure AS function_signature,
       pg_catalog.pg_get_functiondef(p.oid) AS function_definition
FROM pg_catalog.pg_trigger t
JOIN pg_catalog.pg_class c ON c.oid=t.tgrelid
JOIN pg_catalog.pg_proc p ON p.oid=t.tgfoid
WHERE NOT t.tgisinternal
  AND c.relnamespace='public'::regnamespace
ORDER BY c.relname,t.tgname;

-- 7) RLS policies: complete predicates, roles, commands, permissive mode.
SELECT schemaname, tablename, policyname, permissive, roles, cmd,
       qual AS using_expression, with_check AS check_expression
FROM pg_catalog.pg_policies
WHERE schemaname='public'
ORDER BY tablename,policyname;

-- 8) Effective table and column privileges for API roles.
SELECT c.relname AS table_name, coalesce(grantee.rolname,'PUBLIC') AS role_name,
       acl.privilege_type, acl.is_grantable
FROM pg_catalog.pg_class c
CROSS JOIN LATERAL pg_catalog.aclexplode(
  coalesce(c.relacl,pg_catalog.acldefault('r',c.relowner))) acl
LEFT JOIN pg_catalog.pg_roles grantee ON grantee.oid=acl.grantee
WHERE c.relnamespace='public'::regnamespace
  AND c.relkind IN ('r','p','v','m','f')
ORDER BY c.relname,role_name,acl.privilege_type;

SELECT table_name, grantee, column_name, privilege_type, is_grantable
FROM information_schema.column_privileges
WHERE table_schema='public'
  AND table_name = ANY (ARRAY[
    'USERS','VEHICLE','BOOKINGS','TELEMETRY_LOGS','GEOFENCE',
    'EMERGENCY_ALERTS','FLEET_ALERTS','NOTIFICATIONS','MESSAGES',
    'BOOKING_STATUS_HISTORY','VEHICLE_ACTIVITY_LOGS','GEOFENCE_EVENTS',
    'GEOFENCE_VEHICLES','AUDIT_LOGS'
  ])
  AND grantee IN ('PUBLIC','anon','authenticated','service_role','postgres')
ORDER BY table_name,grantee,column_name,privilege_type;

SELECT c.relname AS table_name, a.attname AS column_name,
       coalesce(r.rolname,'PUBLIC') AS grantee,
       x.privilege_type, x.is_grantable
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_attribute a ON a.attrelid=c.oid
CROSS JOIN LATERAL pg_catalog.aclexplode(a.attacl) x
LEFT JOIN pg_catalog.pg_roles r ON r.oid=x.grantee
WHERE c.relnamespace='public'::regnamespace
  AND c.relkind IN ('r','p','v','m','f')
  AND a.attnum>0 AND NOT a.attisdropped AND a.attacl IS NOT NULL
ORDER BY c.relname,a.attnum,grantee,x.privilege_type;

-- 9) Functions in public/private referenced by migrations and security docs.
-- Function definitions can contain implementation details; review results in the
-- authorized SQL Editor and share only sanitized catalog evidence.
SELECT n.nspname AS function_schema, p.oid::regprocedure AS signature,
       owner.rolname AS owner, p.prosecdef AS security_definer,
       p.proconfig AS function_settings,
       pg_catalog.pg_get_functiondef(p.oid) AS definition
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
JOIN pg_catalog.pg_roles owner ON owner.oid=p.proowner
WHERE n.nspname IN ('public','private')
  AND (p.proname LIKE 'gfleet_%' OR p.proname IN ('auth_uid'))
ORDER BY n.nspname,p.proname,p.oid::regprocedure::text;

-- 10) Function EXECUTE privileges for API roles.
SELECT p.oid::regprocedure AS signature, grantee.rolname AS role_name,
       has_function_privilege(grantee.oid,p.oid,'EXECUTE') AS can_execute
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
CROSS JOIN pg_catalog.pg_roles grantee
WHERE n.nspname IN ('public','private')
  AND p.proname LIKE 'gfleet_%'
  AND grantee.rolname IN ('anon','authenticated','service_role','postgres')
ORDER BY p.oid::regprocedure::text,grantee.rolname;

-- 11) Extensions, operator classes and installed/available btree_gist.
SELECT e.extname, n.nspname AS extension_schema, e.extversion
FROM pg_catalog.pg_extension e
JOIN pg_catalog.pg_namespace n ON n.oid=e.extnamespace
ORDER BY e.extname;

SELECT name, default_version, installed_version
FROM pg_catalog.pg_available_extensions
WHERE name='btree_gist';

SELECT n.nspname AS opclass_schema, am.amname AS access_method,
       opc.opcname, typ.typname AS input_type
FROM pg_catalog.pg_opclass opc
JOIN pg_catalog.pg_namespace n ON n.oid=opc.opcnamespace
JOIN pg_catalog.pg_am am ON am.oid=opc.opcmethod
JOIN pg_catalog.pg_type typ ON typ.oid=opc.opcintype
WHERE opc.opcname='gist_uuid_ops' OR typ.typname IN ('uuid','tsrange')
ORDER BY n.nspname,am.amname,opc.opcname;

-- 12) Migration ledger evidence (table may be absent or managed differently).
SELECT to_regclass('supabase_migrations.schema_migrations') AS cli_migration_ledger;

-- If the relation above exists, execute this separately to avoid failing on a
-- missing schema/table. Do not manually insert ledger rows from SQL Editor.
-- SELECT version, name FROM supabase_migrations.schema_migrations ORDER BY version;

-- 13) All public schemas and relations, including views, partitions, and
-- objects omitted from the expected-table list. This makes missing/extra
-- source objects visible without reading application rows.
SELECT n.nspname AS schema_name, c.relname AS object_name,
       c.relkind AS object_kind, c.relpersistence,
       pg_catalog.pg_get_userbyid(c.relowner) AS owner,
       c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS force_rls,
       CASE WHEN c.relkind IN ('v','m')
            THEN pg_catalog.pg_get_viewdef(c.oid,true)
            ELSE NULL END AS view_definition
FROM pg_catalog.pg_class c
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public'
  AND c.relkind IN ('r','p','v','m','f')
ORDER BY n.nspname,c.relkind,c.relname;

-- 14) Every type in public/private and every type used by public columns.
-- Includes domains and composite types as well as enums (query 2).
SELECT n.nspname AS type_schema, t.typname AS type_name,
       t.typtype AS type_kind, t.typcategory AS type_category,
       t.typnotnull AS domain_not_null,
       pg_catalog.pg_get_userbyid(t.typowner) AS owner,
       pg_catalog.format_type(t.typbasetype, t.typtypmod) AS domain_base_type,
       pg_catalog.pg_get_expr(t.typdefaultbin, 0) AS domain_default,
       pg_catalog.obj_description(t.oid, 'pg_type') AS comment
FROM pg_catalog.pg_type t
JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
WHERE n.nspname IN ('public','private')
   OR EXISTS (
      SELECT 1 FROM pg_catalog.pg_attribute a
      JOIN pg_catalog.pg_class c ON c.oid=a.attrelid
      WHERE c.relnamespace='public'::regnamespace
        AND a.atttypid=t.oid AND a.attnum>0 AND NOT a.attisdropped
   )
ORDER BY n.nspname,t.typname;

SELECT tn.nspname AS type_schema, t.typname AS composite_type,
       a.attnum AS ordinal_position, a.attname AS attribute_name,
       pg_catalog.format_type(a.atttypid,a.atttypmod) AS attribute_type,
       a.attnotnull AS not_null
FROM pg_catalog.pg_type t
JOIN pg_catalog.pg_namespace tn ON tn.oid=t.typnamespace
JOIN pg_catalog.pg_class c ON c.oid=t.typrelid
JOIN pg_catalog.pg_attribute a ON a.attrelid=c.oid
WHERE t.typtype='c' AND tn.nspname IN ('public','private')
  AND a.attnum>0 AND NOT a.attisdropped
ORDER BY tn.nspname,t.typname,a.attnum;

SELECT n.nspname AS type_schema, t.typname AS type_name,
       coalesce(r.rolname,'PUBLIC') AS grantee,
       x.privilege_type, x.is_grantable
FROM pg_catalog.pg_type t
JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(
  coalesce(t.typacl,pg_catalog.acldefault('T',t.typowner))) x
LEFT JOIN pg_catalog.pg_roles r ON r.oid=x.grantee
WHERE n.nspname IN ('public','private')
ORDER BY n.nspname,t.typname,grantee,x.privilege_type;

-- 15) Sequences and ownership/default linkage. Sequence state (last_value) is
-- intentionally excluded because it can reveal production activity.
SELECT sn.nspname AS sequence_schema, s.relname AS sequence_name,
       pg_catalog.pg_get_userbyid(s.relowner) AS owner,
       format_type(q.seqtypid,NULL) AS data_type,
       q.seqstart, q.seqmin, q.seqmax, q.seqincrement,
       q.seqcycle, dep.refobjid::regclass AS owned_table,
       a.attname AS owned_column, dep.deptype AS ownership_kind
FROM pg_catalog.pg_class s
JOIN pg_catalog.pg_namespace sn ON sn.oid=s.relnamespace
JOIN pg_catalog.pg_sequence q ON q.seqrelid=s.oid
LEFT JOIN pg_catalog.pg_depend dep
  ON dep.classid='pg_class'::regclass AND dep.objid=s.oid
 AND dep.refclassid='pg_class'::regclass AND dep.deptype IN ('a','i')
LEFT JOIN pg_catalog.pg_attribute a
  ON a.attrelid=dep.refobjid AND a.attnum=dep.refobjsubid
WHERE sn.nspname='public'
ORDER BY sn.nspname,s.relname;

-- 16) All non-system functions/procedures used by public-schema objects,
-- including trigger/default dependencies and helpers in private schemas.
-- Definitions are metadata; inspect and share them only with authorized reviewers.
SELECT n.nspname AS routine_schema, p.oid::regprocedure AS signature,
       p.prokind AS routine_kind,
       pg_catalog.pg_get_userbyid(p.proowner) AS owner,
       p.prosecdef AS security_definer, p.provolatile AS volatility,
       p.proconfig AS function_settings,
       pg_catalog.pg_get_function_result(p.oid) AS result_type,
       CASE WHEN p.prokind IN ('f','p','w')
            THEN pg_catalog.pg_get_functiondef(p.oid)
            ELSE NULL END AS definition
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname NOT IN ('pg_catalog','information_schema')
  AND (n.nspname IN ('public','private') OR EXISTS (
      SELECT 1 FROM pg_catalog.pg_depend d
      JOIN pg_catalog.pg_class c ON d.refclassid='pg_class'::regclass
                                AND d.refobjid=c.oid
      WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid
        AND c.relnamespace='public'::regnamespace
  ))
ORDER BY n.nspname,p.proname,p.oid::regprocedure::text;

-- 17) Direct schema ACL entries (including PUBLIC and grant options).
SELECT n.nspname AS schema_name, coalesce(r.rolname,'PUBLIC') AS grantee,
       a.privilege_type, a.is_grantable
FROM pg_catalog.pg_namespace n
CROSS JOIN LATERAL pg_catalog.aclexplode(
  coalesce(n.nspacl,pg_catalog.acldefault('n',n.nspowner))) a
LEFT JOIN pg_catalog.pg_roles r ON r.oid=a.grantee
WHERE n.nspname IN ('public','private')
ORDER BY n.nspname,grantee,a.privilege_type;

-- 18) Effective schema privileges, routine EXECUTE grants, sequence grants, and default
-- privileges. These are needed alongside table/column grants in query 8.
SELECT n.nspname AS schema_name, r.rolname AS grantee,
       has_schema_privilege(r.oid,n.oid,'USAGE') AS can_use,
       has_schema_privilege(r.oid,n.oid,'CREATE') AS can_create
FROM pg_catalog.pg_namespace n
CROSS JOIN pg_catalog.pg_roles r
WHERE n.nspname IN ('public','private')
  AND r.rolname IN ('anon','authenticated','service_role','postgres')
ORDER BY n.nspname,r.rolname;

SELECT p.oid::regprocedure AS routine_signature,
       coalesce(r.rolname,'PUBLIC') AS grantee,
       x.privilege_type, x.is_grantable
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x
LEFT JOIN pg_catalog.pg_roles r ON r.oid=x.grantee
WHERE n.nspname NOT IN ('pg_catalog','information_schema')
  AND (n.nspname IN ('public','private') OR EXISTS (
      SELECT 1 FROM pg_catalog.pg_depend d
      JOIN pg_catalog.pg_class c ON d.refclassid='pg_class'::regclass
                                AND d.refobjid=c.oid
      WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid
        AND c.relnamespace='public'::regnamespace
  ))
ORDER BY p.oid::regprocedure::text,grantee,x.privilege_type;

SELECT s.oid::regclass AS sequence_name, coalesce(r.rolname,'PUBLIC') AS grantee,
       x.privilege_type, x.is_grantable
FROM pg_catalog.pg_class s
JOIN pg_catalog.pg_namespace n ON n.oid=s.relnamespace
CROSS JOIN LATERAL aclexplode(coalesce(s.relacl,acldefault('S',s.relowner))) x
LEFT JOIN pg_catalog.pg_roles r ON r.oid=x.grantee
WHERE s.relkind='S' AND n.nspname='public'
ORDER BY s.oid::regclass::text,grantee,x.privilege_type;

SELECT n.nspname AS schema_name, pg_catalog.pg_get_userbyid(d.defaclrole) AS owner,
       d.defaclobjtype AS object_kind,
       coalesce(r.rolname,'PUBLIC') AS grantee,
       x.privilege_type, x.is_grantable
FROM pg_catalog.pg_default_acl d
JOIN pg_catalog.pg_namespace n ON n.oid=d.defaclnamespace
CROSS JOIN LATERAL aclexplode(d.defaclacl) x
LEFT JOIN pg_catalog.pg_roles r ON r.oid=x.grantee
WHERE n.nspname IN ('public','private')
ORDER BY n.nspname,owner,d.defaclobjtype,grantee,x.privilege_type;

-- 19) Tracked dependencies of every public relation, including column-level
-- dependencies. pg_depend does not track every PL/pgSQL body reference.
SELECT pg_catalog.pg_describe_object(d.classid,d.objid,d.objsubid) AS dependent_object,
       pg_catalog.pg_describe_object(d.refclassid,d.refobjid,d.refobjsubid) AS referenced_object,
       d.deptype AS dependency_kind
FROM pg_catalog.pg_depend d
JOIN pg_catalog.pg_class c
  ON d.refclassid='pg_class'::regclass AND d.refobjid=c.oid
JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public'
ORDER BY referenced_object,dependent_object,d.deptype;

-- 20) Extension installation targets and versions (query 11 lists installed
-- extensions). This distinguishes installed extension objects from app DDL.
SELECT e.extname, e.extversion, n.nspname AS extension_schema,
       pg_catalog.pg_get_userbyid(e.extowner) AS owner,
       e.extrelocatable, e.extconfig
FROM pg_catalog.pg_extension e
JOIN pg_catalog.pg_namespace n ON n.oid=e.extnamespace
ORDER BY e.extname;

-- LIMITATIONS: SQL Editor catalog queries do not produce a lossless, directly
-- executable schema dump. In particular, extension-owned objects, foreign
-- server/user mappings, event triggers, publication/subscription settings,
-- policies/grants in schemas other than public, and dependency ordering may
-- require a reviewed schema-only pg_dump or original migration chain. Never
-- generate a baseline by treating this inventory output as executable DDL.

