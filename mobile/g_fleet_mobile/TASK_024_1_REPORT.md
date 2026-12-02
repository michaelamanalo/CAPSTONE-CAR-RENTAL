# Task024.1 — Secure customer registration preparation
Date: December 2, 2026 (Asia/Manila). FLUTTER-FRESH-START.
Status: COMPLETE — preparation and automated verification passed; backend deployment/live verification pending. Scope: mobile/g_fleet_mobile/.

## Prepared integration
SDK-backed profile repository uses current anonymous authenticated owner only,
existing USERS SELECT policy and proposed gfleet_customer_register. It sends only
p_name, p_email, p_phone_number; no client ID, role, active state or timestamps.
Server response must validate before Home/success. No live connection was made.
Local preview/demo remains separated, with no fallback/upload on backend failure.
App-owned profile/auth lifecycle, single-flight, bounds and stale-owner guards
remain. Auth restoration/identity-loss/history protections are unchanged.

Created lib/features/profile/supabase_customer_profile_repository.dart and
mocked SDK/profile/entry tests. Modified app.dart and anonymous adapter only for
lazy client composition. Actual verification and file details are recorded below and in BATCH_06_REPORT.md. No unrelated dependencies upgraded.

## SQL review package — all unexecuted
- docs/backend_proposals/024_1_customer_register.proposed.sql
- docs/backend_proposals/024_1_customer_register.rollback.sql
- docs/backend_proposals/024_1_verify.readonly.sql
- docs/backend_proposals/024_1_security_tests.md

No existing migration convention was found; proposal is a standalone transactional
script, deliberately refuses to replace an existing same-named function. Signature:
public.gfleet_customer_register(p_name text,p_email text,p_phone_number text).
Returns exactly one SETOF/TABLE row: user_id UUID,auth_user_id UUID,name/email/
phone_number varchar,role public.role,created_at timestamp without time zone,
updated_at timestamptz,is_active boolean. PostgREST representation is an array.
Missing profile lookup returns no row; registration must return one valid row.

Signed top-level anonymous JWT claim plus auth.uid required; user metadata grants
no rights and this is not official-app attestation. Server derives auth owner,
customer role, active flag, business UUID default and times. created_at proposal
uses Manila wall-clock semantics; updated_at is an instant. Confirm with profile
triggers/team before deployment. Existing active customer is returned unchanged;
staff/admin/inactive/incomplete profiles are rejected without mutation. Unverified
contacts never merge accounts. Existing partial auth_user_id unique index handles
concurrent insertion; no index/table/policy/table grant is added.

SECURITY DEFINER has empty search_path, qualified objects, PUBLIC/anon execution
revoked, authenticated execution granted, and bounded-schema input validation.
Outer error sanitization permits fixed application codes only, maps serialization/
deadlock to retry and hides raw database details. Role/ownership remain backend
authority. Effective trusted definer ownership/RLS bypass and SELECT/INSERT/row-lock
UPDATE privilege (or table ownership) require review; no client table grants made.
Rollback drops only exact newly introduced function/ACL, without CASCADE or rows.

## Prerequisites and verification limits
Exact varchar lengths/full DDL/triggers/owners are not supplied. This draft reads
actual bounds and fails closed for unknown/unbounded definitions, rather than
inventing limits. Backend review is a deployment blocker. No SQL migration/test
was executed: no explicitly authorized disposable local database was available.
Security/concurrency/staff/A-vs-B/rollback tests remain a specification, not proof.
Staging auth/CAPTCHA remains disabled per owner; approval=false unchanged.

CAPTCHA_PREPARATION.md records installed SDK token parameter, supported-provider
approaches and future lifecycle/security/UX decisions. No CAPTCHA token, service,
hosted challenge, external secret or new dependency was introduced. Task024.2 is
not started. Owner-supplied Task022.3 eight Android checks passed; Batch06 physical
and live service tests remain pending.

## Verification
Fresh baseline: analyzer clean,317/317 tests passed. Final results:

