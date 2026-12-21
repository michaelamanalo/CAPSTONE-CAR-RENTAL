-- REVIEW ONLY. Do not execute until the staging catalog, function definitions,
-- grants, RLS, trusted boundary service, and GPS worker are reviewed together.
-- This file has not been applied to staging or production.
--
-- Preserves private.gfleet_booking_transition and all legacy GEOFENCE records.
-- The booking-specific event stream is additive; legacy GEOFENCE_EVENTS keeps
-- its NOT NULL geofence_id and legacy foreign key unchanged.
-- The owner-supplied extension list does not verify PostGIS, so geometry
-- topology checks run in the server validator before trusted candidate insert.

BEGIN;

DO $preflight$
DECLARE v_def text; v_contract text;
BEGIN
  IF (SELECT count(DISTINCT rolname) FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')) <> 3 THEN
    RAISE EXCEPTION 'booking geofence preflight: required Supabase API roles are missing';
  END IF;
  IF to_regclass('public."BOOKINGS"') IS NULL OR to_regclass('public."VEHICLE"') IS NULL
     OR to_regclass('public."USERS"') IS NULL OR to_regclass('public."AUDIT_LOGS"') IS NULL
     OR to_regclass('public."BOOKING_STATUS_HISTORY"') IS NULL OR to_regclass('public."GEOFENCE"') IS NULL
     OR to_regclass('public."GEOFENCE_EVENTS"') IS NULL THEN
    RAISE EXCEPTION 'booking geofence preflight: a referenced base table is missing';
  END IF;
  IF to_regprocedure('private.gfleet_booking_actor()') IS NULL
     OR to_regprocedure('private.gfleet_booking_staff_actor(boolean)') IS NULL
     OR to_regprocedure('private.gfleet_booking_transition(text,uuid,text)') IS NULL
     OR to_regprocedure('public.gfleet_booking_pickup(uuid)') IS NULL
     OR to_regprocedure('public.gfleet_booking_return(uuid)') IS NULL
     OR to_regprocedure('public.gfleet_booking_cancel(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'booking geofence preflight: reviewed booking identity or transaction RPC is missing';
  END IF;
  IF (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKINGS"'::regclass AND attname='booking_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKINGS"'::regclass AND attname='vehicle_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKINGS"'::regclass AND attname='booking_status' AND NOT attisdropped) IS DISTINCT FROM 'public.rental_booking_status'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."VEHICLE"'::regclass AND attname='vehicle_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."USERS"'::regclass AND attname='user_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."USERS"'::regclass AND attname='is_active' AND NOT attisdropped) IS DISTINCT FROM 'boolean'::regtype
     OR NOT EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid='public."USERS"'::regclass AND attname='role' AND NOT attisdropped)
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."AUDIT_LOGS"'::regclass AND attname='actor_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."AUDIT_LOGS"'::regclass AND attname='action' AND NOT attisdropped) IS DISTINCT FROM 'text'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."AUDIT_LOGS"'::regclass AND attname='entity_type' AND NOT attisdropped) IS DISTINCT FROM 'text'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."AUDIT_LOGS"'::regclass AND attname='entity_id' AND NOT attisdropped) IS DISTINCT FROM 'text'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."AUDIT_LOGS"'::regclass AND attname='old_values' AND NOT attisdropped) IS DISTINCT FROM 'jsonb'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."AUDIT_LOGS"'::regclass AND attname='new_values' AND NOT attisdropped) IS DISTINCT FROM 'jsonb'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKING_STATUS_HISTORY"'::regclass AND attname='booking_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKING_STATUS_HISTORY"'::regclass AND attname='previous_status' AND NOT attisdropped) IS DISTINCT FROM 'text'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKING_STATUS_HISTORY"'::regclass AND attname='new_status' AND NOT attisdropped) IS DISTINCT FROM 'text'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKING_STATUS_HISTORY"'::regclass AND attname='changed_by' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."BOOKING_STATUS_HISTORY"'::regclass AND attname='reason' AND NOT attisdropped) IS DISTINCT FROM 'text'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."GEOFENCE"'::regclass AND attname='geofence_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT atttypid FROM pg_attribute WHERE attrelid='public."GEOFENCE_EVENTS"'::regclass AND attname='geofence_id' AND NOT attisdropped) IS DISTINCT FROM 'uuid'::regtype
     OR (SELECT attnotnull FROM pg_attribute WHERE attrelid='public."GEOFENCE_EVENTS"'::regclass AND attname='geofence_id' AND NOT attisdropped) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'booking geofence preflight: required table column types/nullability differ from reviewed inventory';
  END IF;
  IF pg_catalog.has_function_privilege('authenticated','private.gfleet_booking_transition(text,uuid,text)','EXECUTE')
     OR NOT pg_catalog.has_function_privilege('authenticated','public.gfleet_booking_pickup(uuid)','EXECUTE')
     OR NOT pg_catalog.has_function_privilege('authenticated','public.gfleet_booking_return(uuid)','EXECUTE')
     OR NOT pg_catalog.has_function_privilege('authenticated','public.gfleet_booking_cancel(uuid,text)','EXECUTE')
     OR pg_catalog.has_function_privilege('anon','public.gfleet_booking_pickup(uuid)','EXECUTE')
     OR pg_catalog.has_function_privilege('anon','public.gfleet_booking_return(uuid)','EXECUTE')
     OR pg_catalog.has_function_privilege('anon','public.gfleet_booking_cancel(uuid,text)','EXECUTE')
     OR EXISTS (SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) acl
       WHERE p.oid IN ('public.gfleet_booking_pickup(uuid)'::regprocedure,'public.gfleet_booking_return(uuid)'::regprocedure,'public.gfleet_booking_cancel(uuid,text)'::regprocedure)
       AND acl.grantee=0 AND acl.privilege_type='EXECUTE') THEN
    RAISE EXCEPTION 'booking geofence preflight: booking RPC grant boundary differs from reviewed contract';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname='public' AND p.proname<>'gfleet_booking_pickup'
        AND lower(p.prosrc) ~ 'gfleet_booking_transition\s*\(\s*''pickup''') THEN
    RAISE EXCEPTION 'booking geofence preflight: another public function exposes the pickup transition';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname='public' AND lower(p.prosrc) LIKE '%private.gfleet_booking_transition%'
        AND p.proname NOT IN ('gfleet_booking_approve','gfleet_booking_reject','gfleet_booking_pickup','gfleet_booking_return','gfleet_booking_cancel')) THEN
    RAISE EXCEPTION 'booking geofence preflight: an unreviewed public transition wrapper exists';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname='public' AND p.proname IN ('gfleet_booking_pickup','gfleet_booking_return','gfleet_booking_cancel')
        AND p.oid NOT IN ('public.gfleet_booking_pickup(uuid)'::regprocedure,
                          'public.gfleet_booking_return(uuid)'::regprocedure,
                          'public.gfleet_booking_cancel(uuid,text)'::regprocedure)) THEN
    RAISE EXCEPTION 'booking geofence preflight: an unreviewed pickup/return/cancel overload exists';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint c WHERE c.conrelid='public."GEOFENCE_EVENTS"'::regclass
      AND c.confrelid='public."GEOFENCE"'::regclass AND c.contype='f'
      AND pg_get_constraintdef(c.oid) ILIKE '%FOREIGN KEY (geofence_id)%') THEN
    RAISE EXCEPTION 'booking geofence preflight: legacy geofence event foreign key differs from reviewed catalog';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint c WHERE c.conrelid='public."BOOKINGS"'::regclass AND c.contype='p'
      AND pg_get_constraintdef(c.oid)='PRIMARY KEY (booking_id)')
     OR NOT EXISTS (SELECT 1 FROM pg_constraint c WHERE c.conrelid='public."BOOKINGS"'::regclass
      AND c.confrelid='public."VEHICLE"'::regclass AND c.contype='f'
      AND c.conkey = ARRAY[
         (SELECT a.attnum FROM pg_attribute a
          WHERE a.attrelid = 'public."BOOKINGS"'::regclass
            AND a.attname = 'vehicle_id'
            AND NOT a.attisdropped)
       ]::smallint[]
       AND c.confkey = ARRAY[
         (SELECT a.attnum FROM pg_attribute a
          WHERE a.attrelid = 'public."VEHICLE"'::regclass
            AND a.attname = 'vehicle_id'
            AND NOT a.attisdropped)
       ]::smallint[]
       AND c.confupdtype = 'c'
       AND c.convalidated) THEN
    RAISE EXCEPTION 'booking geofence preflight: booking primary key or booking-to-vehicle foreign key differs from staging catalog';
  END IF;
  IF (SELECT prorettype FROM pg_proc WHERE oid='private.gfleet_booking_transition(text,uuid,text)'::regprocedure) IS DISTINCT FROM 'jsonb'::regtype
     OR (SELECT prorettype FROM pg_proc WHERE oid='public.gfleet_booking_pickup(uuid)'::regprocedure) IS DISTINCT FROM 'jsonb'::regtype
     OR (SELECT prorettype FROM pg_proc WHERE oid='public.gfleet_booking_return(uuid)'::regprocedure) IS DISTINCT FROM 'jsonb'::regtype
     OR (SELECT prorettype FROM pg_proc WHERE oid='public.gfleet_booking_cancel(uuid,text)'::regprocedure) IS DISTINCT FROM 'jsonb'::regtype
     OR (SELECT pronargdefaults FROM pg_proc WHERE oid='public.gfleet_booking_cancel(uuid,text)'::regprocedure) IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION 'booking geofence preflight: booking RPC return types differ from reviewed contract';
  END IF;
  v_def := lower(pg_get_functiondef('private.gfleet_booking_transition(text,uuid,text)'::regprocedure));
  IF position('for update' in v_def)=0 OR position('booking_status_history' in v_def)=0
     OR position('gfleet_booking_write_audit' in v_def)=0 OR position('pickup' in v_def)=0
     OR position('return' in v_def)=0 OR position('cancel' in v_def)=0 OR position('approve' in v_def)=0
     OR position('v_role' in v_def)=0 OR position('forbidden' in v_def)=0 OR position('actual_pickup_at' in v_def)=0
     OR position('actual_return_at' in v_def)=0 OR position('transaction_timestamp' in v_def)=0
     OR position('tsrange' in v_def)=0 OR position('gfleet_vehicle_eligible' in v_def)=0
     OR position('cancellation_reason' in v_def)=0 OR position('jsonb_build_object' in v_def)=0
     OR position('booking_status' in v_def)=0 THEN
    RAISE EXCEPTION 'booking geofence preflight: private transition differs from reviewed authorization/locking/availability/timestamp/history/audit/return contract';
  END IF;
  IF (SELECT prosecdef FROM pg_proc WHERE oid='private.gfleet_booking_transition(text,uuid,text)'::regprocedure) IS DISTINCT FROM true
     OR (SELECT proowner FROM pg_proc WHERE oid='private.gfleet_booking_transition(text,uuid,text)'::regprocedure) IS DISTINCT FROM 'postgres'::regrole
     OR NOT (coalesce((SELECT proconfig FROM pg_proc WHERE oid='private.gfleet_booking_transition(text,uuid,text)'::regprocedure),ARRAY[]::text[])
             @> ARRAY['search_path=""','row_security=off']::text[]) THEN
    RAISE EXCEPTION 'booking geofence preflight: private transition owner or security settings differ from the owner-verified contract';
  END IF;
  -- Require the owner-captured live lifecycle semantics. The geofence migration
  -- never replaces this helper; these guards reject the older repository body.
  v_contract := lower(regexp_replace(v_def,'[[:space:]]','','g'));
  IF position('ifv_now<b.start_date' in v_contract)=0
     OR position('gfleet_pickup_too_early' in v_contract)=0
     OR position('v_vehicle_statusisdistinctfrom''available''::public.status' in v_contract)=0
     OR position('x.booking_status=''active''::public.rental_booking_status' in v_contract)=0
     OR position('actual_pickup_at=pg_catalog.transaction_timestamp()' in v_contract)=0
     OR position('setstatus=''rented''::public.status' in v_contract)=0
     OR position('actual_return_at=pg_catalog.transaction_timestamp()' in v_contract)=0
     OR position('setstatus=''available''::public.status' in v_contract)=0
     OR position('''actual_pickup_at'',b.actual_pickup_at' in v_contract)=0
     OR position('''actual_return_at'',b.actual_return_at' in v_contract)=0 THEN
    RAISE EXCEPTION 'booking geofence preflight: live early-pickup, vehicle-status, or timestamp-return behavior is missing';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_proc WHERE oid IN (
       'public.gfleet_booking_pickup(uuid)'::regprocedure,
       'public.gfleet_booking_return(uuid)'::regprocedure,
       'public.gfleet_booking_cancel(uuid,text)'::regprocedure) AND NOT prosecdef) THEN
    RAISE EXCEPTION 'booking geofence preflight: public transaction RPC security mode differs from reviewed contract';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_proc p WHERE p.oid='public.gfleet_booking_pickup(uuid)'::regprocedure
      AND (p.prolang<>(SELECT oid FROM pg_language WHERE lanname='sql')
        OR lower(regexp_replace(p.prosrc,'[[:space:];]','','g'))<>'selectprivate.gfleet_booking_transition(''pickup'',p_booking_id,null)'))
     OR EXISTS (SELECT 1 FROM pg_proc p WHERE p.oid='public.gfleet_booking_return(uuid)'::regprocedure
      AND (p.prolang<>(SELECT oid FROM pg_language WHERE lanname='sql')
        OR lower(regexp_replace(p.prosrc,'[[:space:];]','','g'))<>'selectprivate.gfleet_booking_transition(''return'',p_booking_id,null)'))
     OR EXISTS (SELECT 1 FROM pg_proc p WHERE p.oid='public.gfleet_booking_cancel(uuid,text)'::regprocedure
      AND (p.prolang<>(SELECT oid FROM pg_language WHERE lanname='sql')
        OR lower(regexp_replace(p.prosrc,'[[:space:];]','','g'))<>'selectprivate.gfleet_booking_transition(''cancel'',p_booking_id,p_reason)')) THEN
    RAISE EXCEPTION 'booking geofence preflight: staging pickup/return/cancel definitions are not the confirmed thin wrappers';
  END IF;
