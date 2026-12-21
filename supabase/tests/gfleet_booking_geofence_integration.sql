-- Disposable project only. This suite commits booking transitions and requires isolated fixtures.
-- Run with psql variables documented in docs/GFLEET_BOOKING_GEOFENCE_COMPATIBILITY.md.
-- Transitions commit independently to get realistic transaction_timestamp values.
-- Synthetic GPS readiness is created only after disposable identity verification and is reset by the runner.
-- Candidate ID must have been registered by boundary search through API instance A;
-- this SQL connection exercises the persisted row from an independent session.
-- Destroy/recreate the disposable project after the suite; never run on operational staging.
\set ON_ERROR_STOP on

-- Prevent running role-changing, committed integration tests on an operational database.
CREATE TEMP TABLE gfleet_disposable_project_ref AS SELECT :'disposable_project_ref'::text AS project_ref;
DO $disposable_only$
DECLARE v_project_ref text;
BEGIN
  SELECT project_ref INTO STRICT v_project_ref FROM gfleet_disposable_project_ref;
  IF v_project_ref IN ('aoeyobbowvqcqaspeskj','jvpqereqibagkqpcjnav') THEN
    RAISE EXCEPTION 'G-FLEET integration tests refuse the operational staging and production project refs';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.gfleet_dry_run_identity
    WHERE singleton IS TRUE
      AND project_ref = (SELECT project_ref FROM gfleet_disposable_project_ref)
      AND environment = 'disposable-test'
      AND purpose = 'gfleet-booking-geofence-dry-run'
      AND is_disposable IS TRUE
  ) THEN
    RAISE EXCEPTION 'G-FLEET integration tests require the confirmed disposable project';
  END IF;
END
$disposable_only$;

-- Synthetic GPS readiness is permitted only in this identity-guarded disposable suite.
-- The runner requires gps_source_ready=false before starting and resets it on success or failure.
SET ROLE service_role;
SELECT public.gfleet_booking_geofence_worker_heartbeat(true);
RESET ROLE;

CREATE TEMP TABLE gfleet_test_ids AS
SELECT :'staff_auth_uid'::uuid AS staff_auth_uid,
       :'staff_profile_id'::uuid AS staff_profile_id,
       :'verified_candidate_id'::uuid AS verified_candidate_id,
       :'admin_auth_uid'::uuid AS admin_auth_uid,
       :'customer_auth_uid'::uuid AS customer_auth_uid,
       :'disabled_pickup_booking_id'::uuid AS disabled_booking_id,
       :'enabled_pickup_booking_id'::uuid AS enabled_booking_id,
       :'early_pickup_booking_id'::uuid AS early_booking_id,
       :'cancel_booking_id'::uuid AS cancel_booking_id;
-- These session-local fixture IDs must remain visible under the impersonated API roles.
GRANT SELECT ON gfleet_test_ids TO authenticated, service_role;

