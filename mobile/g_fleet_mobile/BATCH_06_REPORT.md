# Batch 06 — Customer registration integration preparation
Date: December 2, 2026 (Asia/Manila). Branch: FLUTTER-FRESH-START.
Status: COMPLETE — Tasks023/024.1 only. Mobile workspace only.

## Delivered
Task023 records the owner's13-query/dashboard audit, preserving exact schema/enums,
existing grants/RLS/booking rules and unresolved business questions. Evidence was
not independently reproduced against Supabase; no live security testing claimed.
Task024.1 adds the SDK-backed, owner-checked profile adapter and lazy shared-client
composition; strict parsing, exact three-field RPC, dedup/stale guards and no local
fallback/upload. Existing auth recovery/history/local/demo and all feature
regressions remain. Proposed SQL, scoped rollback, readonly catalog checks,
security test specification and CAPTCHA preparation are reviewable but unexecuted.

## Files and contract
Source: new lib/features/profile/supabase_customer_profile_repository.dart;
modified lib/app/app.dart and auth/data/supabase_customer_auth_repository.dart.
Tests: new test/supabase_customer_profile_repository_test.dart and
supabase_customer_entry_test.dart (47tests total).
Docs: updated README, CUSTOMER_REGISTRATION_DESIGN, SUPABASE_SECURITY_AUDIT,
SUPABASE_BACKEND_HANDOFF, SUPABASE_CONFIGURATION; new CAPTCHA_PREPARATION,
BATCH_06_REQUIREMENTS, individual reports and progress checkpoints.

RPC: public.gfleet_customer_register(p_name text,p_email text,p_phone_number text).
Response: exactly one row with user_id,auth_user_id,name,email,phone_number,role,
created_at,updated_at,is_active. Details/security decisions: TASK_024_1_REPORT.md.
Full SQL proposal paths:
- docs/backend_proposals/024_1_customer_register.proposed.sql
- docs/backend_proposals/024_1_customer_register.rollback.sql
- docs/backend_proposals/024_1_verify.readonly.sql
- docs/backend_proposals/024_1_security_tests.md

## Actual verification
Fresh baseline: clean analyzer,317tests passed.
Final pubget passed; format128files/0changed; analyze noissues; full tests364/364
passed (exit0,2m35s); diffcheck passed. Android debug assemble passed (exit0,2m19s)
using existing process-only nonincremental/inprocessKotlin workaround. APK:
build/app/outputs/flutter-apk/app-debug.apk. Static review has no blocking findings.
No SQL tests executed (no authorized disposable local database). No Batch06 device
or live service tests performed. Owner reports earlier Task022.3 eight physical
checks passed; this is separate owner-supplied evidence. Logs: .dart_tool/batch06_*.

## Limitations and exact next actions
1. Backend team must supply/review sanitized full DDL, exact varchar bounds,
   triggers, policies, function owner/effective privileges and staff compatibility.
   Proposed SQL fails closed for unknown/unbounded bounds or phone capacity<13.
   Confirm Manila created_at/no-zone and updated_at instant conventions. No table
   changes/index duplication or broad grants are proposed.
2. Authorize disposable local database setup/security/concurrency/rollback tests
   using the saved specification. No shared staging/production execution now.
3. Review/approve and deploy only through the backend team's process when separately
   authorized; existing bookings/geofence/RLS/Realtime/Storage remain unchanged.
4. Separately authorize Task024.2 for CAPTCHA/provider setup, staging anonymous
   sign-in, local approval and live A/B/staff/abuse tests. Verify target is
   gfleet-staging, never G-Fleet production. Keep approval=false until then.
5. Owner may smoke-test compiled default APK without staging config or clearing
   application data. Check existing local profile/demo and all mobile features;
   checklist in TASK_024_1_REPORT.md. This does not verify database integration.

No credentials/config contents were read/printed/changed. Ignored staging config
exists; no live Supabase, actual accounts/records, SQL execution, backend/web edits,
booking/geofence changes, table/policy grants, Realtime/Storage changes, app-data
clearing, dependency upgrades, agent commits/pushes/merges/branch changes occurred.
Task024.2 was not started. Prior work remains preserved. Review reports then wait
for owner/backend approvals; no automatic next-task execution.