END;
$preflight$;

CREATE TABLE private.gfleet_booking_geofence_settings (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton IS TRUE),
  enabled boolean NOT NULL DEFAULT false,
  gps_source_ready boolean NOT NULL DEFAULT false,
  gps_worker_last_seen_at timestamptz
);
ALTER TABLE private.gfleet_booking_geofence_settings OWNER TO postgres;
INSERT INTO private.gfleet_booking_geofence_settings(singleton,enabled) VALUES (true,false);
REVOKE ALL ON private.gfleet_booking_geofence_settings FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE private.gfleet_booking_boundary_candidates (
  candidate_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  created_by uuid NOT NULL REFERENCES public."USERS"(user_id),
  area_name text NOT NULL CHECK (length(btrim(area_name)) BETWEEN 1 AND 160),
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 1 AND 500),
  source_provider text NOT NULL CHECK (source_provider='nominatim'),
  source_id text NOT NULL CHECK (source_id ~ '^(node|way|relation)/[0-9]+$'),
  country text NOT NULL CHECK (length(btrim(country)) BETWEEN 1 AND 120),
  administrative_level text CHECK (administrative_level IS NULL OR administrative_level ~ '^[0-9]{1,2}$'),
  boundary_snapshot jsonb NOT NULL CHECK (boundary_snapshot->>'type' IN ('Polygon','MultiPolygon')),
  created_at timestamptz NOT NULL DEFAULT transaction_timestamp(),
  expires_at timestamptz NOT NULL DEFAULT (transaction_timestamp()+interval '15 minutes')
);
ALTER TABLE private.gfleet_booking_boundary_candidates OWNER TO postgres;
REVOKE ALL ON private.gfleet_booking_boundary_candidates FROM PUBLIC,anon,authenticated,service_role;

