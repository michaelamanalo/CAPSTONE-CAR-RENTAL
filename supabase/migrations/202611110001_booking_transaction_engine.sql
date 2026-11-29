-- G-FLEET Phase 2.3 transactional booking engine.
-- Apply ONLY to an approved disposable/staging database after the documented
-- preflight and business-rule approval. Never apply this file to production
-- without a separate change approval. No existing booking rows are rewritten.
-- Business assumptions (Asia/Manila local timestamps, ceil daily pricing,
-- Pending non-blocking; Rented vehicles may be reserved for future dates only
-- when an on-time Active rental is scheduled to end before pickup.
-- Availability dates and pricing rules remain subject to staging validation.

BEGIN;

DO $preflight$
DECLARE
  v_ext_schema text;
  v_opclass boolean;
BEGIN
  IF to_regclass('public."BOOKINGS"') IS NULL
     OR to_regclass('public."VEHICLE"') IS NULL
     OR to_regclass('public."USERS"') IS NULL
     OR to_regclass('public."BOOKING_STATUS_HISTORY"') IS NULL
     OR to_regclass('public."AUDIT_LOGS"') IS NULL THEN
    RAISE EXCEPTION 'G-FLEET booking migration preflight: required table missing';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('USERS','user_id'),('USERS','auth_user_id'),('USERS','role'),('USERS','is_active'),
      ('VEHICLE','vehicle_id'),('VEHICLE','rental_rate_per_day'),('VEHICLE','status'),('VEHICLE','is_active'),
      ('BOOKINGS','booking_id'),('BOOKINGS','customer_id'),('BOOKINGS','vehicle_id'),
      ('BOOKINGS','start_date'),('BOOKINGS','end_date'),('BOOKINGS','total_amount'),
      ('BOOKINGS','booking_status'),('BOOKINGS','created_at'),('BOOKINGS','approved_by'),
      ('BOOKINGS','approved_at'),('BOOKINGS','rejection_reason'),('BOOKINGS','cancellation_reason'),
      ('BOOKINGS','actual_pickup_at'),('BOOKINGS','actual_return_at'),
      ('BOOKING_STATUS_HISTORY','booking_id'),('BOOKING_STATUS_HISTORY','previous_status'),
      ('BOOKING_STATUS_HISTORY','new_status'),('BOOKING_STATUS_HISTORY','changed_by'),
      ('BOOKING_STATUS_HISTORY','reason'),
      ('AUDIT_LOGS','actor_id'),('AUDIT_LOGS','action'),('AUDIT_LOGS','entity_type'),
      ('AUDIT_LOGS','entity_id'),('AUDIT_LOGS','old_values'),('AUDIT_LOGS','new_values')
    ) AS required_columns(table_name,column_name)
    JOIN pg_catalog.pg_class c
      ON c.oid=pg_catalog.to_regclass(pg_catalog.format('public.%I',required_columns.table_name))
    LEFT JOIN pg_catalog.pg_attribute a
      ON a.attrelid=c.oid AND a.attname=required_columns.column_name
     AND a.attnum>0 AND NOT a.attisdropped
    WHERE a.attname IS NULL
  ) THEN
    RAISE EXCEPTION 'G-FLEET booking migration preflight: required application column missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_type t JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
                 WHERE n.nspname='public' AND t.typname='rental_booking_status')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_type t JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
                    WHERE n.nspname='public' AND t.typname='role')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_type t JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
                    WHERE n.nspname='public' AND t.typname='status') THEN
    RAISE EXCEPTION 'G-FLEET booking migration preflight: expected public enum types missing';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(ARRAY['BOOKINGS','VEHICLE','USERS','BOOKING_STATUS_HISTORY','AUDIT_LOGS','NOTIFICATIONS']) AS names(table_name)
    JOIN pg_catalog.pg_class c ON c.oid=pg_catalog.to_regclass(pg_catalog.format('public.%I',names.table_name))
    WHERE c.relrowsecurity IS NOT TRUE OR c.relforcerowsecurity IS TRUE
       OR c.relowner <> (SELECT oid FROM pg_catalog.pg_roles WHERE rolname='postgres')
  ) THEN RAISE EXCEPTION 'G-FLEET booking migration preflight: table owner or RLS mode differs'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='private' AND p.proname='gfleet_core_role' AND p.pronargs=0 AND p.prosecdef IS TRUE
      AND p.proowner=(SELECT oid FROM pg_catalog.pg_roles WHERE rolname='postgres')
      AND p.proconfig @> ARRAY['search_path=""']
      AND pg_catalog.has_function_privilege('authenticated',p.oid,'EXECUTE')
      AND NOT pg_catalog.has_function_privilege('anon',p.oid,'EXECUTE')
  ) THEN RAISE EXCEPTION 'G-FLEET booking migration preflight: core role helper security contract differs'; END IF;
  IF (SELECT array_agg(e.enumlabel ORDER BY e.enumlabel) FROM pg_catalog.pg_enum e
      JOIN pg_catalog.pg_type t ON t.oid=e.enumtypid JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
      WHERE n.nspname='public' AND t.typname='rental_booking_status')
       IS DISTINCT FROM ARRAY['Active','Approved','Cancelled','Completed','Pending']::text[]
     OR (SELECT array_agg(e.enumlabel ORDER BY e.enumlabel) FROM pg_catalog.pg_enum e
         JOIN pg_catalog.pg_type t ON t.oid=e.enumtypid JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
         WHERE n.nspname='public' AND t.typname='role')
       IS DISTINCT FROM ARRAY['admin','customer','staff']::text[] THEN
    RAISE EXCEPTION 'G-FLEET booking migration preflight: verified enum labels differ';
  END IF;
  IF (SELECT array_agg(e.enumlabel ORDER BY e.enumlabel) FROM pg_catalog.pg_enum e
      JOIN pg_catalog.pg_type t ON t.oid=e.enumtypid JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
      WHERE n.nspname='public' AND t.typname='status')
       IS DISTINCT FROM ARRAY['Available','Maintainance','Rented']::text[] THEN
    RAISE EXCEPTION 'G-FLEET booking migration preflight: vehicle status enum labels differ';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_enum e JOIN pg_catalog.pg_type t ON t.oid=e.enumtypid
                 JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
                 WHERE n.nspname='public' AND t.typname='status' AND e.enumlabel='Available')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_enum e JOIN pg_catalog.pg_type t ON t.oid=e.enumtypid
                    JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
                    WHERE n.nspname='public' AND t.typname='status' AND e.enumlabel='Rented')
     OR NOT EXISTS (SELECT 1 FROM pg_catalog.pg_enum e JOIN pg_catalog.pg_type t ON t.oid=e.enumtypid
                    JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
                    WHERE n.nspname='public' AND t.typname='status' AND e.enumlabel='Maintainance') THEN
    RAISE EXCEPTION 'G-FLEET booking migration preflight: expected vehicle status labels differ';
  END IF;
  IF EXISTS (SELECT 1 FROM public."BOOKINGS" WHERE end_date <= start_date) THEN
    RAISE EXCEPTION 'G-FLEET booking migration preflight: invalid existing booking interval';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public."BOOKINGS" a JOIN public."BOOKINGS" b
      ON a.vehicle_id=b.vehicle_id AND a.booking_id < b.booking_id
     AND pg_catalog.tsrange(a.start_date,a.end_date,'[)') && pg_catalog.tsrange(b.start_date,b.end_date,'[)')
     AND a.booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status)
     AND b.booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status)
  ) THEN RAISE EXCEPTION 'G-FLEET booking migration preflight: blocking overlap exists'; END IF;

  IF EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname='btree_gist') THEN
    SELECT n.nspname INTO v_ext_schema FROM pg_catalog.pg_extension x
      JOIN pg_catalog.pg_namespace n ON n.oid=x.extnamespace WHERE x.extname='btree_gist';
    IF v_ext_schema <> 'extensions' THEN
      RAISE EXCEPTION 'btree_gist is installed outside extensions schema; review before continuing';
    END IF;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_available_extensions WHERE name='btree_gist') THEN
      RAISE EXCEPTION 'btree_gist is unavailable; use reviewed lock-only alternative';
    END IF;
  END IF;
