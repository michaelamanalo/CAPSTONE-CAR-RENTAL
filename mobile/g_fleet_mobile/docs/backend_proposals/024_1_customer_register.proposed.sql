-- PENDING BACKEND-TEAM REVIEW. DO NOT APPLY TO SHARED STAGING/PRODUCTION.
-- No repository migration convention exists here; standalone transactional proposal.
-- Deployment prerequisites: sanitized full USERS DDL/triggers/grants, confirmed unrestricted varchar types,
-- trusted function owner with effective SELECT/INSERT, row-lock UPDATE privilege
-- (or table ownership) and RLS-bypass appropriate
-- to this narrowly guarded function; review private.gfleet_core_role compatibility.
BEGIN;
DO $preflight$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n
             ON n.oid=p.pronamespace WHERE n.nspname='public'
             AND p.proname='gfleet_customer_register') THEN
    RAISE EXCEPTION 'GFLEET_EXISTING_FUNCTION_REVIEW_REQUIRED';
  END IF;
  IF (SELECT count(*) FROM information_schema.columns
      WHERE table_schema='public' AND table_name='USERS'
      AND column_name IN ('name','email','phone_number')
      AND data_type='character varying') <> 3 THEN
    RAISE EXCEPTION 'GFLEET_COLUMN_TYPE_REVIEW_REQUIRED';
  END IF;
  IF (SELECT character_maximum_length FROM information_schema.columns
      WHERE table_schema='public' AND table_name='USERS' AND column_name='phone_number') < 13 THEN
    RAISE EXCEPTION 'GFLEET_PHONE_LENGTH_REVIEW_REQUIRED';
  END IF;
END
$preflight$;

