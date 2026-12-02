-- REVIEW ONLY. Do not execute until the staging catalog output is reviewed and
-- the owner approves the exact staging target. This file is deliberately in
-- docs/, outside Supabase's auto-discovered migration directory.
-- Targets only GEOFENCE_EVENTS, FLEET_ALERTS, NOTIFICATIONS, a new push outbox,
-- and narrowly scoped geofence RPCs. It does not enable either feature switch.

BEGIN;

DO $preflight$
DECLARE
  v_required record;
BEGIN
  IF current_database() = '' THEN
    RAISE EXCEPTION 'B3 preflight: database identity unavailable';
  END IF;
  IF to_regclass('public."GEOFENCE"') IS NULL
     OR to_regclass('public."GEOFENCE_EVENTS"') IS NULL
     OR to_regclass('public."FLEET_ALERTS"') IS NULL
     OR to_regclass('public."NOTIFICATIONS"') IS NULL
     OR to_regclass('public."BOOKINGS"') IS NULL
     OR to_regclass('public."USERS"') IS NULL
     OR to_regclass('private.gfleet_geofence_settings') IS NULL THEN
    RAISE EXCEPTION 'B3 preflight: required staging object is missing';
  END IF;
  FOR v_required IN
    SELECT * FROM (VALUES
      ('GEOFENCE','geofence_id'),('GEOFENCE','vehicle_id'),('GEOFENCE','is_active'),('GEOFENCE','archived_at'),
      ('GEOFENCE_EVENTS','event_id'),('GEOFENCE_EVENTS','geofence_id'),('GEOFENCE_EVENTS','vehicle_id'),('GEOFENCE_EVENTS','event_type'),('GEOFENCE_EVENTS','latitude'),('GEOFENCE_EVENTS','longitude'),('GEOFENCE_EVENTS','occurred_at'),('GEOFENCE_EVENTS','created_at'),
      ('FLEET_ALERTS','alert_id'),('FLEET_ALERTS','vehicle_id'),('FLEET_ALERTS','alert_type'),('FLEET_ALERTS','severity'),('FLEET_ALERTS','title'),('FLEET_ALERTS','description'),('FLEET_ALERTS','latitude'),('FLEET_ALERTS','longitude'),('FLEET_ALERTS','status'),('FLEET_ALERTS','source_event_id'),('FLEET_ALERTS','occurred_at'),('FLEET_ALERTS','acknowledged_by'),('FLEET_ALERTS','acknowledged_at'),('FLEET_ALERTS','resolved_at'),('FLEET_ALERTS','created_at'),
      ('NOTIFICATIONS','notification_id'),('NOTIFICATIONS','user_id'),('NOTIFICATIONS','notification_type'),('NOTIFICATIONS','title'),('NOTIFICATIONS','message'),('NOTIFICATIONS','booking_id'),('NOTIFICATIONS','is_read'),('NOTIFICATIONS','read_at'),('NOTIFICATIONS','created_at'),
      ('BOOKINGS','booking_id'),('BOOKINGS','customer_id'),('BOOKINGS','vehicle_id'),('BOOKINGS','booking_status'),('BOOKINGS','actual_return_at'),
      ('USERS','user_id'),('USERS','auth_user_id'),('USERS','role'),('USERS','is_active')
    ) AS x(table_name,column_name)
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns c
      WHERE c.table_schema='public' AND c.table_name=v_required.table_name AND c.column_name=v_required.column_name
    ) THEN RAISE EXCEPTION 'B3 preflight: required application column missing'; END IF;
  END LOOP;
  IF EXISTS (
    SELECT 1 FROM (VALUES ('GEOFENCE_EVENTS'),('FLEET_ALERTS'),('NOTIFICATIONS')) x(table_name)
    JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass(pg_catalog.format('public.%I',x.table_name))
    WHERE c.relrowsecurity IS NOT TRUE OR c.relforcerowsecurity IS TRUE
  ) THEN RAISE EXCEPTION 'B3 preflight: supplied RLS mode differs'; END IF;
  IF pg_catalog.has_table_privilege('authenticated','public."GEOFENCE_EVENTS"','INSERT')
     OR pg_catalog.has_table_privilege('authenticated','public."FLEET_ALERTS"','INSERT')
     OR pg_catalog.has_table_privilege('authenticated','public."NOTIFICATIONS"','INSERT')
     OR pg_catalog.has_table_privilege('authenticated','public."GEOFENCE_EVENTS"','UPDATE')
     OR pg_catalog.has_table_privilege('authenticated','public."FLEET_ALERTS"','UPDATE')
     OR pg_catalog.has_table_privilege('authenticated','public."NOTIFICATIONS"','UPDATE')
     OR pg_catalog.has_table_privilege('authenticated','public."GEOFENCE_EVENTS"','DELETE')
     OR pg_catalog.has_table_privilege('authenticated','public."FLEET_ALERTS"','DELETE')
     OR pg_catalog.has_table_privilege('authenticated','public."NOTIFICATIONS"','DELETE') THEN
    RAISE EXCEPTION 'B3 preflight: direct authenticated writes differ from supplied baseline';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_geofence_settings WHERE singleton IS TRUE AND enabled IS FALSE) THEN
    RAISE EXCEPTION 'B3 preflight: geofence database switch must exist and remain disabled';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='GEOFENCE_NOTIFICATION_OUTBOX'
  ) THEN RAISE EXCEPTION 'B3 preflight: outbox name already exists; inspect before continuing'; END IF;