-- The booking PK makes this pair unique without updating or rewriting booking rows.
CREATE UNIQUE INDEX booking_geofence_booking_vehicle_key
  ON public."BOOKINGS"(booking_id,vehicle_id);

CREATE TABLE public."BOOKING_GEOFENCE_ASSIGNMENTS" (
  assignment_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id uuid NOT NULL,
  vehicle_id uuid NOT NULL,
  area_name text NOT NULL,
  display_name text NOT NULL,
  source_provider text NOT NULL CHECK (source_provider='nominatim'),
  source_id text NOT NULL CHECK (source_id ~ '^(node|way|relation)/[0-9]+$'),
  country text NOT NULL,
  administrative_level text,
  boundary_snapshot jsonb NOT NULL CHECK (boundary_snapshot->>'type' IN ('Polygon','MultiPolygon')),
  assigned_by uuid NOT NULL REFERENCES public."USERS"(user_id),
  assigned_at timestamptz NOT NULL DEFAULT transaction_timestamp(),
  activated_at timestamptz,
  deactivated_at timestamptz,
  cancelled_at timestamptz,
  cancelled_by uuid REFERENCES public."USERS"(user_id),
  assignment_status text NOT NULL CHECK (assignment_status IN ('ready','active','completed','cancelled','replaced','not_enforced')),
  UNIQUE (assignment_id,booking_id,vehicle_id),
  FOREIGN KEY (booking_id,vehicle_id) REFERENCES public."BOOKINGS"(booking_id,vehicle_id),
  CHECK ((assignment_status <> 'active') OR activated_at IS NOT NULL),
  CHECK ((assignment_status <> 'completed') OR deactivated_at IS NOT NULL),
  CHECK ((assignment_status <> 'cancelled') OR (cancelled_at IS NOT NULL AND cancelled_by IS NOT NULL AND deactivated_at IS NOT NULL))
);
ALTER TABLE public."BOOKING_GEOFENCE_ASSIGNMENTS" OWNER TO postgres;
ALTER TABLE public."BOOKING_GEOFENCE_ASSIGNMENTS" ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public."BOOKING_GEOFENCE_ASSIGNMENTS" FROM PUBLIC,anon,authenticated;
REVOKE ALL ON public."BOOKING_GEOFENCE_ASSIGNMENTS" FROM service_role;
CREATE UNIQUE INDEX booking_geofence_one_current_per_booking ON public."BOOKING_GEOFENCE_ASSIGNMENTS"(booking_id) WHERE assignment_status IN ('ready','active');
CREATE INDEX booking_geofence_booking_history ON public."BOOKING_GEOFENCE_ASSIGNMENTS"(booking_id,assigned_at DESC);