END;
$preflight$;

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions;

DO $opclass_check$
DECLARE v_opclass boolean;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM pg_catalog.pg_opclass c JOIN pg_catalog.pg_namespace n ON n.oid=c.opcnamespace
    JOIN pg_catalog.pg_am am ON am.oid=c.opcmethod JOIN pg_catalog.pg_type t ON t.oid=c.opcintype
    WHERE n.nspname='extensions' AND c.opcname='gist_uuid_ops' AND am.amname='gist' AND t.typname='uuid'
  ) INTO v_opclass;
  IF NOT v_opclass THEN RAISE EXCEPTION 'extensions.gist_uuid_ops for uuid is unavailable'; END IF;
END;
$opclass_check$;

ALTER TABLE public."BOOKINGS" ADD COLUMN idempotency_key text;
CREATE UNIQUE INDEX bookings_customer_idempotency_key_uq
  ON public."BOOKINGS" (customer_id, idempotency_key) WHERE idempotency_key IS NOT NULL;

ALTER TABLE public."BOOKINGS" ADD CONSTRAINT bookings_no_approved_active_overlap
  EXCLUDE USING gist (
    vehicle_id extensions.gist_uuid_ops WITH =,
    (tsrange(start_date, end_date, '[)')) WITH &&
  ) WHERE (booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status));