END;
$preflight$;

-- Existing rows remain readable. New writes always set these nullable identity
-- fields; partial unique indexes avoid treating legacy NULLs as duplicates.
ALTER TABLE public."GEOFENCE_EVENTS"
  ADD COLUMN IF NOT EXISTS source text,
  ADD COLUMN IF NOT EXISTS source_device_id text,
  ADD COLUMN IF NOT EXISTS source_event_id text,
  ADD COLUMN IF NOT EXISTS idempotency_key text;
ALTER TABLE public."GEOFENCE_EVENTS"
  ADD CONSTRAINT geofence_events_b3_boundary_type_check CHECK (event_type IN ('entry','exit'));
ALTER TABLE public."FLEET_ALERTS"
  ADD COLUMN IF NOT EXISTS geofence_id uuid REFERENCES public."GEOFENCE"(geofence_id),
  ADD COLUMN IF NOT EXISTS violation_type text,
  ADD COLUMN IF NOT EXISTS source text,
  ADD COLUMN IF NOT EXISTS source_device_id text,
  ADD COLUMN IF NOT EXISTS is_provisional boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS idempotency_key text;
ALTER TABLE public."NOTIFICATIONS" ADD COLUMN IF NOT EXISTS idempotency_key text;

ALTER TABLE public."GEOFENCE_EVENTS"
  ADD CONSTRAINT geofence_events_source_check CHECK (source IS NULL OR source IN ('tracker','mobile_fallback'));
ALTER TABLE public."FLEET_ALERTS"
  ADD CONSTRAINT fleet_alerts_geofence_source_check CHECK (source IS NULL OR source IN ('tracker','mobile_fallback')),
  ADD CONSTRAINT fleet_alerts_geofence_violation_check CHECK (violation_type IS NULL OR violation_type IN ('permitted_area_exit','restricted_area_entry','restricted_area_entry_and_permitted_area_exit'));