CREATE OR REPLACE FUNCTION private.gfleet_booking_assignment_snapshot_immutable()
RETURNS trigger LANGUAGE plpgsql SET search_path='' 
AS $fn$
BEGIN
  IF ROW(NEW.assignment_id,NEW.booking_id,NEW.vehicle_id,NEW.area_name,NEW.display_name,NEW.source_provider,NEW.source_id,
         NEW.country,NEW.administrative_level,NEW.boundary_snapshot,NEW.assigned_by,NEW.assigned_at)
     IS DISTINCT FROM
     ROW(OLD.assignment_id,OLD.booking_id,OLD.vehicle_id,OLD.area_name,OLD.display_name,OLD.source_provider,OLD.source_id,
         OLD.country,OLD.administrative_level,OLD.boundary_snapshot,OLD.assigned_by,OLD.assigned_at) THEN
    RAISE EXCEPTION 'GFLEET_GEOFENCE_SNAPSHOT_IMMUTABLE' USING ERRCODE='P0001';
  END IF;
  RETURN NEW;
END;
$fn$;
ALTER FUNCTION private.gfleet_booking_assignment_snapshot_immutable() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.gfleet_booking_assignment_snapshot_immutable() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER booking_geofence_snapshot_immutable BEFORE UPDATE ON public."BOOKING_GEOFENCE_ASSIGNMENTS"
  FOR EACH ROW EXECUTE FUNCTION private.gfleet_booking_assignment_snapshot_immutable();

