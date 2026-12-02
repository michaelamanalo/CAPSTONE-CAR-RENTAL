-- REVIEW ONLY: do not apply until schema, RLS, and business approval are complete.
-- This additive proposal assumes the booking transaction engine migration is installed.
BEGIN;

DO $guard$
BEGIN
  IF to_regclass('public."BOOKINGS"') IS NULL
     OR to_regclass('public."USERS"') IS NULL
     OR to_regclass('public."VEHICLE"') IS NULL
     OR to_regclass('public."BOOKING_STATUS_HISTORY"') IS NULL
     OR to_regclass('private.gfleet_booking_engine_settings') IS NULL
     OR to_regprocedure('private.gfleet_vehicle_eligible(uuid,timestamp without time zone)') IS NULL THEN
    RAISE EXCEPTION 'booking staff proposal preflight: required booking engine object missing';
  END IF;
  IF EXISTS (
    SELECT 1 FROM (VALUES
      ('BOOKINGS','idempotency_key'),('BOOKINGS','actual_pickup_at'),('BOOKINGS','actual_return_at'),
      ('BOOKINGS','rejection_reason'),('BOOKINGS','cancellation_reason'),('USERS','name'),
      ('USERS','email'),('USERS','phone_number'),('VEHICLE','rental_rate_per_day'),
      ('VEHICLE','brand'),('VEHICLE','model_name'),('VEHICLE','plate_number'),
      ('BOOKING_STATUS_HISTORY','previous_status'),('BOOKING_STATUS_HISTORY','new_status'),
      ('BOOKING_STATUS_HISTORY','changed_by'),('BOOKING_STATUS_HISTORY','reason'),
      ('USERS','user_id'),('USERS','auth_user_id'),('USERS','role'),('USERS','is_active'),
      ('USERS','name'),('USERS','email'),('USERS','phone_number'),('USERS','created_at'),
      ('AUDIT_LOGS','actor_id'),('AUDIT_LOGS','action'),('AUDIT_LOGS','entity_type'),
      ('AUDIT_LOGS','entity_id'),('AUDIT_LOGS','old_values'),('AUDIT_LOGS','new_values')
    ) AS required(table_name,column_name)
    WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns c
      WHERE c.table_schema='public' AND c.table_name=required.table_name AND c.column_name=required.column_name)
  ) THEN RAISE EXCEPTION 'booking staff proposal preflight: required application column missing'; END IF;
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_attribute a
    WHERE a.attrelid='public."USERS"'::regclass AND a.attname='auth_user_id'
      AND a.attnotnull AND NOT a.attisdropped
  ) THEN RAISE EXCEPTION 'booking staff proposal preflight: USERS.auth_user_id must permit NULL walk-in profiles'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_attrdef d JOIN pg_catalog.pg_attribute a ON a.attrelid=d.adrelid AND a.attnum=d.adnum
    WHERE d.adrelid='public."USERS"'::regclass AND a.attname='user_id'
  ) THEN RAISE EXCEPTION 'booking staff proposal preflight: USERS.user_id needs a verified database default before staff profile creation'; END IF;
END;
$guard$;