CREATE UNIQUE INDEX geofence_events_idempotency_uq
  ON public."GEOFENCE_EVENTS" (idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE INDEX geofence_events_geofence_history_idx
  ON public."GEOFENCE_EVENTS" (geofence_id, occurred_at DESC);
CREATE UNIQUE INDEX fleet_alerts_geofence_event_idempotency_uq
  ON public."FLEET_ALERTS" (idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE UNIQUE INDEX fleet_alerts_geofence_active_uq
  ON public."FLEET_ALERTS" (vehicle_id)
  WHERE alert_type='geofence' AND status IN ('open', 'acknowledged')
    AND geofence_id IS NOT NULL AND violation_type IS NOT NULL;
CREATE UNIQUE INDEX notifications_idempotency_uq
  ON public."NOTIFICATIONS" (idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE INDEX fleet_alerts_geofence_history_idx
  ON public."FLEET_ALERTS" (occurred_at DESC) WHERE alert_type='geofence';

CREATE TABLE public."GEOFENCE_NOTIFICATION_OUTBOX" (
  outbox_id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  notification_id uuid NOT NULL REFERENCES public."NOTIFICATIONS"(notification_id),
  user_id uuid NOT NULL REFERENCES public."USERS"(user_id),
  booking_id uuid REFERENCES public."BOOKINGS"(booking_id),
  channel text NOT NULL CHECK (channel='fcm'),
  payload_json jsonb NOT NULL,
  idempotency_key text NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','processing','sent','failed')),
  attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count >= 0),
  next_attempt_at timestamptz NOT NULL DEFAULT pg_catalog.transaction_timestamp(),
  last_error text,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.transaction_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.transaction_timestamp()
);
ALTER TABLE public."GEOFENCE_NOTIFICATION_OUTBOX" OWNER TO postgres;
ALTER TABLE public."GEOFENCE_NOTIFICATION_OUTBOX" ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public."GEOFENCE_NOTIFICATION_OUTBOX" FROM PUBLIC, anon, authenticated, service_role;
CREATE INDEX geofence_notification_outbox_pending_idx
  ON public."GEOFENCE_NOTIFICATION_OUTBOX" (next_attempt_at, created_at)
  WHERE status IN ('pending','failed');

CREATE OR REPLACE FUNCTION private.gfleet_geofence_b3_staff_actor()
RETURNS TABLE(profile_id uuid, app_role text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_auth_id uuid; v_role text; v_count integer;
BEGIN
  v_auth_id := auth.uid();
  IF v_auth_id IS NULL THEN RAISE EXCEPTION 'GFLEET_UNAUTHENTICATED' USING ERRCODE='P0001'; END IF;
  SELECT count(*) INTO v_count FROM public."USERS" u WHERE u.auth_user_id=v_auth_id AND u.is_active IS TRUE;
  IF v_count <> 1 THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  SELECT u.user_id,u.role::text INTO profile_id,v_role FROM public."USERS" u WHERE u.auth_user_id=v_auth_id AND u.is_active IS TRUE;
  IF v_role NOT IN ('admin','staff') OR private.gfleet_core_role()::text IS DISTINCT FROM v_role THEN
    RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_geofence_settings s WHERE s.singleton IS TRUE AND s.enabled IS TRUE) THEN
    RAISE EXCEPTION 'GFLEET_GEOFENCE_DISABLED' USING ERRCODE='P0001';
  END IF;
  app_role := v_role;
  RETURN NEXT;
END;
$fn$;
ALTER FUNCTION private.gfleet_geofence_b3_staff_actor() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.gfleet_geofence_b3_staff_actor() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_geofence_process_observation(p_observation jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE
  v_vehicle_id uuid; v_source text; v_device text; v_source_event text;
  v_observed_at timestamptz; v_lat numeric; v_lng numeric;
  v_transition jsonb; v_event_type text; v_geofence_id uuid; v_key text;
  v_event_ids uuid[] := ARRAY[]::uuid[]; v_event_id uuid;
  v_incident jsonb; v_action text; v_violation text; v_alert_geofence uuid;
  v_alert_id uuid; v_alert_created boolean := false; v_is_provisional boolean;
  v_severity text; v_title text; v_description text;
  v_staff record; v_booking_count integer; v_booking_id uuid; v_customer_profile uuid;
  v_notification_id uuid; v_notification_key text; v_outbox_key text;
  v_result_alert jsonb;
BEGIN
  IF auth.jwt()->>'role' IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_geofence_settings s WHERE s.singleton IS TRUE AND s.enabled IS TRUE) THEN
    RAISE EXCEPTION 'GFLEET_GEOFENCE_DISABLED' USING ERRCODE='P0001';
  END IF;
  IF jsonb_typeof(p_observation) IS DISTINCT FROM 'object' OR coalesce((p_observation->>'simulation')::boolean,false) IS TRUE THEN
    RAISE EXCEPTION 'GFLEET_INVALID_OBSERVATION' USING ERRCODE='P0001';
  END IF;
  v_vehicle_id := (p_observation->>'vehicleId')::uuid;
  v_source := p_observation->>'source';
  v_device := p_observation->>'sourceDeviceId';
  v_source_event := p_observation->>'sourceEventId';
  v_observed_at := (p_observation->>'observedAt')::timestamptz;
  v_lat := (p_observation->>'latitude')::numeric;
  v_lng := (p_observation->>'longitude')::numeric;
  IF v_vehicle_id IS NULL OR v_source IS NULL OR v_source NOT IN ('tracker','mobile_fallback')
     OR nullif(btrim(v_device),'') IS NULL OR nullif(btrim(v_source_event),'') IS NULL
     OR v_observed_at IS NULL OR v_lat IS NULL OR v_lng IS NULL
     OR v_lat NOT BETWEEN -90 AND 90 OR v_lng NOT BETWEEN -180 AND 180
     OR jsonb_typeof(p_observation->'transitions') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'GFLEET_INVALID_OBSERVATION' USING ERRCODE='P0001';
  END IF;
  v_incident := p_observation->'incident';
  v_action := v_incident->>'action';
  IF v_incident IS NOT NULL AND v_incident <> 'null'::jsonb
     AND (v_action IS NULL OR v_action NOT IN ('create','confirm','resolve')) THEN
    RAISE EXCEPTION 'GFLEET_INVALID_INCIDENT' USING ERRCODE='P0001';
  END IF;
  v_is_provisional := coalesce((v_incident->>'provisional')::boolean, v_source='mobile_fallback');

  FOR v_transition IN SELECT value FROM jsonb_array_elements(p_observation->'transitions') AS t(value)
  LOOP
    v_geofence_id := (v_transition->>'geofenceId')::uuid;
    v_event_type := v_transition->>'eventType';
    v_key := v_transition->>'idempotencyKey';
    IF v_event_type NOT IN ('entry','exit') OR nullif(v_key,'') IS NULL
       OR NOT EXISTS (SELECT 1 FROM public."GEOFENCE" g WHERE g.geofence_id=v_geofence_id
         AND g.vehicle_id=v_vehicle_id AND g.is_active IS TRUE AND g.archived_at IS NULL) THEN
      RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION' USING ERRCODE='P0001';
    END IF;
    v_event_id := NULL;
    INSERT INTO public."GEOFENCE_EVENTS"
      (event_id,geofence_id,vehicle_id,event_type,latitude,longitude,occurred_at,source,source_device_id,source_event_id,idempotency_key)
    VALUES (pg_catalog.gen_random_uuid(),v_geofence_id,v_vehicle_id,v_event_type,
      coalesce((v_transition->>'latitude')::numeric,v_lat),coalesce((v_transition->>'longitude')::numeric,v_lng),
      coalesce((v_transition->>'occurredAt')::timestamptz,v_observed_at),v_source,v_device,v_transition->>'sourceEventId',v_key)
    ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING
    RETURNING event_id INTO v_event_id;
    IF v_event_id IS NOT NULL THEN v_event_ids := pg_catalog.array_append(v_event_ids,v_event_id); END IF;
  END LOOP;

  IF v_action IN ('create','confirm','resolve') THEN
    v_violation := v_incident->>'violationType';
    v_alert_geofence := (v_incident->>'geofenceId')::uuid;
    IF v_violation NOT IN ('permitted_area_exit','restricted_area_entry','restricted_area_entry_and_permitted_area_exit')
       OR v_alert_geofence IS NULL OR NOT EXISTS (SELECT 1 FROM public."GEOFENCE" g WHERE g.geofence_id=v_alert_geofence
         AND g.vehicle_id=v_vehicle_id AND g.is_active IS TRUE AND g.archived_at IS NULL) THEN
      RAISE EXCEPTION 'GFLEET_INVALID_INCIDENT' USING ERRCODE='P0001';
    END IF;
    PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_vehicle_id::text,0));
    v_title := CASE WHEN v_violation='restricted_area_entry' THEN 'Restricted geofence entry' ELSE 'Permitted geofence boundary exit' END;
    v_description := pg_catalog.format('%s boundary event from %s%s.',
      replace(v_violation,'_',' '),v_source,CASE WHEN v_is_provisional THEN ' (provisional phone location)' ELSE '' END);
    v_severity := CASE WHEN v_violation='restricted_area_entry' THEN 'critical' ELSE 'warning' END;

    IF v_action='create' THEN
      SELECT a.alert_id INTO v_alert_id FROM public."FLEET_ALERTS" a
      WHERE a.alert_type='geofence' AND a.vehicle_id=v_vehicle_id
        AND a.status IN ('open', 'acknowledged') FOR UPDATE;
      IF v_alert_id IS NULL THEN
        INSERT INTO public."FLEET_ALERTS"
          (alert_id,vehicle_id,alert_type,severity,title,description,latitude,longitude,status,source_event_id,
           occurred_at,created_at,geofence_id,violation_type,source,source_device_id,is_provisional,idempotency_key)
        VALUES (pg_catalog.gen_random_uuid(),v_vehicle_id,'geofence',v_severity,v_title,v_description,v_lat,v_lng,
          'open',v_source_event,v_observed_at,pg_catalog.transaction_timestamp(),v_alert_geofence,v_violation,
          v_source,v_device,v_is_provisional,v_incident->>'idempotencyKey')
        ON CONFLICT DO NOTHING RETURNING alert_id INTO v_alert_id;
        IF v_alert_id IS NOT NULL THEN v_alert_created := true;
        ELSE
          SELECT a.alert_id INTO v_alert_id FROM public."FLEET_ALERTS" a
          WHERE a.alert_type='geofence' AND a.vehicle_id=v_vehicle_id
            AND a.status IN ('open', 'acknowledged') FOR UPDATE;
        END IF;
      ELSIF NOT v_is_provisional AND EXISTS (SELECT 1 FROM public."FLEET_ALERTS" a WHERE a.alert_id=v_alert_id AND a.is_provisional) THEN
        UPDATE public."FLEET_ALERTS" SET source=v_source,source_device_id=v_device,is_provisional=false,
          latitude=v_lat,longitude=v_lng,description=v_description
        WHERE alert_id=v_alert_id;
      END IF;
    ELSIF v_action='confirm' THEN
      UPDATE public."FLEET_ALERTS" SET source=v_source,source_device_id=v_device,is_provisional=false,
        latitude=v_lat,longitude=v_lng,description=v_description
      WHERE alert_type='geofence' AND vehicle_id=v_vehicle_id AND geofence_id=v_alert_geofence
        AND violation_type=v_violation AND status IN ('open', 'acknowledged') AND is_provisional IS TRUE
      RETURNING alert_id INTO v_alert_id;
    ELSE
      UPDATE public."FLEET_ALERTS" SET status='resolved',resolved_at=v_observed_at,
        latitude=v_lat,longitude=v_lng
      WHERE alert_type='geofence' AND vehicle_id=v_vehicle_id AND geofence_id=v_alert_geofence
        AND violation_type=v_violation AND status IN ('open', 'acknowledged') AND is_provisional IS FALSE
      RETURNING alert_id INTO v_alert_id;
    END IF;

    IF v_alert_id IS NOT NULL AND (v_alert_created OR v_action IN ('confirm','resolve')) THEN
      SELECT pg_catalog.jsonb_build_object('alert_id',a.alert_id,'vehicle_id',a.vehicle_id,'geofence_id',a.geofence_id,
        'alert_type',a.alert_type,'violation_type',a.violation_type,'severity',a.severity,'title',a.title,
        'description',a.description,'latitude',a.latitude,'longitude',a.longitude,'status',a.status,
        'source',a.source,'is_provisional',a.is_provisional,'source_event_id',a.source_event_id,
        'occurred_at',a.occurred_at,'acknowledged_by',a.acknowledged_by,'acknowledged_at',a.acknowledged_at,
        'resolved_at',a.resolved_at) INTO v_result_alert
      FROM public."FLEET_ALERTS" a WHERE a.alert_id=v_alert_id;

      IF v_alert_created OR v_action IN ('confirm','resolve') THEN
        FOR v_staff IN SELECT u.user_id FROM public."USERS" u WHERE u.is_active IS TRUE AND u.role::text IN ('admin','staff')
        LOOP
          v_notification_key := 'gfleet:'||v_alert_id::text||':staff:'||v_staff.user_id::text||':'||v_action;
          INSERT INTO public."NOTIFICATIONS" (notification_id,user_id,notification_type,title,message,booking_id,is_read,created_at,idempotency_key)
          VALUES (pg_catalog.gen_random_uuid(),v_staff.user_id,'geofence_incident',
            CASE WHEN v_action='resolve' THEN 'Geofence incident resolved' ELSE v_title END,
            CASE WHEN v_action='resolve' THEN 'A confirmed return resolved the vehicle boundary incident.' ELSE v_description END,
            NULL,false,pg_catalog.transaction_timestamp(),v_notification_key)
          ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING;
        END LOOP;

        IF v_action IN ('create','confirm') AND NOT v_is_provisional THEN
          SELECT count(*),min(b.booking_id::text)::uuid,min(b.customer_id::text)::uuid
            INTO v_booking_count,v_booking_id,v_customer_profile
          FROM public."BOOKINGS" b WHERE b.vehicle_id=v_vehicle_id AND b.booking_status::text='Active' AND b.actual_return_at IS NULL;
          IF v_booking_count=1 AND EXISTS (SELECT 1 FROM public."USERS" u WHERE u.user_id=v_customer_profile
             AND u.is_active IS TRUE AND u.role::text='customer') THEN
            v_notification_key := 'gfleet:'||v_alert_id::text||':customer:'||v_customer_profile::text||':created';
            INSERT INTO public."NOTIFICATIONS" (notification_id,user_id,notification_type,title,message,booking_id,is_read,created_at,idempotency_key)
            VALUES (pg_catalog.gen_random_uuid(),v_customer_profile,'geofence_incident','Vehicle boundary alert',
              'Your rental vehicle crossed an operating boundary. Please contact SGT Car Rentals if you need assistance.',
              v_booking_id,false,pg_catalog.transaction_timestamp(),v_notification_key)
            ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING
            RETURNING notification_id INTO v_notification_id;
            IF v_notification_id IS NOT NULL THEN
              v_outbox_key := v_notification_key||':fcm';
              INSERT INTO public."GEOFENCE_NOTIFICATION_OUTBOX"
                (notification_id,user_id,booking_id,channel,payload_json,idempotency_key)
              VALUES (v_notification_id,v_customer_profile,v_booking_id,'fcm',
                pg_catalog.jsonb_build_object('notificationId',v_notification_id,'title','Vehicle boundary alert',
                  'body','Your rental vehicle crossed an operating boundary.'),v_outbox_key)
              ON CONFLICT (idempotency_key) DO NOTHING;
            END IF;
          END IF;
        END IF;
      END IF;
    END IF;
  END IF;
  RETURN pg_catalog.jsonb_build_object('event_ids',v_event_ids,'incident',v_result_alert);