CREATE FUNCTION public.gfleet_customer_register(
  p_name text, p_email text, p_phone_number text
)
RETURNS TABLE (
  user_id uuid, auth_user_id uuid, name character varying,
  email character varying, phone_number character varying, role public.role,
  created_at timestamp without time zone, updated_at timestamp with time zone,
  is_active boolean
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $function$
#variable_conflict use_column
DECLARE
  v_auth uuid := auth.uid();
  v_name text := pg_catalog.regexp_replace(p_name, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  v_email text := pg_catalog.regexp_replace(p_email, '^[[:space:]]+|[[:space:]]+$', '', 'g');
  v_phone text := pg_catalog.regexp_replace(pg_catalog.btrim(p_phone_number), '[[:space:]-]', '', 'g');
  v_name_max integer;
  v_email_max integer;
  v_phone_max integer;
  v_error text;
  v_row public."USERS"%ROWTYPE;
BEGIN
  IF v_auth IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_AUTH_REQUIRED';
  END IF;
  -- A signed boolean JWT claim, never user_metadata. Not official-app attestation.
  IF (auth.jwt()->'is_anonymous') IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_ANONYMOUS_REQUIRED';
  END IF;
  IF v_name IS NULL OR v_name !~ '[^[:space:]]' OR pg_catalog.char_length(v_name) NOT BETWEEN 1 AND 150
     OR v_email IS NULL OR pg_catalog.char_length(v_email)>254
     OR v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_INVALID_CONTACT';
  END IF;
  IF v_phone ~ '^09[0-9]{9}$' THEN
    v_phone := '+63' || pg_catalog.substr(v_phone, 2);
  ELSIF v_phone IS NULL OR v_phone !~ '^\+639[0-9]{9}$' THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_INVALID_CONTACT';
  END IF;
  IF pg_catalog.char_length(v_phone) <> 13 THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_INVALID_CONTACT';
  END IF;
  -- Unrestricted varchar is valid. Future bounded columns additionally constrain
  -- input. Verify types separately so NULL bounds never hide a missing column.
  IF (SELECT count(*) FROM information_schema.columns c
      WHERE c.table_schema='public' AND c.table_name='USERS'
      AND c.column_name IN ('name','email','phone_number')
      AND c.data_type='character varying') <> 3 THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_SCHEMA_REVIEW_REQUIRED';
  END IF;
  SELECT c.character_maximum_length INTO v_name_max FROM information_schema.columns c
    WHERE c.table_schema='public' AND c.table_name='USERS' AND c.column_name='name';
  SELECT c.character_maximum_length INTO v_email_max FROM information_schema.columns c
    WHERE c.table_schema='public' AND c.table_name='USERS' AND c.column_name='email';
  SELECT c.character_maximum_length INTO v_phone_max FROM information_schema.columns c
    WHERE c.table_schema='public' AND c.table_name='USERS' AND c.column_name='phone_number';
  IF (v_name_max IS NOT NULL AND pg_catalog.char_length(v_name)>v_name_max)
     OR (v_email_max IS NOT NULL AND pg_catalog.char_length(v_email)>v_email_max)
     OR (v_phone_max IS NOT NULL AND pg_catalog.char_length(v_phone)>v_phone_max) THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_INVALID_CONTACT';
  END IF;
  SELECT u.* INTO v_row FROM public."USERS" u WHERE u.auth_user_id=v_auth FOR SHARE;
  IF NOT FOUND THEN
    BEGIN
      INSERT INTO public."USERS" (auth_user_id,name,email,phone_number,role,is_active,created_at,updated_at)
      VALUES (v_auth,v_name,v_email,v_phone,'customer'::public.role,true,
              pg_catalog.timezone('Asia/Manila',pg_catalog.now()),pg_catalog.now())
      ON CONFLICT (auth_user_id) WHERE auth_user_id IS NOT NULL DO NOTHING;
    EXCEPTION WHEN serialization_failure OR deadlock_detected THEN
      RAISE;
    WHEN OTHERS THEN
      -- Includes constraints/triggers; never echo raw input or database error detail.
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_REGISTRATION_UNAVAILABLE';
    END;
    -- READ COMMITTED new statement sees a concurrent winner after conflict wait.
    -- At stricter isolation a retry may be necessary; never overwrite the winner.
    SELECT u.* INTO v_row FROM public."USERS" u WHERE u.auth_user_id=v_auth FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_REGISTRATION_RETRY';
    END IF;
  END IF;
  IF v_row.role IS DISTINCT FROM 'customer'::public.role OR v_row.is_active IS DISTINCT FROM true THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_PROFILE_RESTRICTED';
  END IF;
  IF v_row.user_id IS NULL OR v_row.user_id=v_auth
     OR v_row.name IS NULL OR v_row.name !~ '[^[:space:]]' OR pg_catalog.char_length(v_row.name)>150
     OR v_row.email IS NULL OR pg_catalog.char_length(v_row.email)>254 OR v_row.email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
     OR v_row.phone_number IS NULL OR v_row.phone_number !~ '^\+639[0-9]{9}$'
     OR v_row.created_at IS NULL OR v_row.updated_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_PROFILE_RESTRICTED';
  END IF;
  RETURN QUERY SELECT v_row.user_id,v_row.auth_user_id,v_row.name,v_row.email,
    v_row.phone_number,v_row.role,v_row.created_at,v_row.updated_at,v_row.is_active;
EXCEPTION
  WHEN serialization_failure OR deadlock_detected THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_REGISTRATION_RETRY';
  WHEN raise_exception THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    IF v_error IN ('GFLEET_AUTH_REQUIRED','GFLEET_ANONYMOUS_REQUIRED',
        'GFLEET_INVALID_CONTACT','GFLEET_SCHEMA_REVIEW_REQUIRED',
        'GFLEET_REGISTRATION_UNAVAILABLE','GFLEET_REGISTRATION_RETRY',
        'GFLEET_PROFILE_RESTRICTED') THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE=v_error;
    END IF;
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_REGISTRATION_UNAVAILABLE';
  WHEN OTHERS THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='GFLEET_REGISTRATION_UNAVAILABLE';
END
$function$;
REVOKE ALL ON FUNCTION public.gfleet_customer_register(text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.gfleet_customer_register(text,text,text) TO authenticated;
-- No table grants, indexes, policies, ownership changes or other functions altered.
COMMIT;