CREATE OR REPLACE FUNCTION private.gfleet_booking_staff_actor(p_require_engine boolean DEFAULT false)
RETURNS TABLE(profile_id uuid, app_role text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_auth_id uuid; v_count integer; v_role text;
BEGIN
  v_auth_id := auth.uid();
  IF v_auth_id IS NULL THEN RAISE EXCEPTION 'GFLEET_UNAUTHENTICATED' USING ERRCODE='P0001'; END IF;
  SELECT count(*) INTO v_count FROM public."USERS" u WHERE u.auth_user_id=v_auth_id AND u.is_active IS TRUE AND u.role::text IN ('admin','staff');
  IF v_count <> 1 THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  SELECT u.user_id,u.role::text INTO profile_id,v_role FROM public."USERS" u WHERE u.auth_user_id=v_auth_id AND u.is_active IS TRUE;
  IF private.gfleet_core_role()::text IS DISTINCT FROM v_role THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  IF p_require_engine AND NOT EXISTS (SELECT 1 FROM private.gfleet_booking_engine_settings s WHERE s.singleton AND s.enabled) THEN
    RAISE EXCEPTION 'GFLEET_BOOKING_DISABLED' USING ERRCODE='P0001';
  END IF;
  app_role := v_role;
  RETURN NEXT;
END;
$fn$;
ALTER FUNCTION private.gfleet_booking_staff_actor(boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.gfleet_booking_staff_actor(boolean) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.gfleet_booking_engine_status()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_actor uuid; v_role text; v_enabled boolean;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_staff_actor(false);
  SELECT s.enabled INTO v_enabled FROM private.gfleet_booking_engine_settings s WHERE s.singleton;
  RETURN pg_catalog.jsonb_build_object('enabled',coalesce(v_enabled,false),'staff_rpcs_ready',true,
    'customer_create_ready',pg_catalog.to_regprocedure('public.gfleet_booking_customer_create(text,text,text)') IS NOT NULL);
END;
$fn$;

-- Staff-created walk-in profiles remain unlinked to Supabase Auth. Account linking
-- requires a separately verified identity flow and is intentionally not performed here.
CREATE OR REPLACE FUNCTION public.gfleet_booking_customer_create(
  p_name text, p_email text DEFAULT NULL, p_phone_number text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_actor uuid; v_role text; v_customer_id uuid;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_staff_actor(true);
  IF pg_catalog.length(pg_catalog.btrim(coalesce(p_name,''))) NOT BETWEEN 2 AND 120
    OR pg_catalog.length(pg_catalog.btrim(coalesce(p_phone_number,''))) NOT BETWEEN 7 AND 40
    OR (p_email IS NOT NULL AND pg_catalog.length(pg_catalog.btrim(p_email)) > 254) THEN
    RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT' USING ERRCODE='P0001';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('walkin-phone:'||pg_catalog.btrim(p_phone_number),0));
  IF EXISTS (SELECT 1 FROM public."USERS" u WHERE u.is_active IS TRUE AND u.role::text='customer'
      AND pg_catalog.btrim(coalesce(u.phone_number,''))=pg_catalog.btrim(p_phone_number)) THEN
    RAISE EXCEPTION 'GFLEET_CUSTOMER_EXISTS' USING ERRCODE='P0001';
  END IF;
  INSERT INTO public."USERS" (name,email,phone_number,role,is_active,auth_user_id,created_at)
    VALUES (
      pg_catalog.btrim(p_name),
      NULLIF(pg_catalog.btrim(coalesce(p_email,'')),''),
      pg_catalog.btrim(p_phone_number),
      'customer',
      true,
      NULL,
      pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila'
    )
    RETURNING user_id INTO STRICT v_customer_id;
  INSERT INTO public."AUDIT_LOGS" (actor_id,action,entity_type,entity_id,old_values,new_values)
    VALUES (v_actor,'booking.walkin_customer_create','USERS',v_customer_id::text,NULL,
      pg_catalog.jsonb_build_object('customer_id',v_customer_id,'auth_user_id',NULL,'created_by_staff',true));
  RETURN pg_catalog.jsonb_build_object('customer_id',v_customer_id,'name',pg_catalog.btrim(p_name),
    'email',NULLIF(pg_catalog.btrim(coalesce(p_email,'')),''),'phone_number',pg_catalog.btrim(p_phone_number),'auth_user_id',NULL);
END;
$fn$;

CREATE OR REPLACE FUNCTION public.gfleet_booking_staff_list(
  p_limit integer DEFAULT 50, p_offset integer DEFAULT 0, p_status text DEFAULT NULL,
  p_search text DEFAULT NULL, p_date_from date DEFAULT NULL, p_date_to date DEFAULT NULL,
  p_customer_id uuid DEFAULT NULL, p_vehicle_id uuid DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_actor uuid; v_role text; v_rows jsonb; v_total bigint;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_staff_actor(false);
  IF p_limit NOT BETWEEN 1 AND 100 OR p_offset < 0 OR (p_status IS NOT NULL AND p_status NOT IN ('Pending','Approved','Active','Completed','Cancelled')) THEN
    RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT' USING ERRCODE='P0001';
  END IF;
  SELECT count(*) INTO v_total FROM public."BOOKINGS" b
    JOIN public."USERS" c ON c.user_id=b.customer_id JOIN public."VEHICLE" v ON v.vehicle_id=b.vehicle_id
    WHERE (p_status IS NULL OR b.booking_status::text=p_status)
      AND (p_date_from IS NULL OR b.start_date::date>=p_date_from) AND (p_date_to IS NULL OR b.end_date::date<=p_date_to)
      AND (p_customer_id IS NULL OR b.customer_id=p_customer_id) AND (p_vehicle_id IS NULL OR b.vehicle_id=p_vehicle_id)
      AND (p_search IS NULL OR p_search='' OR c.name ILIKE '%'||p_search||'%' OR c.email ILIKE '%'||p_search||'%' OR c.phone_number ILIKE '%'||p_search||'%'
        OR v.plate_number ILIKE '%'||p_search||'%' OR v.model_name ILIKE '%'||p_search||'%');
  SELECT coalesce(pg_catalog.jsonb_agg(row_data ORDER BY row_data->>'start_date' DESC),'[]'::jsonb) INTO v_rows FROM (
    SELECT pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'customer_name',c.name,
      'customer_email',c.email,'customer_phone',c.phone_number,'vehicle_id',b.vehicle_id,'vehicle_name',pg_catalog.concat_ws(' ',v.brand,v.model_name),
      'vehicle_plate',v.plate_number,'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,
      'booking_status',b.booking_status,'created_at',b.created_at) AS row_data
    FROM public."BOOKINGS" b JOIN public."USERS" c ON c.user_id=b.customer_id JOIN public."VEHICLE" v ON v.vehicle_id=b.vehicle_id
    WHERE (p_status IS NULL OR b.booking_status::text=p_status)
      AND (p_date_from IS NULL OR b.start_date::date>=p_date_from) AND (p_date_to IS NULL OR b.end_date::date<=p_date_to)
      AND (p_customer_id IS NULL OR b.customer_id=p_customer_id) AND (p_vehicle_id IS NULL OR b.vehicle_id=p_vehicle_id)
      AND (p_search IS NULL OR p_search='' OR c.name ILIKE '%'||p_search||'%' OR c.email ILIKE '%'||p_search||'%' OR c.phone_number ILIKE '%'||p_search||'%'
        OR v.plate_number ILIKE '%'||p_search||'%' OR v.model_name ILIKE '%'||p_search||'%')
    ORDER BY b.start_date DESC,b.booking_id LIMIT p_limit OFFSET p_offset
  ) q;
  RETURN pg_catalog.jsonb_build_object('bookings',v_rows,'total_count',v_total);
END;
$fn$;

CREATE OR REPLACE FUNCTION public.gfleet_booking_staff_detail(p_booking_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_actor uuid; v_role text; v_booking jsonb; v_customer jsonb; v_vehicle jsonb; v_history jsonb;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_staff_actor(false);
  SELECT pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,
    'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,'booking_status',b.booking_status,
    'created_at',b.created_at,'actual_pickup_at',b.actual_pickup_at,'actual_return_at',b.actual_return_at,
    'rejection_reason',b.rejection_reason,'cancellation_reason',b.cancellation_reason) INTO v_booking
    FROM public."BOOKINGS" b WHERE b.booking_id=p_booking_id;
  IF v_booking IS NULL THEN RAISE EXCEPTION 'GFLEET_BOOKING_NOT_FOUND' USING ERRCODE='P0001'; END IF;
  SELECT pg_catalog.jsonb_build_object('user_id',c.user_id,'name',c.name,'email',c.email,'phone_number',c.phone_number) INTO v_customer
    FROM public."USERS" c WHERE c.user_id=(v_booking->>'customer_id')::uuid;
  SELECT pg_catalog.jsonb_build_object('vehicle_id',v.vehicle_id,'name',pg_catalog.concat_ws(' ',v.brand,v.model_name),'plate_number',v.plate_number,'rental_rate_per_day',v.rental_rate_per_day) INTO v_vehicle
    FROM public."VEHICLE" v WHERE v.vehicle_id=(v_booking->>'vehicle_id')::uuid;
  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('previous_status',h.previous_status,'new_status',h.new_status,'changed_by',h.changed_by,'reason',h.reason)),'[]'::jsonb)
    INTO v_history FROM public."BOOKING_STATUS_HISTORY" h WHERE h.booking_id=p_booking_id;
  RETURN pg_catalog.jsonb_build_object('booking',v_booking,'customer',v_customer,'vehicle',v_vehicle,'status_history',v_history);
END;
$fn$;

CREATE OR REPLACE FUNCTION public.gfleet_booking_customer_search(p_search text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_actor uuid; v_role text; v_customers jsonb;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_staff_actor(false);
  IF p_search IS NULL OR pg_catalog.length(pg_catalog.btrim(p_search)) < 2 OR pg_catalog.length(p_search)>100 THEN RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT' USING ERRCODE='P0001'; END IF;
  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('customer_id',u.user_id,'name',u.name,'email',u.email,'phone_number',u.phone_number)),'[]'::jsonb)
    INTO v_customers FROM (SELECT user_id,name,email,phone_number FROM public."USERS"
      WHERE is_active IS TRUE AND role::text='customer' AND (name ILIKE '%'||pg_catalog.btrim(p_search)||'%' OR email ILIKE '%'||pg_catalog.btrim(p_search)||'%' OR phone_number ILIKE '%'||pg_catalog.btrim(p_search)||'%')
      ORDER BY name LIMIT 20) u;
  RETURN pg_catalog.jsonb_build_object('customers',v_customers);