DO $preconditions$
DECLARE x record;
BEGIN
  SELECT * INTO STRICT x FROM gfleet_test_ids;
  IF (SELECT enabled FROM private.gfleet_booking_geofence_settings WHERE singleton) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'fixture must start with booking geofencing disabled';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_booking_geofence_settings
      WHERE singleton AND gps_source_ready IS TRUE
        AND gps_worker_last_seen_at>clock_timestamp()-interval '90 seconds') THEN
    RAISE EXCEPTION 'synthetic disposable-test readiness was not established';
  END IF;
  IF (SELECT count(*) FROM public."BOOKINGS" WHERE booking_id IN (x.disabled_booking_id,x.enabled_booking_id,x.early_booking_id,x.cancel_booking_id)
      AND booking_status::text='Approved') <> 4 THEN
    RAISE EXCEPTION 'four distinct Approved booking fixtures are required';
  END IF;
  IF (SELECT count(DISTINCT b.vehicle_id) FROM public."BOOKINGS" b
      JOIN public."VEHICLE" v ON v.vehicle_id=b.vehicle_id
      WHERE b.booking_id IN (x.disabled_booking_id,x.enabled_booking_id,x.early_booking_id,x.cancel_booking_id)
        AND v.status='Available'::public.status) <> 4 THEN
    RAISE EXCEPTION 'each fixture must use a distinct Available vehicle';
  END IF;
  IF (SELECT count(*) FROM public."BOOKINGS" b WHERE b.booking_id IN (x.disabled_booking_id,x.enabled_booking_id,x.cancel_booking_id)
      AND b.start_date <= (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
      AND b.end_date > (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')) <> 3
     OR NOT EXISTS (SELECT 1 FROM public."BOOKINGS" b WHERE b.booking_id=x.early_booking_id
      AND b.start_date > (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
      AND b.end_date > b.start_date) THEN
    RAISE EXCEPTION 'fixture start/end times do not match the current pickup timing contract';
  END IF;
  IF EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE booking_status::text='Active') THEN
    RAISE EXCEPTION 'disposable fixture must have no Active bookings before feature activation';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_booking_boundary_candidates c
      WHERE c.candidate_id=x.verified_candidate_id AND c.created_by=x.staff_profile_id AND c.expires_at>clock_timestamp()) THEN
    RAISE EXCEPTION 'verified candidate fixture must come from this staff profile and remain unexpired';
  END IF;
  IF pg_catalog.has_function_privilege('authenticated','public.gfleet_booking_boundary_candidate_register(jsonb,uuid)','EXECUTE')
     OR pg_catalog.has_function_privilege('anon','public.gfleet_booking_boundary_candidate_register(jsonb,uuid)','EXECUTE')
     OR to_regprocedure('public.gfleet_booking_geofence_assign(uuid,jsonb)') IS NOT NULL THEN
    RAISE EXCEPTION 'direct authenticated geometry submission is still callable';
  END IF;
END
$preconditions$;

-- Disabled pickup remains the existing authorized booking transition.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT staff_auth_uid::text FROM gfleet_test_ids),false);
SELECT public.gfleet_booking_pickup((SELECT disabled_booking_id FROM gfleet_test_ids)) AS disabled_pickup_response \gset
SELECT (:'disabled_pickup_response'::jsonb #>> '{booking,actual_pickup_at}') IS NOT NULL AS disabled_pickup_timestamp_returned \gset
\if :disabled_pickup_timestamp_returned
\else
  \echo Disabled pickup response omitted actual_pickup_at
  \quit 1
\endif
SELECT public.gfleet_booking_return((SELECT disabled_booking_id FROM gfleet_test_ids)) AS disabled_return_response \gset
SELECT (:'disabled_return_response'::jsonb #>> '{booking,actual_return_at}') IS NOT NULL AS disabled_return_timestamp_returned \gset
\if :disabled_return_timestamp_returned
\else
  \echo Disabled return response omitted actual_return_at
  \quit 1
\endif
RESET ROLE;
DO $disabled_vehicle_state$
DECLARE x record;
BEGIN
  SELECT * INTO STRICT x FROM gfleet_test_ids;
  IF NOT EXISTS (SELECT 1 FROM public."BOOKINGS" b JOIN public."VEHICLE" v ON v.vehicle_id=b.vehicle_id
      WHERE b.booking_id=x.disabled_booking_id AND b.booking_status::text='Completed'
        AND b.actual_pickup_at IS NOT NULL AND b.actual_return_at IS NOT NULL
        AND v.status='Available'::public.status) THEN
    RAISE EXCEPTION 'disabled pickup/return did not persist timestamps and restore vehicle status';
  END IF;
END
$disabled_vehicle_state$;

-- The staging transition rejects pickup before the scheduled start.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT staff_auth_uid::text FROM gfleet_test_ids),false);
DO $early_pickup$
DECLARE x record; rejected boolean := false;
BEGIN
  SELECT * INTO STRICT x FROM gfleet_test_ids;
  BEGIN
    PERFORM public.gfleet_booking_pickup(x.early_booking_id);
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    IF SQLERRM <> 'GFLEET_PICKUP_TOO_EARLY' THEN RAISE; END IF;
    rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'pickup before scheduled start was accepted'; END IF;
END
$early_pickup$;
RESET ROLE;
DO $early_pickup_state$
DECLARE x record;
BEGIN
  SELECT * INTO STRICT x FROM gfleet_test_ids;
  IF NOT EXISTS (SELECT 1 FROM public."BOOKINGS" b JOIN public."VEHICLE" v ON v.vehicle_id=b.vehicle_id
      WHERE b.booking_id=x.early_booking_id AND b.booking_status::text='Approved'
        AND b.actual_pickup_at IS NULL AND v.status='Available'::public.status) THEN
    RAISE EXCEPTION 'rejected early pickup changed the booking or vehicle';
  END IF;
END
$early_pickup_state$;

