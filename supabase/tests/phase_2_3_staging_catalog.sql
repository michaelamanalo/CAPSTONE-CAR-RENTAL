-- Read-only post-migration assertions. Run only in the disposable staging
-- Supabase SQL Editor after the versioned migration has been applied.
-- This does not validate JWTs, RPC behavior, or concurrent transactions.
DO $check$
DECLARE
  v_constraint text;
  v_extension_schema text;
  v_expected text[] := ARRAY[
    'gfleet_booking_create(uuid,timestamp without time zone,timestamp without time zone,text)',
    'gfleet_booking_availability(uuid,timestamp without time zone,timestamp without time zone)',
    'gfleet_booking_approve(uuid)',
    'gfleet_booking_reject(uuid,text)',
    'gfleet_booking_cancel(uuid,text)',
    'gfleet_booking_pickup(uuid)',
    'gfleet_booking_return(uuid)'
  ];
  v_signature text;
  v_proc record;
BEGIN
  SELECT n.nspname INTO v_extension_schema FROM pg_catalog.pg_extension e
    JOIN pg_catalog.pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='btree_gist';
  IF v_extension_schema IS DISTINCT FROM 'extensions' THEN RAISE EXCEPTION 'FAIL: btree_gist is not installed in extensions'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_opclass c JOIN pg_catalog.pg_namespace n ON n.oid=c.opcnamespace
    JOIN pg_catalog.pg_am am ON am.oid=c.opcmethod JOIN pg_catalog.pg_type t ON t.oid=c.opcintype
    WHERE n.nspname='extensions' AND c.opcname='gist_uuid_ops' AND am.amname='gist' AND t.typname='uuid'
  ) THEN RAISE EXCEPTION 'FAIL: UUID GiST opclass unavailable'; END IF;

  SELECT pg_catalog.pg_get_constraintdef(c.oid) INTO v_constraint FROM pg_catalog.pg_constraint c
    WHERE c.conrelid='public."BOOKINGS"'::regclass AND c.conname='bookings_no_approved_active_overlap'
      AND c.contype='x' AND c.convalidated;
  IF v_constraint IS NULL OR v_constraint NOT ILIKE '%tsrange(start_date, end_date%'
     OR v_constraint NOT ILIKE '%WITH &&%'
     OR v_constraint NOT ILIKE '%vehicle_id%WITH =%'
     OR v_constraint NOT ILIKE '%Approved%Active%' THEN
    RAISE EXCEPTION 'FAIL: expected validated booking exclusion constraint not found';
  END IF;

  IF (SELECT count(*) FROM private.gfleet_booking_engine_settings WHERE singleton AND NOT enabled) <> 1 THEN
    RAISE EXCEPTION 'FAIL: database booking feature switch must exist and remain disabled';
  END IF;
  IF (SELECT count(*) FROM public."BOOKINGS" WHERE idempotency_key IS NOT NULL) <> 0 THEN
    RAISE NOTICE 'Existing idempotency keys found; inspect before interpreting replay tests.';
  END IF;

  FOREACH v_signature IN ARRAY v_expected LOOP
    IF to_regprocedure('public.'||v_signature) IS NULL THEN RAISE EXCEPTION 'FAIL: missing RPC %',v_signature; END IF;
  END LOOP;
  IF (SELECT count(*) FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname='public' AND p.proname LIKE 'gfleet_booking_%') <> cardinality(v_expected) THEN
    RAISE EXCEPTION 'FAIL: unexpected public booking RPC overloads found';
  END IF;
  FOR v_proc IN
    SELECT p.oid,p.prosecdef,p.proowner,p.proconfig FROM pg_catalog.pg_proc p
      JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname LIKE 'gfleet_booking_%'
  LOOP
    IF NOT v_proc.prosecdef OR v_proc.proowner<>(SELECT oid FROM pg_catalog.pg_roles WHERE rolname='postgres')
       OR NOT (v_proc.proconfig @> ARRAY['search_path=""'])
       OR NOT (v_proc.proconfig @> ARRAY['row_security=off'])
       OR NOT pg_catalog.has_function_privilege('authenticated',v_proc.oid,'EXECUTE')
       OR pg_catalog.has_function_privilege('anon',v_proc.oid,'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: RPC ownership, definer settings, or grants mismatch for %',v_proc.oid::regprocedure;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM unnest(ARRAY['BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS']) AS names(table_name)
    JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass(pg_catalog.format('public.%I',names.table_name))
    WHERE c.relrowsecurity IS NOT TRUE OR c.relforcerowsecurity IS TRUE
  ) THEN RAISE EXCEPTION 'FAIL: expected RLS-enabled / FORCE RLS-off state differs'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='BOOKINGS' AND policyname='gfleet_bookings_read')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='USERS' AND policyname='gfleet_users_read_own')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='USERS' AND policyname='gfleet_staff_profiles_read')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='public' AND tablename='VEHICLE' AND policyname='gfleet_vehicles_read_staff') THEN
    RAISE EXCEPTION 'FAIL: Phase 1 read policy set is incomplete';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(ARRAY['BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS']) AS names(table_name)
    JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass(pg_catalog.format('public.%I',names.table_name))
    WHERE pg_catalog.has_table_privilege('anon',c.oid,'SELECT')
       OR pg_catalog.has_table_privilege('anon',c.oid,'INSERT') OR pg_catalog.has_table_privilege('anon',c.oid,'UPDATE')
       OR pg_catalog.has_table_privilege('authenticated',c.oid,'INSERT')
       OR pg_catalog.has_table_privilege('authenticated',c.oid,'UPDATE')
       OR pg_catalog.has_table_privilege('authenticated',c.oid,'DELETE')
  ) THEN RAISE EXCEPTION 'FAIL: direct table grants exceed the reviewed read-only policy'; END IF;
  IF NOT pg_catalog.has_table_privilege('authenticated','public."BOOKINGS"','SELECT')
     OR NOT pg_catalog.has_table_privilege('authenticated','public."USERS"','SELECT')
     OR NOT pg_catalog.has_table_privilege('authenticated','public."VEHICLE"','SELECT') THEN
    RAISE EXCEPTION 'FAIL: Phase 1 authenticated read grants were not preserved';
  END IF;

  RAISE NOTICE 'PASS: extension, exclusion, disabled flag, RPC security, RLS, direct-write denial, and Phase 1 grants catalog checks';
END;
$check$;