END;
$fn$;
ALTER FUNCTION public.gfleet_geofence_process_observation(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_geofence_process_observation(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_geofence_process_observation(jsonb) TO service_role;

-- Worker startup recovery lets a restarted evaluator resolve durable active
-- incidents instead of treating them as new in-memory incidents.
CREATE OR REPLACE FUNCTION public.gfleet_geofence_worker_active_incidents()
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
BEGIN
  IF auth.jwt()->>'role' IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_geofence_settings s WHERE s.singleton IS TRUE AND s.enabled IS TRUE) THEN
    RAISE EXCEPTION 'GFLEET_GEOFENCE_DISABLED' USING ERRCODE='P0001';
  END IF;
  RETURN pg_catalog.jsonb_build_object('incidents',coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'alert_id',a.alert_id,'vehicle_id',a.vehicle_id,'geofence_id',a.geofence_id,
      'violation_type',a.violation_type,'status',a.status,'occurred_at',a.occurred_at,
      'latitude',a.latitude,'longitude',a.longitude,'source',a.source,
      'is_provisional',a.is_provisional,'acknowledged_by',a.acknowledged_by,
      'acknowledged_at',a.acknowledged_at))
    FROM public."FLEET_ALERTS" a
    WHERE a.alert_type='geofence' AND a.status IN ('open', 'acknowledged')
  ),'[]'::jsonb));
