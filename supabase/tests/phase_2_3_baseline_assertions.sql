-- READ ONLY baseline status assertions. Run only in the selected staging SQL
-- Editor after applying an owner-reviewed complete baseline. NOT a migration.
-- Returns PASS/FAIL rows; it does not inspect or emit application-row contents.

WITH required(table_name) AS (
  SELECT unnest(ARRAY[
    'USERS','VEHICLE','BOOKINGS','TELEMETRY_LOGS','GEOFENCE',
    'EMERGENCY_ALERTS','FLEET_ALERTS','NOTIFICATIONS','MESSAGES',
    'BOOKING_STATUS_HISTORY','VEHICLE_ACTIVITY_LOGS','GEOFENCE_EVENTS',
    'GEOFENCE_VEHICLES','AUDIT_LOGS'
  ])
), table_check AS (
  SELECT 'all_14_public_tables_exist' AS check_name,
         CASE WHEN count(c.oid)=14 THEN 'PASS' ELSE 'FAIL' END AS result,
         format('found %s of 14',count(c.oid)) AS details
  FROM required r LEFT JOIN pg_catalog.pg_class c
    ON c.relnamespace='public'::regnamespace AND c.relname=r.table_name
   AND c.relkind IN ('r','p')
), link_check AS (
  SELECT 'auth_uuid_link_column_and_fk' AS check_name,
         CASE WHEN EXISTS (
           SELECT 1 FROM pg_catalog.pg_attribute a
           WHERE a.attrelid='public."USERS"'::regclass AND a.attname='auth_user_id'
             AND a.atttypid='uuid'::regtype AND a.attnum>0 AND NOT a.attisdropped
         ) AND EXISTS (
           SELECT 1 FROM pg_catalog.pg_constraint c
           WHERE c.conrelid='public."USERS"'::regclass AND c.contype='f'
             AND pg_catalog.pg_get_constraintdef(c.oid) ILIKE '%FOREIGN KEY (auth_user_id) REFERENCES auth.users(id)%'
         ) AND EXISTS (
           SELECT 1 FROM pg_catalog.pg_index i
           JOIN pg_catalog.pg_class x ON x.oid=i.indexrelid
           WHERE i.indrelid='public."USERS"'::regclass AND i.indisunique AND i.indisvalid
             AND x.relname='users_auth_user_id_unique'
         ) THEN 'PASS' ELSE 'FAIL' END AS result,
         'Column/FK/unique index only; no identity rows are inspected' AS details
), booking_link_check AS (
  SELECT 'bookings_customer_profile_fk' AS check_name,
         CASE WHEN EXISTS (
           SELECT 1 FROM pg_catalog.pg_constraint c
           WHERE c.conrelid='public."BOOKINGS"'::regclass AND c.contype='f'
             AND pg_catalog.pg_get_constraintdef(c.oid) ILIKE '%FOREIGN KEY (customer_id) REFERENCES "USERS"(user_id)%'
         ) THEN 'PASS' ELSE 'FAIL' END AS result,
         'Requires public BOOKINGS.customer_id to reference public USERS.user_id' AS details
), enum_check AS (
  SELECT 'booking_status_enum_labels' AS check_name,
         CASE WHEN array_agg(e.enumlabel ORDER BY e.enumsortorder) =
           ARRAY['Pending','Approved','Active','Completed','Cancelled']::text[]
           THEN 'PASS' ELSE 'FAIL' END AS result,
         COALESCE(array_to_string(array_agg(e.enumlabel ORDER BY e.enumsortorder),', '),'enum missing') AS details
  FROM pg_catalog.pg_type t JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
  LEFT JOIN pg_catalog.pg_enum e ON e.enumtypid=t.oid
  WHERE n.nspname='public' AND t.typname='rental_booking_status'
), vehicle_enum_check AS (
  SELECT 'vehicle_status_enum_labels' AS check_name,
         CASE WHEN array_agg(e.enumlabel ORDER BY e.enumsortorder) =
           ARRAY['Available','Rented','Maintainance']::text[]
           THEN 'PASS' ELSE 'FAIL' END AS result,
         COALESCE(array_to_string(array_agg(e.enumlabel ORDER BY e.enumsortorder),', '),'enum missing') AS details
  FROM pg_catalog.pg_type t JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
  LEFT JOIN pg_catalog.pg_enum e ON e.enumtypid=t.oid
  WHERE n.nspname='public' AND t.typname='status'
), rls_check AS (
  SELECT 'all_14_tables_rls_enabled' AS check_name,
         CASE WHEN count(*)=14 AND bool_and(c.relrowsecurity) THEN 'PASS' ELSE 'FAIL' END AS result,
         format('%s tables found; FORCE RLS state is reported separately',count(*)) AS details
  FROM required r JOIN pg_catalog.pg_class c
    ON c.relnamespace='public'::regnamespace AND c.relname=r.table_name
   AND c.relkind IN ('r','p')
), baseline_migration_check AS (
  SELECT 'authoritative_baseline_file_present_in_repository' AS check_name,
         'FAIL' AS result,
         'Repository currently has no complete foundational CREATE TABLE migration; catalog output and owner-approved schema source are required' AS details
)
SELECT * FROM table_check
UNION ALL SELECT * FROM link_check
UNION ALL SELECT * FROM booking_link_check
UNION ALL SELECT * FROM enum_check
UNION ALL SELECT * FROM vehicle_enum_check
UNION ALL SELECT * FROM rls_check
UNION ALL SELECT * FROM baseline_migration_check
ORDER BY check_name;