-- Candidate ID comes from the validated server search path; client geometry never enters a booking RPC.
-- Staff permissions: authenticated staff may assign the opaque candidate; direct geometry RPCs are denied above.
-- Explicit activation is admin-only and requires a fresh ready worker heartbeat.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_auth_uid::text FROM gfleet_test_ids),false);
SELECT public.gfleet_booking_geofence_set_enabled(true);
DO $monitoring$
BEGIN
  IF (public.gfleet_booking_geofence_status()->>'gps_monitoring_operational')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'fresh worker heartbeat was not reported operational';
  END IF;
END
$monitoring$;

-- Assignment history is kept; enabled pickup is now gated on the ready booking boundary.
SELECT set_config('request.jwt.claim.sub',(SELECT staff_auth_uid::text FROM gfleet_test_ids),false);
DO $enabled_pickup_gate$
DECLARE rejected boolean := false;
BEGIN
  BEGIN
    PERFORM public.gfleet_booking_pickup((SELECT enabled_booking_id FROM gfleet_test_ids));
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    IF SQLERRM <> 'GFLEET_GEOFENCE_ASSIGNMENT_MISSING' THEN RAISE; END IF;
    rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'enabled pickup succeeded without a booking-specific ready boundary'; END IF;
END
$enabled_pickup_gate$;
SELECT public.gfleet_booking_geofence_assign((SELECT enabled_booking_id FROM gfleet_test_ids), (SELECT verified_candidate_id FROM gfleet_test_ids));
SELECT (public.gfleet_booking_geofence_get((SELECT enabled_booking_id FROM gfleet_test_ids))->'assignment'->>'assignment_id') AS assignment_id \gset
CREATE TEMP TABLE gfleet_test_enabled_assignment AS SELECT :'assignment_id'::uuid AS assignment_id;
GRANT SELECT ON gfleet_test_enabled_assignment TO postgres, service_role;
DO $staff_permissions$
DECLARE rejected boolean := false;
BEGIN
  PERFORM set_config('request.jwt.claim.sub',(SELECT customer_auth_uid::text FROM gfleet_test_ids),false);
  BEGIN
    PERFORM public.gfleet_booking_geofence_get((SELECT enabled_booking_id FROM gfleet_test_ids));
  EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'customer unexpectedly read a staff geofence assignment'; END IF;
  PERFORM set_config('request.jwt.claim.sub',(SELECT staff_auth_uid::text FROM gfleet_test_ids),false);