| Check | Actual result |
| --- | --- |
| flutter pub get | Passed; no dependency changes |
| dart format lib test | Passed;128files, final0changed |
| flutter analyze | Passed; no issues |
| flutter test --reporter expanded | Passed;364/364, exit0,2m35s |
| Focused SDK/entry tests |46 passed before final additional regression; full includes all47newtests |
| git diff --check | Passed; CRLF conversion warnings only |
| Android assembleDebug | Passed;2m19s,exit0 |
| Static source/SQL review | No remaining blocking findings |
| SQL security/concurrency/runtime tests | NOT EXECUTED; no authorized disposable database |
| Batch06 physical Android/live service checks | NOT PERFORMED |

The317baseline regressions remain plus47new mocked SDK/entry tests. Coverage includes
owner lookup/missing profile, exact3-inputRPC, idempotent retry/dedup, fields/IDs,
invalid/inactive/noncustomer/foreign rows, date/time strictness,401/403/404/422/500,
network failures, signed-out/expired/missing-expiry/nonanonymous SDK sessions,
owner changes during both pending read/create,20-second timeout/late response,
no fallback/upload and returning/missing-profile default app entry. A direct local
owner sharing a backend owner's ID is rejected before joining an in-flight write.
No existing regression tests were removed. Tests use fake HTTP/auth only.

An initial focused run exposed a Future cleanup callback returning its own pending
Future; changed to void cleanup, with duplicate/retry coverage. SDK test responses
needed request metadata; widget harness removed double client disposal. An initial
analyzer initializing-formal suggestion was corrected. Final analysis/tests clean.
17 newer packages outside constraints were reported; no upgrades. Existing Gradle
plugin deprecations remain. Logs: ignored .dart_tool/batch06_*.log.

Build used existing workaround from android/ with process-only JAVA_HOME:
```powershell
$env:JAVA_HOME='C:/Program Files/Android/Android Studio/jbr'
.\gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'
```
APK: build/app/outputs/flutter-apk/app-debug.apk. No device install/run occurred.
No global settings/build files were changed. Branch and outside-scope checks passed.

## Next owner actions
Review sanitized missing schema/triggers/privileges, timestamp/length contract,
trusted function owner and staff compatibility. Authorize disposable SQL security
verification before any reviewed deployment. Only a separately authorized024.2
may configure CAPTCHA, enable staging anonymous sign-in or change local approval.
Never target production. No live accounts, SQL, backend/web edits or commits.

## Files and owner smoke checks
Created Flutter files: lib/features/profile/supabase_customer_profile_repository.dart,
test/supabase_customer_profile_repository_test.dart,
test/supabase_customer_entry_test.dart. Modified lib/app/app.dart and
lib/features/auth/data/supabase_customer_auth_repository.dart (lazy shared-client
getter only). Existing controller/session/history behavior is preserved.
Documentation: BATCH_06_REQUIREMENTS.md, CAPTCHA_PREPARATION.md, updated audit,
configuration, backend handoff, registration design, README and task/batch reports/
checkpoints. SQL proposal paths are listed above in full. No package changes.

After automated build, owner can smoke-test the debug APK with approval=false:
`flutter run -d 35a01127 --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk`
from mobile/g_fleet_mobile/. Do not pass staging config or clear app data. Check
existing local Profile/reference remains, Home five destinations/top controls,
booking/review, messages/unread notifications, SOS confirmation, OSM/location,
offline behavior, fixtures, debug demo/exit and light/dark/accessibility. This is
not a live database verification. No agent device installation/testing is claimed.

Additional runtime limit: an inactive profile may be hidden by existing owner RLS,
so owner lookup may look missing; the privileged proposed RPC must reject that
existing inactive row rather than reactivate/create another profile. This remains
part of the unexecuted disposable SQL specification. The adapter's visible-row
inactive/noncustomer rejection is covered by mocks. No new recovery/edit flow.