END;
$fn$;
ALTER FUNCTION public.gfleet_geofence_worker_active_incidents() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_geofence_worker_active_incidents() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_geofence_worker_active_incidents() TO service_role;

CREATE OR REPLACE FUNCTION public.gfleet_geofence_incident_list(p_status text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_actor record; v_alerts jsonb;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_geofence_b3_staff_actor();
  IF p_status IS NOT NULL AND p_status NOT IN ('open','acknowledged','resolved') THEN
    RAISE EXCEPTION 'GFLEET_INVALID_STATUS' USING ERRCODE='P0001';
  END IF;
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'alert_id',a.alert_id,'vehicle_id',a.vehicle_id,'geofence_id',a.geofence_id,'alert_type',a.alert_type,
    'violation_type',a.violation_type,'severity',a.severity,'title',a.title,'description',a.description,
    'latitude',a.latitude,'longitude',a.longitude,'status',a.status,'source',a.source,
    'is_provisional',a.is_provisional,'source_event_id',a.source_event_id,'occurred_at',a.occurred_at,
    'acknowledged_by',a.acknowledged_by,'acknowledged_at',a.acknowledged_at,'resolved_at',a.resolved_at,
    'geofence_name',g.name) ORDER BY a.occurred_at DESC),'[]'::jsonb)
  INTO v_alerts FROM public."FLEET_ALERTS" a
  LEFT JOIN public."GEOFENCE" g ON g.geofence_id=a.geofence_id
  WHERE a.alert_type='geofence' AND (p_status IS NULL OR a.status=p_status);
  RETURN pg_catalog.jsonb_build_object('alerts',v_alerts);