-- Remove only the reported broad direct write paths and anonymous reads. Preserve
-- authenticated SELECT grants and all existing RLS policies used by Phase 1.
REVOKE INSERT, UPDATE, DELETE ON public."BOOKINGS" FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public."BOOKING_STATUS_HISTORY", public."AUDIT_LOGS", public."NOTIFICATIONS" FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public."USERS", public."VEHICLE" FROM anon, authenticated;
REVOKE SELECT ON public."BOOKINGS", public."BOOKING_STATUS_HISTORY", public."AUDIT_LOGS", public."NOTIFICATIONS", public."USERS", public."VEHICLE" FROM anon;

-- Separate database-side kill switch: direct PostgREST RPC calls remain disabled
-- until an owner explicitly enables the engine after business/staging approval.
CREATE TABLE private.gfleet_booking_engine_settings (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton IS TRUE),
  enabled boolean NOT NULL DEFAULT false
);
ALTER TABLE private.gfleet_booking_engine_settings OWNER TO postgres;
INSERT INTO private.gfleet_booking_engine_settings (singleton,enabled) VALUES (true,false);
REVOKE ALL ON TABLE private.gfleet_booking_engine_settings FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.gfleet_booking_actor()
RETURNS TABLE(profile_id uuid, app_role text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_auth_id uuid; v_role text; v_count integer;
BEGIN
  v_auth_id := auth.uid();
  IF v_auth_id IS NULL THEN RAISE EXCEPTION 'GFLEET_UNAUTHENTICATED' USING ERRCODE='P0001'; END IF;
  SELECT count(*) INTO v_count FROM public."USERS" u WHERE u.auth_user_id=v_auth_id AND u.is_active IS TRUE;
  IF v_count <> 1 THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  SELECT u.user_id,u.role::text INTO profile_id,v_role FROM public."USERS" u WHERE u.auth_user_id=v_auth_id AND u.is_active IS TRUE;
  IF private.gfleet_core_role()::text IS DISTINCT FROM v_role THEN
    RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.gfleet_booking_engine_settings s WHERE s.singleton IS TRUE AND s.enabled IS TRUE) THEN
    RAISE EXCEPTION 'GFLEET_BOOKING_DISABLED' USING ERRCODE='P0001';
  END IF;
  app_role := v_role;
  RETURN NEXT;
END;
$fn$;
ALTER FUNCTION private.gfleet_booking_actor() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.gfleet_booking_actor() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.gfleet_booking_write_audit(
  p_actor uuid, p_action text, p_booking_id uuid, p_old_status text, p_new_status text
) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
  INSERT INTO public."AUDIT_LOGS" (actor_id, action, entity_type, entity_id, old_values, new_values)
  VALUES (p_actor, p_action, 'BOOKINGS', p_booking_id::text,
          pg_catalog.jsonb_build_object('booking_status',p_old_status),
          pg_catalog.jsonb_build_object('booking_status',p_new_status));
