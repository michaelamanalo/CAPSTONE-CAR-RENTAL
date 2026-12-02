-- PENDING BACKEND-TEAM REVIEW. Read-only catalog verification for disposable DB.
-- No script in this proposal set was executed during Batch06.
SELECT column_name,data_type,character_maximum_length,is_nullable,column_default
FROM information_schema.columns WHERE table_schema='public' AND table_name='USERS'
ORDER BY ordinal_position;
SELECT indexname,indexdef FROM pg_catalog.pg_indexes
WHERE schemaname='public' AND tablename='USERS';
SELECT p.oid::regprocedure, pg_catalog.pg_get_userbyid(p.proowner) AS owner,
       p.prosecdef,p.proconfig,p.proacl, pg_catalog.pg_get_functiondef(p.oid)
FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public' AND p.proname='gfleet_customer_register';
-- After approved disposable deployment, verify effective EXECUTE including role inheritance:
SELECT pg_catalog.has_function_privilege('anon','public.gfleet_customer_register(text,text,text)','EXECUTE') AS anon_must_be_false,
       pg_catalog.has_function_privilege('authenticated','public.gfleet_customer_register(text,text,text)','EXECUTE') AS authenticated_must_be_true;
-- Full claims/concurrency/ownership/compatibility cases: 024_1_security_tests.md.
