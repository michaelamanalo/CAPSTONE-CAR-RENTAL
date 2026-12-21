-- REVIEW ONLY. Disposable-project change; do not run without owner review.
-- This replaces only the trusted candidate-registration function and never
-- deletes, updates, or overwrites rows in private.gfleet_booking_boundary_candidates.
-- Before use, replace the MD5 placeholder only after comparing the full live
-- pg_get_functiondef output with this expected pre-patch contract.
-- Capture the complete original function definition, MD5, proconfig, owner,
-- and ACL before applying. See the paired rollback template.

BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE private.gfleet_booking_boundary_candidates IN SHARE MODE;

DO $preflight$
DECLARE
  v_function oid;
  v_definition text;
  v_current_md5 text;
  v_owner name;
  v_language name;
  v_security_definer boolean;
  v_config text[];
  v_expected_md5 constant text := '__OWNER_VERIFIED_CURRENT_FUNCTION_MD5__';
BEGIN
  IF current_user <> 'postgres' THEN
    RAISE EXCEPTION 'candidate history patch requires the reviewed postgres owner';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.gfleet_dry_run_identity
    WHERE singleton IS TRUE
      AND project_ref='nizsdtcedfzxkbllipzl'
      AND environment='disposable-test'
      AND purpose='gfleet-booking-geofence-dry-run'
      AND is_disposable IS TRUE
  ) THEN
    RAISE EXCEPTION 'candidate history patch is restricted to the verified disposable project';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM private.gfleet_booking_geofence_settings
    WHERE singleton IS TRUE AND enabled IS FALSE AND gps_source_ready IS FALSE
  ) THEN
    RAISE EXCEPTION 'candidate history patch requires geofencing disabled and worker readiness false';
  END IF;
  IF v_expected_md5 !~ '^[0-9a-f]{32}$' THEN
    RAISE EXCEPTION 'replace the owner-verified function MD5 placeholder before review';
  END IF;

  v_function := to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)');
  IF v_function IS NULL THEN
    RAISE EXCEPTION 'trusted candidate registration function is missing';
  END IF;
  SELECT pg_get_functiondef(p.oid), md5(pg_get_functiondef(p.oid)), r.rolname,
         l.lanname, p.prosecdef, p.proconfig
    INTO v_definition, v_current_md5, v_owner, v_language, v_security_definer, v_config
    FROM pg_proc p
    JOIN pg_roles r ON r.oid=p.proowner
    JOIN pg_language l ON l.oid=p.prolang
   WHERE p.oid=v_function;
  IF v_current_md5 IS DISTINCT FROM v_expected_md5 THEN
    RAISE EXCEPTION 'live candidate function differs from the owner-reviewed source hash';
  END IF;
  IF v_owner IS DISTINCT FROM 'postgres' OR v_language IS DISTINCT FROM 'plpgsql' OR v_security_definer IS DISTINCT FROM TRUE
     OR NOT coalesce(v_config @> ARRAY['row_security=off']::text[],FALSE)
     OR NOT EXISTS (SELECT 1 FROM unnest(coalesce(v_config,ARRAY[]::text[])) AS config(setting) WHERE setting LIKE 'search_path=%')
     OR v_definition !~* 'DELETE\s+FROM\s+private\.gfleet_booking_boundary_candidates' THEN
    RAISE EXCEPTION 'live candidate function security or purge contract differs from review';
  END IF;
  IF NOT has_function_privilege('service_role',v_function,'EXECUTE')
     OR has_function_privilege('authenticated',v_function,'EXECUTE')
     OR has_function_privilege('anon',v_function,'EXECUTE') THEN
    RAISE EXCEPTION 'candidate registration grants differ from the reviewed service-role-only contract';
  END IF;
  PERFORM set_config('gfleet.candidate_preservation.history_count',
    (SELECT count(*)::text FROM private.gfleet_booking_boundary_candidates),TRUE);
END
$preflight$;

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

  -- Expiry still limits assignment; history is retained for owner review.
  INSERT INTO private.gfleet_booking_boundary_candidates(created_by,area_name,display_name,source_provider,source_id,country,administrative_level,boundary_snapshot)
  VALUES (p_created_by,p_candidate->>'area_name',p_candidate->>'display_name',p_candidate->>'source_provider',p_candidate->>'source_id',p_candidate->>'country',nullif(p_candidate->>'administrative_level',''),p_candidate->'boundary_snapshot')
  RETURNING candidate_id INTO v_id;
  RETURN jsonb_build_object('candidate_id',v_id);
END;
$fn$;

REVOKE ALL ON FUNCTION public.gfleet_booking_boundary_candidate_register(jsonb,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_boundary_candidate_register(jsonb,uuid) TO service_role;

DO $verify$
DECLARE v_function oid; v_expected_count bigint;
BEGIN
  v_function:=to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)');
  v_expected_count:=current_setting('gfleet.candidate_preservation.history_count')::bigint;
  IF (SELECT count(*) FROM private.gfleet_booking_boundary_candidates)<>v_expected_count THEN
    RAISE EXCEPTION 'candidate rows changed while replacing registration function';
  END IF;
  IF NOT has_function_privilege('service_role',v_function,'EXECUTE')
     OR has_function_privilege('authenticated',v_function,'EXECUTE')
     OR has_function_privilege('anon',v_function,'EXECUTE') THEN
    RAISE EXCEPTION 'candidate registration grants changed unexpectedly';
  END IF;
  IF (SELECT prosecdef IS NOT TRUE OR proowner<>(SELECT oid FROM pg_roles WHERE rolname='postgres')
      OR NOT coalesce(proconfig @> ARRAY['row_security=off']::text[],FALSE)
      OR NOT EXISTS (SELECT 1 FROM unnest(coalesce(proconfig,ARRAY[]::text[])) AS config(setting) WHERE setting LIKE 'search_path=%')
      FROM pg_proc WHERE oid=v_function) THEN
    RAISE EXCEPTION 'candidate registration security attributes changed unexpectedly';
  END IF;
  IF pg_get_functiondef(v_function) ~* 'DELETE\s+FROM\s+private\.gfleet_booking_boundary_candidates' THEN
    RAISE EXCEPTION 'candidate registration still purges expired historical rows';
  END IF;
END
$verify$;

COMMIT;