END;
$fn$;

CREATE OR REPLACE FUNCTION public.gfleet_booking_create_staff(
  p_customer_id uuid,p_vehicle_id uuid,p_start_date timestamp without time zone,p_end_date timestamp without time zone,p_idempotency_key text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' SET row_security = off
AS $fn$
DECLARE v_actor uuid; v_role text; v_rate integer; v_days numeric; v_amount numeric; b public."BOOKINGS"%ROWTYPE;
BEGIN
  SELECT profile_id,app_role INTO v_actor,v_role FROM private.gfleet_booking_staff_actor(true);
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date<=p_start_date
    OR p_end_date-p_start_date<INTERVAL '1 day'
    OR p_idempotency_key IS NULL OR p_idempotency_key !~ '^[A-Za-z0-9._~-]{8,128}$' THEN
    RAISE EXCEPTION 'GFLEET_INVALID_BOOKING_INPUT' USING ERRCODE='P0001';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public."USERS" WHERE user_id=p_customer_id AND role::text='customer' AND is_active IS TRUE) THEN RAISE EXCEPTION 'GFLEET_FORBIDDEN' USING ERRCODE='P0001'; END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_customer_id::text||':'||p_idempotency_key,0));
  SELECT * INTO b FROM public."BOOKINGS" WHERE customer_id=p_customer_id AND idempotency_key=p_idempotency_key;
  IF FOUND THEN
    IF b.vehicle_id<>p_vehicle_id OR b.start_date<>p_start_date OR b.end_date<>p_end_date THEN RAISE EXCEPTION 'GFLEET_IDEMPOTENCY_KEY_REUSED' USING ERRCODE='P0001'; END IF;
    RETURN pg_catalog.jsonb_build_object('replayed',true,'booking',pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,'booking_status',b.booking_status,'created_at',b.created_at));
  END IF;
  PERFORM 1 FROM public."VEHICLE" WHERE vehicle_id=p_vehicle_id FOR UPDATE;
  IF NOT private.gfleet_vehicle_eligible(p_vehicle_id,p_start_date) OR EXISTS (
    SELECT 1 FROM public."BOOKINGS" x WHERE x.vehicle_id=p_vehicle_id AND x.booking_status IN ('Approved'::public.rental_booking_status,'Active'::public.rental_booking_status)
      AND pg_catalog.tsrange(x.start_date,x.end_date,'[)') && pg_catalog.tsrange(p_start_date,p_end_date,'[)')) THEN RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
  SELECT rental_rate_per_day INTO v_rate FROM public."VEHICLE" WHERE vehicle_id=p_vehicle_id;
  IF NOT FOUND OR v_rate<0 THEN RAISE EXCEPTION 'GFLEET_VEHICLE_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
  v_days:=pg_catalog.ceil(extract(epoch FROM (p_end_date-p_start_date))/86400.0); v_amount:=v_rate*greatest(v_days,1);
  INSERT INTO public."BOOKINGS" (customer_id,vehicle_id,start_date,end_date,total_amount,booking_status,created_at,idempotency_key)
    VALUES (p_customer_id,p_vehicle_id,p_start_date,p_end_date,v_amount,'Pending',pg_catalog.transaction_timestamp() AT TIME ZONE 'Asia/Manila',p_idempotency_key)
    ON CONFLICT (customer_id,idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING RETURNING * INTO b;
  IF NOT FOUND THEN
    SELECT * INTO b FROM public."BOOKINGS" WHERE customer_id=p_customer_id AND idempotency_key=p_idempotency_key;
    IF b.vehicle_id<>p_vehicle_id OR b.start_date<>p_start_date OR b.end_date<>p_end_date THEN RAISE EXCEPTION 'GFLEET_IDEMPOTENCY_KEY_REUSED' USING ERRCODE='P0001'; END IF;
    RETURN pg_catalog.jsonb_build_object('replayed',true,'booking',pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,'booking_status',b.booking_status,'created_at',b.created_at));
  END IF;
  INSERT INTO public."BOOKING_STATUS_HISTORY" (booking_id,previous_status,new_status,changed_by,reason) VALUES (b.booking_id,NULL,'Pending',v_actor,NULL);
  PERFORM private.gfleet_booking_write_audit(v_actor,'booking.staff_create',b.booking_id,NULL,'Pending');
  RETURN pg_catalog.jsonb_build_object('replayed',false,'booking',pg_catalog.jsonb_build_object('booking_id',b.booking_id,'customer_id',b.customer_id,'vehicle_id',b.vehicle_id,'start_date',b.start_date,'end_date',b.end_date,'total_amount',b.total_amount,'booking_status',b.booking_status,'created_at',b.created_at));
END;
$fn$;

ALTER FUNCTION public.gfleet_booking_engine_status() OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_staff_list(integer,integer,text,text,date,date,uuid,uuid) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_staff_detail(uuid) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_customer_search(text) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_customer_create(text,text,text) OWNER TO postgres;
ALTER FUNCTION public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.gfleet_booking_engine_status() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_staff_list(integer,integer,text,text,date,date,uuid,uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_staff_detail(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_customer_search(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_customer_create(text,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_engine_status() TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_staff_list(integer,integer,text,text,date,date,uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_staff_detail(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_customer_search(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_customer_create(text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_create_staff(uuid,uuid,timestamp without time zone,timestamp without time zone,text) TO authenticated;

-- Review manually before applying; this proposal does not change the feature switch.
COMMIT;
