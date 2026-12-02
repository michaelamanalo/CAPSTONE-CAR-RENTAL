-- Read-only verification. Run only after an approved migration in staging.
SELECT current_database() AS database_name, current_user AS session_role;

SELECT table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema='public' AND upper(table_name) IN
  ('GEOFENCE_EVENTS','FLEET_ALERTS','NOTIFICATIONS','GEOFENCE_NOTIFICATION_OUTBOX')
  AND column_name IN ('source','source_device_id','source_event_id','idempotency_key',
    'geofence_id','violation_type','is_provisional')
ORDER BY upper(table_name), column_name;

SELECT indexname, indexdef FROM pg_catalog.pg_indexes
WHERE schemaname='public' AND indexname IN
  ('geofence_events_idempotency_uq','fleet_alerts_geofence_event_idempotency_uq',
   'fleet_alerts_geofence_active_uq','notifications_idempotency_uq',
   'geofence_notification_outbox_pending_idx') ORDER BY indexname;

SELECT c.relname AS table_name, c.relrowsecurity AS rls_enabled
FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public' AND c.relname='GEOFENCE_NOTIFICATION_OUTBOX';

SELECT p.proname, pg_catalog.pg_get_function_identity_arguments(p.oid) AS arguments,
       pg_catalog.has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
       pg_catalog.has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute,
       pg_catalog.has_function_privilege('service_role',p.oid,'EXECUTE') AS service_role_execute
FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public' AND p.proname IN ('gfleet_geofence_process_observation',
  'gfleet_geofence_incident_list','gfleet_geofence_incident_acknowledge') ORDER BY p.proname;

SELECT singleton, enabled, enabled IS FALSE AS enabled_is_false FROM private.gfleet_geofence_settings;
SELECT count(*) AS ambiguous_active_booking_vehicles
FROM (SELECT vehicle_id FROM public."BOOKINGS"
      WHERE booking_status::text='Active' AND actual_return_at IS NULL
      GROUP BY vehicle_id HAVING count(*) > 1) q;
