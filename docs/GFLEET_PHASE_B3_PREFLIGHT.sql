-- Read-only staging preflight. Select the staging project in the SQL editor.
-- This script reports environment/schema/grant facts and does not mutate rows.
SELECT current_database() AS database_name, current_user AS session_role,
       current_setting('server_version') AS postgres_version;

SELECT table_name, column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema='public'
  AND upper(table_name) IN ('GEOFENCE','GEOFENCE_EVENTS','FLEET_ALERTS','NOTIFICATIONS','BOOKINGS','USERS')
ORDER BY upper(table_name), ordinal_position;

SELECT c.relname AS table_name, c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS force_rls
FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public' AND upper(c.relname) IN ('GEOFENCE_EVENTS','FLEET_ALERTS','NOTIFICATIONS');

SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema='public' AND upper(table_name) IN ('GEOFENCE_EVENTS','FLEET_ALERTS','NOTIFICATIONS')
  AND grantee IN ('anon','authenticated','service_role')
ORDER BY upper(table_name), grantee, privilege_type;

SELECT singleton, enabled FROM private.gfleet_geofence_settings;
SELECT count(*) AS ambiguous_active_booking_vehicles
FROM (SELECT vehicle_id FROM public."BOOKINGS"
      WHERE booking_status::text='Active' AND actual_return_at IS NULL
      GROUP BY vehicle_id HAVING count(*) > 1) q;
SELECT status, count(*) AS active_geofence_alerts
FROM public."FLEET_ALERTS" WHERE alert_type='geofence' AND status IN ('open','acknowledged')
GROUP BY status ORDER BY status;

-- Inspect installed RPC definitions and booking exclusion constraints separately.
SELECT n.nspname, p.proname, pg_catalog.pg_get_function_identity_arguments(p.oid) AS arguments,
       pg_catalog.pg_get_functiondef(p.oid) AS definition
FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
WHERE p.proname LIKE 'gfleet_geofence_%' OR p.proname LIKE 'gfleet_booking_%'
ORDER BY n.nspname, p.proname;