-- Retire the superseded geometry-taking RPC if an earlier proposal was applied.
-- There must be no callable public overload that still accepts caller geometry.
DO $retire$
BEGIN
  IF to_regprocedure('public.gfleet_booking_geofence_assign(uuid,jsonb)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_assign(uuid,jsonb) FROM PUBLIC,anon,authenticated';
  END IF;
END;
$retire$;
DROP FUNCTION IF EXISTS public.gfleet_booking_geofence_assign(uuid,jsonb);

-- Existing GEOFENCE_EVENTS.geofence_id remains NOT NULL and continues to refer
-- to legacy GEOFENCE. Booking events use their own compatible relationship.
CREATE TABLE public."BOOKING_GEOFENCE_EVENTS" (
  event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  assignment_id uuid NOT NULL,
  booking_id uuid NOT NULL REFERENCES public."BOOKINGS"(booking_id),
  vehicle_id uuid NOT NULL REFERENCES public."VEHICLE"(vehicle_id),
  event_type text NOT NULL CHECK (event_type IN ('entry','exit')),
  latitude numeric NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude numeric NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  occurred_at timestamptz NOT NULL,
  idempotency_key text NOT NULL CHECK (length(idempotency_key) BETWEEN 8 AND 160),
  created_at timestamptz NOT NULL DEFAULT transaction_timestamp(),
  FOREIGN KEY (assignment_id,booking_id,vehicle_id) REFERENCES public."BOOKING_GEOFENCE_ASSIGNMENTS"(assignment_id,booking_id,vehicle_id),
  UNIQUE (assignment_id,idempotency_key)
);
ALTER TABLE public."BOOKING_GEOFENCE_EVENTS" OWNER TO postgres;
ALTER TABLE public."BOOKING_GEOFENCE_EVENTS" ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public."BOOKING_GEOFENCE_EVENTS" FROM PUBLIC,anon,authenticated;
REVOKE ALL ON public."BOOKING_GEOFENCE_EVENTS" FROM service_role;
CREATE INDEX booking_geofence_events_booking_time ON public."BOOKING_GEOFENCE_EVENTS"(booking_id,occurred_at DESC);

CREATE OR REPLACE FUNCTION public.gfleet_booking_boundary_candidate_register(p_candidate jsonb,p_created_by uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_id uuid;
BEGIN
  IF p_candidate IS NULL OR jsonb_typeof(p_candidate) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'GFLEET_INVALID_BOUNDARY_CANDIDATE' USING ERRCODE='P0001';
  END IF;
  IF (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(p_candidate) AS keys(k))
       IS DISTINCT FROM ARRAY['administrative_level','area_name','boundary_snapshot','country','display_name','source_id','source_provider']::text[]
     OR NOT EXISTS (SELECT 1 FROM public."USERS" u WHERE u.user_id=p_created_by AND u.role::text IN ('admin','staff') AND u.is_active IS TRUE)
     OR length(btrim(p_candidate->>'area_name')) NOT BETWEEN 1 AND 160
     OR length(btrim(p_candidate->>'display_name')) NOT BETWEEN 1 AND 500
     OR p_candidate->>'source_provider'<>'nominatim'
     OR p_candidate->>'source_id' !~ '^(node|way|relation)/[0-9]+$'
     OR length(btrim(p_candidate->>'country')) NOT BETWEEN 1 AND 120
     OR (p_candidate->>'administrative_level' IS NOT NULL AND p_candidate->>'administrative_level' !~ '^[0-9]{1,2}$')
     OR jsonb_typeof(p_candidate->'boundary_snapshot') IS DISTINCT FROM 'object'
     OR (p_candidate->'boundary_snapshot'->>'type' NOT IN ('Polygon','MultiPolygon'))
     OR jsonb_typeof(p_candidate->'boundary_snapshot'->'coordinates') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'GFLEET_INVALID_BOUNDARY_CANDIDATE' USING ERRCODE='P0001';
  END IF;
  DELETE FROM private.gfleet_booking_boundary_candidates WHERE expires_at<=transaction_timestamp();
  INSERT INTO private.gfleet_booking_boundary_candidates(created_by,area_name,display_name,source_provider,source_id,country,administrative_level,boundary_snapshot)
  VALUES (p_created_by,p_candidate->>'area_name',p_candidate->>'display_name',p_candidate->>'source_provider',p_candidate->>'source_id',p_candidate->>'country',nullif(p_candidate->>'administrative_level',''),p_candidate->'boundary_snapshot')
  RETURNING candidate_id INTO v_id;
  RETURN jsonb_build_object('candidate_id',v_id);
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_boundary_candidate_register(jsonb,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_boundary_candidate_register(jsonb,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_boundary_candidate_register(jsonb,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.gfleet_booking_geofence_worker_heartbeat(p_source_ready boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
BEGIN
  UPDATE private.gfleet_booking_geofence_settings
    SET gps_source_ready=p_source_ready,gps_worker_last_seen_at=clock_timestamp()
    WHERE singleton;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_GEOFENCE_SETTING_MISSING' USING ERRCODE='P0001'; END IF;
  RETURN jsonb_build_object('accepted',true);
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_geofence_worker_heartbeat(boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_worker_heartbeat(boolean) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_geofence_worker_heartbeat(boolean) TO service_role;

CREATE OR REPLACE FUNCTION public.gfleet_booking_geofence_status()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_enabled boolean; v_source_ready boolean; v_last_seen timestamptz;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_booking_staff_actor(true);
  SELECT enabled,gps_source_ready,gps_worker_last_seen_at INTO v_enabled,v_source_ready,v_last_seen
    FROM private.gfleet_booking_geofence_settings WHERE singleton;
  RETURN jsonb_build_object('enabled',coalesce(v_enabled,false),
    'gps_monitoring_operational',coalesce(v_enabled AND v_source_ready AND v_last_seen>clock_timestamp()-interval '90 seconds',false));
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_geofence_status() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_status() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_geofence_status() TO authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_geofence_set_enabled(p_enabled boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_setting private.gfleet_booking_geofence_settings%ROWTYPE;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_booking_staff_actor(true);
  IF v_actor.app_role <> 'admin' THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  SELECT * INTO v_setting FROM private.gfleet_booking_geofence_settings WHERE singleton FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_GEOFENCE_SETTING_MISSING' USING ERRCODE='P0001'; END IF;
  IF p_enabled AND (NOT coalesce(v_setting.gps_source_ready,false) OR v_setting.gps_worker_last_seen_at IS NULL
      OR v_setting.gps_worker_last_seen_at<=clock_timestamp()-interval '90 seconds') THEN
    RAISE EXCEPTION 'GFLEET_GEOFENCE_WORKER_UNAVAILABLE' USING ERRCODE='P0001';
  END IF;
  IF p_enabled AND EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE booking_status::text='Active') THEN
    RAISE EXCEPTION 'GFLEET_GEOFENCE_REQUIRES_ACTIVE_BOOKING_DRAIN' USING ERRCODE='P0001';
  END IF;
  UPDATE private.gfleet_booking_geofence_settings SET enabled=p_enabled WHERE singleton;
  INSERT INTO public."AUDIT_LOGS"(actor_id,action,entity_type,entity_id,old_values,new_values)
  VALUES (v_actor.profile_id,'booking.geofence.feature_switch','BOOKING_GEOFENCE_SETTINGS','singleton',NULL,jsonb_build_object('enabled',p_enabled));
  RETURN jsonb_build_object('enabled',p_enabled,'gps_monitoring_operational',
    p_enabled AND v_setting.gps_source_ready AND v_setting.gps_worker_last_seen_at>clock_timestamp()-interval '90 seconds');
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_geofence_set_enabled(boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_set_enabled(boolean) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_geofence_set_enabled(boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_geofence_get(p_booking_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_result jsonb;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_booking_staff_actor(true);
  IF NOT EXISTS (SELECT 1 FROM public."BOOKINGS" b WHERE b.booking_id=p_booking_id) THEN RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  SELECT jsonb_build_object('assignment_id',a.assignment_id,'booking_id',a.booking_id,'area_name',a.area_name,
    'display_name',a.display_name,'source_provider',a.source_provider,'source_id',a.source_id,'country',a.country,
    'administrative_level',a.administrative_level,'boundary_snapshot',a.boundary_snapshot,'assigned_by',a.assigned_by,
    'assigned_at',a.assigned_at,'activated_at',a.activated_at,'deactivated_at',a.deactivated_at,'cancelled_at',a.cancelled_at,
    'cancelled_by',a.cancelled_by,'assignment_status',a.assignment_status,
    'event_history',coalesce((SELECT jsonb_agg(jsonb_build_object('event_id',e.event_id,'event_type',e.event_type,'occurred_at',e.occurred_at) ORDER BY e.occurred_at)
      FROM public."BOOKING_GEOFENCE_EVENTS" e WHERE e.assignment_id=a.assignment_id),'[]'::jsonb))
  INTO v_result FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" a WHERE a.booking_id=p_booking_id ORDER BY a.assigned_at DESC LIMIT 1;
  RETURN jsonb_build_object('assignment',v_result);
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_geofence_get(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_get(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_geofence_get(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_geofence_assign(p_booking_id uuid,p_candidate_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_booking public."BOOKINGS"%ROWTYPE; v_candidate private.gfleet_booking_boundary_candidates%ROWTYPE; v_id uuid; v_result jsonb;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_booking_staff_actor(true);
  SELECT vehicle_id INTO v_booking.vehicle_id FROM public."BOOKINGS" WHERE booking_id=p_booking_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  PERFORM 1 FROM public."VEHICLE" WHERE vehicle_id=v_booking.vehicle_id FOR UPDATE;
  SELECT * INTO v_booking FROM public."BOOKINGS" WHERE booking_id=p_booking_id FOR UPDATE;
  IF v_booking.booking_status::text <> 'Approved' THEN RAISE EXCEPTION 'GFLEET_GEOFENCE_ASSIGNMENT_LOCKED' USING ERRCODE='P0001'; END IF;
  SELECT * INTO v_candidate FROM private.gfleet_booking_boundary_candidates c
    WHERE c.candidate_id=p_candidate_id AND c.created_by=v_actor.profile_id AND c.expires_at>transaction_timestamp() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_BOUNDARY_CANDIDATE_INVALID' USING ERRCODE='P0001'; END IF;
  PERFORM 1 FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE booking_id=p_booking_id AND assignment_status IN ('ready','active') FOR UPDATE;
  UPDATE public."BOOKING_GEOFENCE_ASSIGNMENTS" SET assignment_status='replaced',deactivated_at=transaction_timestamp()
    WHERE booking_id=p_booking_id AND assignment_status='ready';
  INSERT INTO public."BOOKING_GEOFENCE_ASSIGNMENTS"(booking_id,vehicle_id,area_name,display_name,source_provider,source_id,country,administrative_level,boundary_snapshot,assigned_by,assignment_status)
  VALUES (p_booking_id,v_booking.vehicle_id,v_candidate.area_name,v_candidate.display_name,v_candidate.source_provider,v_candidate.source_id,v_candidate.country,v_candidate.administrative_level,v_candidate.boundary_snapshot,v_actor.profile_id,'ready')
  RETURNING assignment_id INTO v_id;
  INSERT INTO public."AUDIT_LOGS"(actor_id,action,entity_type,entity_id,old_values,new_values)
  VALUES (v_actor.profile_id,'booking.geofence.assigned','BOOKING_GEOFENCE_ASSIGNMENTS',v_id::text,NULL,jsonb_build_object('booking_id',p_booking_id,'area_name',v_candidate.area_name,'source_id',v_candidate.source_id));
  SELECT jsonb_build_object('assignment_id',a.assignment_id,'booking_id',a.booking_id,'vehicle_id',a.vehicle_id,'area_name',a.area_name,'display_name',a.display_name,
    'source_provider',a.source_provider,'source_id',a.source_id,'country',a.country,'administrative_level',a.administrative_level,
    'boundary_snapshot',a.boundary_snapshot,'assigned_by',a.assigned_by,'assigned_at',a.assigned_at,'assignment_status',a.assignment_status,'event_history','[]'::jsonb)
    INTO v_result FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" a WHERE a.assignment_id=v_id;
  RETURN jsonb_build_object('assignment',v_result);
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_geofence_assign(uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_assign(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_geofence_assign(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_geofence_record_event(p_assignment_id uuid,p_event jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_assignment public."BOOKING_GEOFENCE_ASSIGNMENTS"%ROWTYPE; v_existing public."BOOKING_GEOFENCE_EVENTS"%ROWTYPE;
        v_booking public."BOOKINGS"%ROWTYPE; v_booking_id uuid; v_vehicle uuid; v_event_id uuid;
        v_event_at timestamptz; v_latitude numeric; v_longitude numeric; v_event_type text; v_key text;
BEGIN
  IF jsonb_typeof(p_event) IS DISTINCT FROM 'object' OR p_event->>'event_type' NOT IN ('entry','exit')
     OR jsonb_typeof(p_event->'latitude') IS DISTINCT FROM 'number'
     OR jsonb_typeof(p_event->'longitude') IS DISTINCT FROM 'number'
     OR (p_event->>'latitude')::numeric NOT BETWEEN -90 AND 90 OR (p_event->>'longitude')::numeric NOT BETWEEN -180 AND 180
     OR nullif(p_event->>'idempotency_key','') IS NULL OR nullif(p_event->>'occurred_at','') IS NULL THEN
    RAISE EXCEPTION 'GFLEET_INVALID_GEOFENCE_EVENT' USING ERRCODE='P0001';
  END IF;
  v_event_at:=(p_event->>'occurred_at')::timestamptz;
  v_latitude:=(p_event->>'latitude')::numeric;
  v_longitude:=(p_event->>'longitude')::numeric;
  v_event_type:=p_event->>'event_type';
  v_key:=p_event->>'idempotency_key';

  -- Keep lock order identical to pickup/return: vehicle, booking, assignment.
  -- This serializes event writes with return without holding assignment first.
  SELECT booking_id,vehicle_id INTO v_booking_id,v_vehicle FROM public."BOOKING_GEOFENCE_ASSIGNMENTS"
    WHERE assignment_id=p_assignment_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_GEOFENCE_ASSIGNMENT_INACTIVE' USING ERRCODE='P0001'; END IF;
  PERFORM 1 FROM public."VEHICLE" WHERE vehicle_id=v_vehicle FOR UPDATE;
  SELECT * INTO v_booking FROM public."BOOKINGS" WHERE booking_id=v_booking_id FOR UPDATE;
  IF NOT FOUND OR v_booking.vehicle_id<>v_vehicle THEN RAISE EXCEPTION 'GFLEET_GEOFENCE_BOOKING_MISMATCH' USING ERRCODE='P0001'; END IF;
  SELECT * INTO v_assignment FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE assignment_id=p_assignment_id FOR UPDATE;
  IF v_assignment.assignment_status='active' THEN
    IF v_booking.booking_status::text<>'Active' OR v_assignment.deactivated_at IS NOT NULL
       OR v_assignment.activated_at IS NULL OR v_event_at<v_assignment.activated_at OR v_event_at>clock_timestamp() THEN
      RAISE EXCEPTION 'GFLEET_GEOFENCE_EVENT_OUTSIDE_MONITORING_WINDOW' USING ERRCODE='P0001';
    END IF;
  ELSIF v_assignment.assignment_status='completed' THEN
    IF v_booking.booking_status::text<>'Completed' OR v_assignment.activated_at IS NULL OR v_assignment.deactivated_at IS NULL
       OR v_event_at<v_assignment.activated_at OR v_event_at>=v_assignment.deactivated_at THEN
      RAISE EXCEPTION 'GFLEET_GEOFENCE_EVENT_OUTSIDE_MONITORING_WINDOW' USING ERRCODE='P0001';
    END IF;
  ELSE
    RAISE EXCEPTION 'GFLEET_GEOFENCE_ASSIGNMENT_INACTIVE' USING ERRCODE='P0001';
  END IF;
  INSERT INTO public."BOOKING_GEOFENCE_EVENTS"(assignment_id,booking_id,vehicle_id,event_type,latitude,longitude,occurred_at,idempotency_key)
  VALUES (v_assignment.assignment_id,v_assignment.booking_id,v_assignment.vehicle_id,v_event_type,v_latitude,v_longitude,v_event_at,v_key)
  ON CONFLICT (assignment_id,idempotency_key) DO NOTHING RETURNING event_id INTO v_event_id;
  IF NOT FOUND THEN
    SELECT * INTO v_existing FROM public."BOOKING_GEOFENCE_EVENTS" WHERE assignment_id=p_assignment_id AND idempotency_key=v_key;
    IF v_existing.event_type<>v_event_type OR v_existing.latitude<>v_latitude
       OR v_existing.longitude<>v_longitude OR v_existing.occurred_at<>v_event_at THEN
      RAISE EXCEPTION 'GFLEET_GEOFENCE_EVENT_KEY_REUSED' USING ERRCODE='P0001';
    END IF;
    v_event_id:=v_existing.event_id;
  END IF;
  RETURN jsonb_build_object('event_id',v_event_id,'booking_id',v_assignment.booking_id,'vehicle_id',v_assignment.vehicle_id);
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_geofence_record_event(uuid,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_record_event(uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_geofence_record_event(uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.gfleet_booking_geofence_worker_active_assignments()
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
  SELECT jsonb_build_object('assignments',coalesce(jsonb_agg(jsonb_build_object(
    'assignment_id',a.assignment_id,'booking_id',a.booking_id,'vehicle_id',a.vehicle_id,
    'boundary_snapshot',a.boundary_snapshot,'activated_at',a.activated_at) ORDER BY a.activated_at), '[]'::jsonb))
  FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" a
  JOIN public."BOOKINGS" b ON b.booking_id=a.booking_id AND b.vehicle_id=a.vehicle_id
  WHERE a.assignment_status='active' AND b.booking_status::text='Active';
$fn$;
ALTER FUNCTION public.gfleet_booking_geofence_worker_active_assignments() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_geofence_worker_active_assignments() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_geofence_worker_active_assignments() TO service_role;

-- Authorization and booking transaction effects remain in the existing private
-- transition helper. Pickup locks the feature row first to serialize enablement.
CREATE OR REPLACE FUNCTION public.gfleet_booking_pickup(p_booking_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_vehicle uuid; v_enabled boolean; v_result jsonb;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_booking_staff_actor(true);
  SELECT enabled INTO v_enabled FROM private.gfleet_booking_geofence_settings WHERE singleton FOR SHARE;
  SELECT vehicle_id INTO v_vehicle FROM public."BOOKINGS" WHERE booking_id=p_booking_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  PERFORM 1 FROM public."VEHICLE" WHERE vehicle_id=v_vehicle FOR UPDATE;
  PERFORM 1 FROM public."BOOKINGS" WHERE booking_id=p_booking_id FOR UPDATE;
  IF coalesce(v_enabled,false) THEN
    PERFORM 1 FROM public."BOOKING_GEOFENCE_ASSIGNMENTS" WHERE booking_id=p_booking_id AND vehicle_id=v_vehicle AND assignment_status='ready' FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_GEOFENCE_ASSIGNMENT_MISSING' USING ERRCODE='P0001'; END IF;
  END IF;
  v_result := private.gfleet_booking_transition('pickup',p_booking_id,NULL);
  IF coalesce(v_enabled,false) THEN
    UPDATE public."BOOKING_GEOFENCE_ASSIGNMENTS" SET assignment_status='active',activated_at=clock_timestamp()
    WHERE booking_id=p_booking_id AND assignment_status='ready';
  ELSE
    UPDATE public."BOOKING_GEOFENCE_ASSIGNMENTS" SET assignment_status='not_enforced',deactivated_at=clock_timestamp()
    WHERE booking_id=p_booking_id AND assignment_status='ready';
  END IF;
  RETURN v_result;
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_pickup(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_pickup(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_pickup(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_return(p_booking_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_vehicle uuid; v_result jsonb;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_booking_staff_actor(true);
  SELECT vehicle_id INTO v_vehicle FROM public."BOOKINGS" WHERE booking_id=p_booking_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  PERFORM 1 FROM public."VEHICLE" WHERE vehicle_id=v_vehicle FOR UPDATE;
  PERFORM 1 FROM public."BOOKINGS" WHERE booking_id=p_booking_id FOR UPDATE;
  v_result := private.gfleet_booking_transition('return',p_booking_id,NULL);
  UPDATE public."BOOKING_GEOFENCE_ASSIGNMENTS" SET assignment_status='completed',deactivated_at=clock_timestamp()
    WHERE booking_id=p_booking_id AND assignment_status='active';
  RETURN v_result;
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_return(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_return(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_return(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_cancel(p_booking_id uuid,p_reason text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor record; v_result jsonb;
BEGIN
  SELECT * INTO v_actor FROM private.gfleet_booking_actor();
  v_result := private.gfleet_booking_transition('cancel',p_booking_id,p_reason);
  UPDATE public."BOOKING_GEOFENCE_ASSIGNMENTS"
    SET assignment_status='cancelled',deactivated_at=clock_timestamp(),cancelled_at=clock_timestamp(),cancelled_by=v_actor.profile_id
    WHERE booking_id=p_booking_id AND assignment_status IN ('ready','active');
  RETURN v_result;
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_cancel(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_cancel(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_cancel(uuid,text) TO authenticated;

COMMIT;