END
$staff_permissions$;
SELECT public.gfleet_booking_pickup((SELECT enabled_booking_id FROM gfleet_test_ids)) AS enabled_pickup_response \gset
SELECT (:'enabled_pickup_response'::jsonb #>> '{booking,actual_pickup_at}') IS NOT NULL AS enabled_pickup_timestamp_returned \gset
\if :enabled_pickup_timestamp_returned
\else
  \echo Enabled pickup response omitted actual_pickup_at
  \quit 1
\endif
SELECT clock_timestamp() AS delayed_event_time \gset
SELECT pg_sleep(1.1);
SELECT public.gfleet_booking_return((SELECT enabled_booking_id FROM gfleet_test_ids)) AS enabled_return_response \gset
SELECT (:'enabled_return_response'::jsonb #>> '{booking,actual_return_at}') IS NOT NULL AS enabled_return_timestamp_returned \gset
\if :enabled_return_timestamp_returned
\else
  \echo Enabled return response omitted actual_return_at
  \quit 1
\endif
RESET ROLE;
DO $enabled_vehicle_state$
DECLARE x record;
BEGIN
  SELECT * INTO STRICT x FROM gfleet_test_ids;
  IF NOT EXISTS (SELECT 1 FROM public."BOOKINGS" b JOIN public."VEHICLE" v ON v.vehicle_id=b.vehicle_id
      WHERE b.booking_id=x.enabled_booking_id AND b.booking_status::text='Completed'
        AND b.actual_pickup_at IS NOT NULL AND b.actual_return_at IS NOT NULL
        AND v.status='Available'::public.status) THEN
    RAISE EXCEPTION 'enabled pickup/return did not persist timestamps and restore vehicle status';
  END IF;
END
$enabled_vehicle_state$;

-- Delayed telemetry whose event time falls inside the saved monitoring window is accepted after return.
SET ROLE service_role;
SELECT public.gfleet_booking_geofence_record_event(:'assignment_id'::uuid,
  jsonb_build_object('event_type','entry','latitude',7.5,'longitude',124.5,
    'occurred_at',:'delayed_event_time'::timestamptz,'idempotency_key','integration-event-0001'));
-- Direct catalog assertions must run as the test coordinator, not the API role.
-- The API role deliberately has no direct table access to booking geofence tables.
RESET ROLE;
DO $event_checks$
DECLARE aid uuid;
BEGIN
  SELECT assignment_id INTO STRICT aid FROM gfleet_test_enabled_assignment;
  IF (SELECT count(*) FROM public."BOOKING_GEOFENCE_EVENTS" WHERE assignment_id=aid AND vehicle_id=(SELECT vehicle_id FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_id=aid)) <> 1 THEN
    RAISE EXCEPTION 'booking event missing or vehicle identity mismatched';
  END IF;
END
$event_checks$;
-- Derive the out-of-window timestamp as the test coordinator, then exercise
-- the rejection through the service_role RPC without granting it table SELECT.
CREATE TEMP TABLE gfleet_test_late_event_time AS
SELECT a.deactivated_at + interval '1 second' AS late_at
FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" a
JOIN gfleet_test_enabled_assignment t ON t.assignment_id = a.assignment_id;
GRANT SELECT ON gfleet_test_late_event_time TO service_role;
SET ROLE service_role;
DO $late_event$
DECLARE aid uuid; late_at timestamptz; rejected boolean := false;
BEGIN
  SELECT assignment_id INTO STRICT aid FROM gfleet_test_enabled_assignment;
  SELECT t.late_at INTO STRICT late_at FROM gfleet_test_late_event_time t;
  BEGIN
    PERFORM public.gfleet_booking_geofence_record_event(aid,
      jsonb_build_object('event_type','exit','latitude',7.5,'longitude',124.5,
        'occurred_at',late_at,'idempotency_key','integration-event-too-late'));
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    IF SQLERRM <> 'GFLEET_GEOFENCE_EVENT_OUTSIDE_MONITORING_WINDOW' THEN RAISE; END IF;
    rejected := true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'event after the assignment monitoring window was accepted'; END IF;
END
$late_event$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT staff_auth_uid::text FROM gfleet_test_ids),false);
SELECT public.gfleet_booking_geofence_assign((SELECT cancel_booking_id FROM gfleet_test_ids), (SELECT verified_candidate_id FROM gfleet_test_ids));
SELECT (public.gfleet_booking_geofence_get((SELECT cancel_booking_id FROM gfleet_test_ids))->'assignment'->>'assignment_id') AS cancel_assignment_id \gset
CREATE TEMP TABLE gfleet_test_cancel_assignment AS SELECT :'cancel_assignment_id'::uuid AS assignment_id;
GRANT SELECT ON gfleet_test_cancel_assignment TO postgres;
SELECT public.gfleet_booking_cancel((SELECT cancel_booking_id FROM gfleet_test_ids));
-- Test-only direct assertion under coordinator; leave application table grants unchanged.
RESET ROLE;
DO $cancel_checks$
DECLARE aid uuid;
BEGIN
  SELECT assignment_id INTO STRICT aid FROM gfleet_test_cancel_assignment;
  IF (SELECT assignment_status FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_id=aid) <> 'cancelled'
     OR (SELECT assigned_by FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_id=aid) IS NULL
     OR (SELECT cancelled_by FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_id=aid) IS NULL
     OR (SELECT cancelled_at FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_id=aid) IS NULL THEN
    RAISE EXCEPTION 'cancellation did not retain boundary and staff attribution or close assignment';
  END IF;
END
$cancel_checks$;

-- Reset the feature and test-only readiness; this never represents live Tracksolid monitoring.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT admin_auth_uid::text FROM gfleet_test_ids),false);
SELECT public.gfleet_booking_geofence_set_enabled(false);
RESET ROLE;
SET ROLE service_role;
SELECT public.gfleet_booking_geofence_worker_heartbeat(false);
RESET ROLE;
DO $final_checks$
BEGIN
  IF (SELECT enabled FROM private.gfleet_booking_geofence_settings WHERE singleton) IS DISTINCT FROM false
     OR (SELECT gps_source_ready FROM private.gfleet_booking_geofence_settings WHERE singleton) IS DISTINCT FROM false
     OR (SELECT count(*) FROM public."BOOKINGS" WHERE booking_status::text = 'Active') <> 0 THEN
    RAISE EXCEPTION 'integration test teardown did not leave geofencing disabled and no Active booking';
  END IF;
END
$final_checks$;
\echo GFLEET_DISPOSABLE_INTEGRATION_COMPLETE

