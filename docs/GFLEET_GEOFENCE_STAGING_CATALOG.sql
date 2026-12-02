-- G-FLEET geofence staging preflight — READ ONLY
-- Run against the Supabase STAGING project only. No DDL or DML.
-- Share schema metadata only. Do not paste any data rows or secrets.

-- 1. Verified column names/types/nullability/defaults.
SELECT table_schema, table_name, ordinal_position, column_name,
       data_type, udt_name, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND upper(table_name) IN ('GEOFENCE', 'GEOFENCE_VEHICLES',
      'GEOFENCE_EVENTS', 'FLEET_ALERTS', 'NOTIFICATIONS',
      'VEHICLE', 'BOOKINGS', 'TELEMETRY_LOGS', 'USERS')
ORDER BY table_name, ordinal_position;

-- 2. Primary/unique/foreign/check constraints and definitions.
SELECT c.relname AS table_name, con.conname AS constraint_name,
       con.contype AS constraint_type,
       pg_get_constraintdef(con.oid) AS definition
FROM pg_constraint con
JOIN pg_class c ON c.oid = con.conrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND upper(c.relname) IN ('GEOFENCE', 'GEOFENCE_VEHICLES',
      'GEOFENCE_EVENTS', 'FLEET_ALERTS', 'NOTIFICATIONS',
      'VEHICLE', 'BOOKINGS', 'TELEMETRY_LOGS', 'USERS')
ORDER BY c.relname, con.conname;

-- 3. Row level security flags.
SELECT c.relname AS table_name, c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS force_rls
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
  AND upper(c.relname) IN ('GEOFENCE', 'GEOFENCE_VEHICLES',
      'GEOFENCE_EVENTS', 'FLEET_ALERTS', 'NOTIFICATIONS',
      'VEHICLE', 'BOOKINGS', 'TELEMETRY_LOGS', 'USERS')
ORDER BY c.relname;

-- 4. RLS policy definitions for each table.
SELECT tablename, policyname, roles, cmd, qual, with_check
FROM pg_policies WHERE schemaname = 'public'
  AND upper(tablename) IN ('GEOFENCE', 'GEOFENCE_VEHICLES',
      'GEOFENCE_EVENTS', 'FLEET_ALERTS', 'NOTIFICATIONS',
      'VEHICLE', 'BOOKINGS', 'TELEMETRY_LOGS', 'USERS')
ORDER BY tablename, policyname;

-- 5. Table indexes.
SELECT tablename, indexname, indexdef
FROM pg_indexes WHERE schemaname = 'public'
  AND upper(tablename) IN ('GEOFENCE', 'GEOFENCE_VEHICLES',
      'GEOFENCE_EVENTS', 'FLEET_ALERTS', 'NOTIFICATIONS',
      'VEHICLE', 'BOOKINGS', 'TELEMETRY_LOGS', 'USERS')
ORDER BY tablename, indexname;

-- 6. Existing non-internal triggers.
SELECT event_object_table AS table_name, trigger_name,
       event_manipulation, action_timing, action_statement
FROM information_schema.triggers
WHERE event_object_schema = 'public'
  AND upper(event_object_table) IN ('GEOFENCE', 'GEOFENCE_VEHICLES',
      'GEOFENCE_EVENTS', 'FLEET_ALERTS', 'NOTIFICATIONS',
      'VEHICLE', 'BOOKINGS', 'TELEMETRY_LOGS', 'USERS')
ORDER BY event_object_table, trigger_name;

-- 7. Effective table grants visible to the SQL executor.
SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND upper(table_name) IN ('GEOFENCE', 'GEOFENCE_VEHICLES',
      'GEOFENCE_EVENTS', 'FLEET_ALERTS', 'NOTIFICATIONS',
      'VEHICLE', 'BOOKINGS', 'TELEMETRY_LOGS', 'USERS')
ORDER BY table_name, grantee, privilege_type;
