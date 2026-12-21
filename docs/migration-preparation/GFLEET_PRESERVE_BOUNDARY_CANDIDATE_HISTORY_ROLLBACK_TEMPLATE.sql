-- REVIEW ONLY. Do not execute as-is.
-- Restore this older purge-on-registration behavior only after owner approval.
-- Before review, replace the MD5 placeholder with the owner-captured post-patch
-- pg_get_functiondef MD5 and compare the original function body below against
-- the exact pre-patch source captured before the forward change.
-- This rollback does not delete candidate rows itself; a later call to the
-- restored function will again delete expired rows. Do not use while history
-- retention is required or before the preserved historical row is archived.

BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE private.gfleet_booking_boundary_candidates IN SHARE MODE;

DO $preflight$
DECLARE v_function oid; v_actual_md5 text; v_expected_md5 constant text := '__OWNER_VERIFIED_POST_PATCH_FUNCTION_MD5__';
BEGIN
  IF current_user <> 'postgres'
     OR NOT EXISTS (SELECT 1 FROM public.gfleet_dry_run_identity WHERE singleton IS TRUE AND project_ref='nizsdtcedfzxkbllipzl' AND environment='disposable-test' AND purpose='gfleet-booking-geofence-dry-run' AND is_disposable IS TRUE)
     OR NOT EXISTS (SELECT 1 FROM private.gfleet_booking_geofence_settings WHERE singleton IS TRUE AND enabled IS FALSE AND gps_source_ready IS FALSE) THEN
    RAISE EXCEPTION 'rollback is restricted to the verified disposable project with geofencing disabled';
  END IF;
  IF v_expected_md5 !~ '^[0-9a-f]{32}$' THEN RAISE EXCEPTION 'replace the owner-verified post-patch MD5 placeholder'; END IF;
  v_function:=to_regprocedure('public.gfleet_booking_boundary_candidate_register(jsonb,uuid)');
  IF v_function IS NULL THEN RAISE EXCEPTION 'trusted candidate registration function is missing'; END IF;
  SELECT md5(pg_get_functiondef(v_function)) INTO v_actual_md5;
  IF v_actual_md5 IS DISTINCT FROM v_expected_md5 THEN RAISE EXCEPTION 'live function differs from the owner-reviewed patched source'; END IF;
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
  DELETE FROM private.gfleet_booking_boundary_candidates WHERE expires_at<=transaction_timestamp();
  INSERT INTO private.gfleet_booking_boundary_candidates(created_by,area_name,display_name,source_provider,source_id,country,administrative_level,boundary_snapshot)
  VALUES (p_created_by,p_candidate->>'area_name',p_candidate->>'display_name',p_candidate->>'source_provider',p_candidate->>'source_id',p_candidate->>'country',nullif(p_candidate->>'administrative_level',''),p_candidate->'boundary_snapshot')
  RETURNING candidate_id INTO v_id;
  RETURN jsonb_build_object('candidate_id',v_id);
END;
$fn$;

REVOKE ALL ON FUNCTION public.gfleet_booking_boundary_candidate_register(jsonb,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.gfleet_booking_boundary_candidate_register(jsonb,uuid) TO service_role;

COMMIT;