$fn$;
ALTER FUNCTION private.gfleet_booking_write_audit(uuid,text,uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.gfleet_booking_write_audit(uuid,text,uuid,text,text) FROM PUBLIC, anon, authenticated;

-- Centralized eligibility predicate used consistently for create, approve, and availability.
-- Pending remains non-blocking; Approved/Active date overlap is checked elsewhere.
-- A Rented vehicle requires a currently Active booking with a scheduled return
-- on or before the requested start. Overdue, unreturned rentals block booking.
-- A reservation starting in the past is not permitted for a currently Rented vehicle.
CREATE OR REPLACE FUNCTION private.gfleet_vehicle_eligible(
  p_vehicle_id uuid, p_start_date timestamp without time zone
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
  SELECT EXISTS (
    SELECT 1 FROM public."VEHICLE" v
    WHERE v.vehicle_id = p_vehicle_id
      AND v.is_active IS TRUE
      AND p_start_date IS NOT NULL
      AND (
        v.status = 'Available'::public.status
        OR (
          v.status = 'Rented'::public.status
          AND p_start_date > (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
          AND EXISTS (
            SELECT 1 FROM public."BOOKINGS" current_rental
            WHERE current_rental.vehicle_id = v.vehicle_id
              AND current_rental.booking_status = 'Active'::public.rental_booking_status
              AND current_rental.actual_return_at IS NULL
              AND current_rental.end_date > (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
              AND current_rental.end_date <= p_start_date
          )
        )
      )
      AND NOT EXISTS (
        SELECT 1 FROM public."BOOKINGS" overdue_rental
        WHERE overdue_rental.vehicle_id = v.vehicle_id
          AND overdue_rental.booking_status = 'Active'::public.rental_booking_status
          AND overdue_rental.actual_return_at IS NULL
          AND overdue_rental.end_date <= (pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila')
      )
  );
$fn$;
ALTER FUNCTION private.gfleet_vehicle_eligible(uuid,timestamp without time zone) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.gfleet_vehicle_eligible(uuid,timestamp without time zone)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.gfleet_booking_transition(p_action text, p_booking_id uuid, p_reason text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor uuid; v_role text; v_vehicle uuid; b public."BOOKINGS"%ROWTYPE; v_old text; v_new text;
BEGIN
  SELECT profile_id, app_role INTO v_actor, v_role FROM private.gfleet_booking_actor();
  SELECT vehicle_id INTO v_vehicle FROM public."BOOKINGS" WHERE booking_id=p_booking_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  PERFORM 1 FROM public."VEHICLE" WHERE vehicle_id=v_vehicle FOR UPDATE;
  SELECT * INTO b FROM public."BOOKINGS" WHERE booking_id=p_booking_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  v_old := b.booking_status::text;

  IF p_action='cancel' AND v_role='customer' AND b.customer_id<>v_actor THEN
    RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001';
  END IF;
  IF p_action IN ('approve','reject','pickup','return') AND v_role NOT IN ('admin','staff') THEN
    RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001';
  END IF;
  IF p_action='cancel' AND v_role NOT IN ('admin','staff','customer') THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;

  IF p_action='approve' THEN
    IF v_old<>'Pending' THEN RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION' USING ERRCODE='P0001'; END IF;
    IF NOT private.gfleet_vehicle_eligible(v_vehicle,b.start_date) THEN
      RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
    IF EXISTS (SELECT 1 FROM public."BOOKINGS" x WHERE x.vehicle_id=v_vehicle AND x.booking_id<>p_booking_id
      AND x.booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status)
      AND pg_catalog.tsrange(x.start_date,x.end_date,'[)') && pg_catalog.tsrange(b.start_date,b.end_date,'[)')) THEN
      RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
    v_new:='Approved';
    UPDATE public."BOOKINGS" SET booking_status='Approved', approved_by=v_actor, approved_at=pg_catalog.transaction_timestamp() WHERE booking_id=p_booking_id RETURNING * INTO b;
  ELSIF p_action='reject' THEN
    IF v_old<>'Pending' THEN RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION' USING ERRCODE='P0001'; END IF;
    IF p_reason IS NULL OR pg_catalog.length(pg_catalog.btrim(p_reason))=0 OR pg_catalog.length(p_reason)>1000 THEN RAISE EXCEPTION 'GFLEET_INVALID_REASON' USING ERRCODE='P0001'; END IF;
    v_new:='Cancelled'; UPDATE public."BOOKINGS" SET booking_status='Cancelled', rejection_reason=p_reason WHERE booking_id=p_booking_id RETURNING * INTO b;
  ELSIF p_action='cancel' THEN
    IF (v_role='customer' AND v_old<>'Pending') OR (v_role IN ('admin','staff') AND v_old NOT IN ('Pending','Approved')) THEN RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION' USING ERRCODE='P0001'; END IF;
    IF p_reason IS NOT NULL AND (pg_catalog.length(pg_catalog.btrim(p_reason))=0 OR pg_catalog.length(p_reason)>1000) THEN RAISE EXCEPTION 'GFLEET_INVALID_REASON' USING ERRCODE='P0001'; END IF;
    v_new:='Cancelled'; UPDATE public."BOOKINGS" SET booking_status='Cancelled', cancellation_reason=p_reason WHERE booking_id=p_booking_id RETURNING * INTO b;
  ELSIF p_action='pickup' THEN
    IF v_old<>'Approved' THEN RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION' USING ERRCODE='P0001'; END IF;
    v_new:='Active'; UPDATE public."BOOKINGS" SET booking_status='Active', actual_pickup_at=pg_catalog.transaction_timestamp() WHERE booking_id=p_booking_id RETURNING * INTO b;
  ELSIF p_action='return' THEN
    IF v_old<>'Active' THEN RAISE EXCEPTION 'GFLEET_INVALID_TRANSITION' USING ERRCODE='P0001'; END IF;
    v_new:='Completed'; UPDATE public."BOOKINGS" SET booking_status='Completed', actual_return_at=pg_catalog.transaction_timestamp() WHERE booking_id=p_booking_id RETURNING * INTO b;
  ELSE RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT' USING ERRCODE='P0001'; END IF;

  INSERT INTO public."BOOKING_STATUS_HISTORY" (booking_id,previous_status,new_status,changed_by,reason)
    VALUES (p_booking_id,v_old,v_new,v_actor,p_reason);
  PERFORM private.gfleet_booking_write_audit(v_actor,'booking.'||p_action,p_booking_id,v_old,v_new);
  RETURN pg_catalog.jsonb_build_object('booking',pg_catalog.jsonb_build_object(
    'booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,
    'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,
    'booking_status',b.booking_status,'created_at',b.created_at));
END;
$fn$;
ALTER FUNCTION private.gfleet_booking_transition(text,uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.gfleet_booking_transition(text,uuid,text) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_create(p_vehicle_id uuid,p_start_date timestamp without time zone,p_end_date timestamp without time zone,p_idempotency_key text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor uuid; v_role text; v_rate integer; v_days numeric; v_amount numeric; b public."BOOKINGS"%ROWTYPE;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_actor();
  IF v_role<>'customer' THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date-p_start_date<INTERVAL '1 day' OR p_idempotency_key IS NULL OR p_idempotency_key !~ '^[A-Za-z0-9._~-]{8,128}$' THEN
    RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT' USING ERRCODE='P0001'; END IF;
  SELECT vehicle_id INTO b.vehicle_id FROM public."BOOKINGS" WHERE customer_id=v_actor AND idempotency_key=p_idempotency_key;
  IF FOUND THEN
    SELECT * INTO b FROM public."BOOKINGS" WHERE customer_id=v_actor AND idempotency_key=p_idempotency_key;
    IF b.vehicle_id<>p_vehicle_id OR b.start_date<>p_start_date OR b.end_date<>p_end_date THEN RAISE EXCEPTION 'GFLEET_IDEMPOTENCY_KEY_REUSED' USING ERRCODE='P0001'; END IF;
    RETURN pg_catalog.jsonb_build_object('replayed',true,'booking',pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,'booking_status',b.booking_status,'created_at',b.created_at));
  END IF;
  PERFORM 1 FROM public."VEHICLE" WHERE vehicle_id=p_vehicle_id FOR UPDATE;
  IF NOT private.gfleet_vehicle_eligible(p_vehicle_id,p_start_date) THEN
    RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
  SELECT rental_rate_per_day INTO v_rate FROM public."VEHICLE" WHERE vehicle_id=p_vehicle_id;
  IF NOT FOUND OR v_rate<0 THEN RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
  v_days:=pg_catalog.ceil(extract(epoch FROM (p_end_date-p_start_date))/86400.0);
  IF v_days<1 THEN v_days:=1; END IF;
  v_amount:=v_rate*v_days;
  INSERT INTO public."BOOKINGS" (customer_id,vehicle_id,start_date,end_date,total_amount,booking_status,created_at,idempotency_key)
    VALUES (v_actor,p_vehicle_id,p_start_date,p_end_date,v_amount,'Pending',pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila',p_idempotency_key)
    ON CONFLICT (customer_id,idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING
    RETURNING * INTO b;
  IF NOT FOUND THEN
    SELECT * INTO b FROM public."BOOKINGS" WHERE customer_id=v_actor AND idempotency_key=p_idempotency_key;
    IF b.vehicle_id<>p_vehicle_id OR b.start_date<>p_start_date OR b.end_date<>p_end_date THEN RAISE EXCEPTION 'GFLEET_IDEMPOTENCY_KEY_REUSED' USING ERRCODE='P0001'; END IF;
    RETURN pg_catalog.jsonb_build_object('replayed',true,'booking',pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,'booking_status',b.booking_status,'created_at',b.created_at));
  END IF;
  INSERT INTO public."BOOKING_STATUS_HISTORY" (booking_id,previous_status,new_status,changed_by,reason) VALUES (b.booking_id,NULL,'Pending',v_actor,NULL);
  PERFORM private.gfleet_booking_write_audit(v_actor,'booking.create',b.booking_id,NULL,'Pending');
  RETURN pg_catalog.jsonb_build_object('replayed',false,'booking',pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,'booking_status',b.booking_status,'created_at',b.created_at));
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_create(uuid,timestamp without time zone,timestamp without time zone,text) OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.gfleet_booking_availability(p_vehicle_id uuid,p_start_date timestamp without time zone,p_end_date timestamp without time zone)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' SET row_security=off
AS $fn$
DECLARE v_actor uuid; v_role text; v_available boolean;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_actor();
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date-p_start_date<INTERVAL '1 day' THEN RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT' USING ERRCODE='P0001'; END IF;
  SELECT (private.gfleet_vehicle_eligible(v.vehicle_id,p_start_date)
    AND NOT EXISTS (SELECT 1 FROM public."BOOKINGS" b WHERE b.vehicle_id=v.vehicle_id
      AND b.booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status)
      AND pg_catalog.tsrange(b.start_date,b.end_date,'[)') && pg_catalog.tsrange(p_start_date,p_end_date,'[)')))
    INTO v_available FROM public."VEHICLE" v WHERE v.vehicle_id=p_vehicle_id;
  IF v_available IS NULL THEN RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
  RETURN pg_catalog.jsonb_build_object('vehicle_id',p_vehicle_id,'start_date',p_start_date,'end_date',p_end_date,'available',v_available);
END;
$fn$;
ALTER FUNCTION public.gfleet_booking_availability(uuid,timestamp without time zone,timestamp without time zone) OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.gfleet_booking_approve(p_booking_id uuid) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' SET row_security=off AS $fn$ SELECT private.gfleet_booking_transition('approve',p_booking_id,NULL) $fn$;
CREATE OR REPLACE FUNCTION public.gfleet_booking_reject(p_booking_id uuid,p_reason text) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' SET row_security=off AS $fn$ SELECT private.gfleet_booking_transition('reject',p_booking_id,p_reason) $fn$;
CREATE OR REPLACE FUNCTION public.gfleet_booking_cancel(p_booking_id uuid,p_reason text DEFAULT NULL) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' SET row_security=off AS $fn$ SELECT private.gfleet_booking_transition('cancel',p_booking_id,p_reason) $fn$;
CREATE OR REPLACE FUNCTION public.gfleet_booking_pickup(p_booking_id uuid) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' SET row_security=off AS $fn$ SELECT private.gfleet_booking_transition('pickup',p_booking_id,NULL) $fn$;
CREATE OR REPLACE FUNCTION public.gfleet_booking_return(p_booking_id uuid) RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' SET row_security=off AS $fn$ SELECT private.gfleet_booking_transition('return',p_booking_id,NULL) $fn$;

ALTER FUNCTION public.gfleet_booking_approve(uuid) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_reject(uuid,text) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_cancel(uuid,text) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_pickup(uuid) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_return(uuid) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.gfleet_booking_create(uuid,timestamp without time zone,timestamp without time zone,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_availability(uuid,timestamp without time zone,timestamp without time zone) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_approve(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_reject(uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_cancel(uuid,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_pickup(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_return(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_create(uuid,timestamp without time zone,timestamp without time zone,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_availability(uuid,timestamp without time zone,timestamp without time zone) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_approve(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_reject(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_cancel(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_pickup(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_return(uuid) TO authenticated;

COMMIT;
