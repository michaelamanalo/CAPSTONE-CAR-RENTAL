-- PENDING BACKEND-TEAM REVIEW. DO NOT EXECUTE HERE.
-- Confirm signature is solely the function introduced by the corresponding proposal.
-- Never CASCADE; never delete customer rows or revoke existing table privileges.
BEGIN;
DROP FUNCTION IF EXISTS public.gfleet_customer_register(text,text,text) RESTRICT;
COMMIT;