END;
$fn$;
ALTER FUNCTION public.gfleet_geofence_incident_list(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_geofence_incident_list(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.gfleet_geofence_incident_list(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_geofence_incident_acknowledge(p_alert_id uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_alert public."FLEET_ALERTS"%ROWTYPE;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_geofence_b3_staff_actor();
  SELECT * INTO v_alert FROM public."FLEET_ALERTS" a
    WHERE a.alert_id=p_alert_id AND a.alert_type='geofence' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_GEOFENCE_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  IF v_alert.status='resolved' THEN RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION' USING ERRCODE='P0001'; END IF;
  IF v_alert.status='open' THEN
    UPDATE public."FLEET_ALERTS" SET status='acknowledged',acknowledged_by=v_actor.profile_id,
      acknowledged_at=pg_catalog.transaction_timestamp()
    WHERE alert_id=p_alert_id RETURNING * INTO v_alert;
    INSERT INTO public."AUDIT_LOGS" (actor_id,action,entity_type,entity_id,old_values,new_values)
    VALUES (v_actor.profile_id,'GEOFENCE_INCIDENT_ACKNOWLEDGED','FLEET_ALERTS',p_alert_id::text,
      pg_catalog.jsonb_build_object('status','open'),pg_catalog.jsonb_build_object('status','acknowledged'));
  END IF;
  RETURN pg_catalog.jsonb_build_object('alert_id',v_alert.alert_id,'status',v_alert.status,
    'acknowledged_by',v_alert.acknowledged_by,'acknowledged_at',v_alert.acknowledged_at,
    'resolved_at',v_alert.resolved_at,'is_provisional',v_alert.is_provisional);
END;
$fn$;
ALTER FUNCTION public.gfleet_geofence_incident_acknowledge(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_geofence_incident_acknowledge(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.gfleet_geofence_incident_acknowledge(uuid) TO authenticated;

COMMIT;
