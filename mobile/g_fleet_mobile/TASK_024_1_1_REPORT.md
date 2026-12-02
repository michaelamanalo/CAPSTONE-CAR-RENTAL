# Task024.1.1 — Registration compatibility correction
Status: COMPLETE — code/static review and automated mobile checks passed; SQL runtime/deployment pending.
Date: December 2, 2026 (Asia/Manila). Branch: FLUTTER-FRESH-START. Scope: mobile/g_fleet_mobile/.

## Changes
Corrected SQL preflight/runtime checks to accept unrestricted varchar NULL bounds
while rejecting missing/wrong contact column types. Explicit trimmed name1–150,
emailmax254/basic syntax and normalized PHphoneexact13 now apply regardless of
column bounds; any future bounded columns impose additional limits. A phone
column shorter than13 cannot represent canonical data and fails preflight.
Existing returned profiles exceeding limits are rejected without overwriting data.

Flutter CustomerRegistration and RegistrationScreen use the same registration
validators; Unicode codepoints (Dartrunes/SQLchar_length), not UTF16 units or
grapheme clusters, determine limits after trimming. Existing login validators
remain unchanged. No contact ownership/recovery verification is implied.

Updated migration, readonly verification, SQL security specification, database
audit, registration design/backend handoff and README. Owner Queries14–16 supply
confirmed unrestricted varchar/defaultUUID/FK/uniqueindex and postgres ownership/
BYPASSRLS/nonsuperuser/RLSnotforced facts; agent did not query staging.

Preserved auth.uid/signed anonymous claim, automatic customer role/default UUID,
active flag on newinsert only, existing index and concurrency/idempotent logic,
inactive/staff/admin rejection, empty search_path, restricted function ACLs and
sanitized errors. No table/index/RLS/grant/booking/geofence changes. Static review
found no new findings. Verified rollback is only exact-signature DROP FUNCTION
IF EXISTS ... RESTRICT in transaction, without CASCADE or record deletion.

## Files
- docs/backend_proposals/024_1_customer_register.proposed.sql
- docs/backend_proposals/024_1_verify.readonly.sql
- docs/backend_proposals/024_1_security_tests.md
- docs/SUPABASE_SECURITY_AUDIT.md
- docs/SUPABASE_BACKEND_HANDOFF.md
- docs/CUSTOMER_REGISTRATION_DESIGN.md
- README.md
- lib/features/profile/customer_profile.dart
- lib/features/auth/presentation/registration_screen.dart
- test/customer_registration_limits_test.dart (15 new boundary/domain/widget/SDK tests)
- TASK_024_1_1_PROGRESS.md and this report

## SQL/runtime limits
No psql/docker executable on PATH, standard Docker/PostgreSQL installation locations
absent, no authorized isolated local database identified. SQL runtime/auth/concurrency/
rollback tests were NOT EXECUTED. Updated specification includes NULL/unrestricted,
future bounded types, exact/overlimits, Unicode/trimming, phoneformat plus all prior
A/B/staff/inactive/concurrent/rollback cases. No existing database/volume reset or
removal. Simulated SQL JWT settings and mocked SDK auth are not actual Supabase
Auth/signature/CAPTCHA testing. This task performs neither live auth nor database
connections. No migration applied; proposal remains pending backend approval.

## Verification
| Check | Actual result |
| --- | --- |
| Focused registration/domain/SDK/entry |80/80 passed |
| flutter test --reporter expanded |379/379 passed,2m37s,exit0 |
| dart format lib test |129files, final0changed |
| flutter analyze |No issues found |
| Android debug assembleDebug |BUILD SUCCESSFUL,1m26s,exit0 |
| git diff --check |Passed; line-ending warnings only |
| SQL static review / rollback inspection |No findings; rollback unchanged and function-only |
| SQL runtime/auth/concurrency/rollback |NOT EXECUTED |
| Physical Android / actual Supabase Auth |NOT PERFORMED |

All364previous regressions remain plus15new limit tests. Test-first focused red
run had8expected failures and7passes; implementation then passed focused80 and
full379. Coverage includes trimmed1/150/151 names,254/255 emails, Unicodecodepoints,
phone formatting, preserved invalid input and corrected successful submission,
SDK payload and oversized response rejection. No tests removed. Logs are ignored
.dart_tool/task02411_*.log. No dependencies, auth controller/history or SDK repository
implementation changed; returned profile validation inherits shared domain limits.

Android build used process-only JAVA_HOME pointing to Android Studio jbr, then
from android/: .\gradlew.bat assembleDebug '-Pkotlin.incremental=false'
'-Pkotlin.compiler.execution.strategy=in-process'. Existing plugin/Gradle
warnings remain; no build/global settings changed. APK:
build/app/outputs/flutter-apk/app-debug.apk. No device installation/run.

## Remaining prerequisites / next step
Backend team must review complete DDL/triggers/effective function ownership and
privileges, timestamp conventions and disposable runtime/security/concurrency/
rollback evidence before deployment. NULL varchar is no longer a blocker.
Owner-confirmed postgres ownership/BYPASSRLS with nonforcedRLS is compatible in
principle; nonsuperuser status alone does not prevent this SECURITY DEFINER design.
No deployment or penetration-testing success is claimed. Older profiles outside new
limits fail closed and need separately approved remediation; no data was modified.
Owner may smoke-test default local registration/theme/keyboard/demo after checks
without clearing data or enabling staging. Stop here: no024.2, liveauth/CAPTCHA,
config changes, shared SQL, web/backend changes, commits/pushes/merges/branch switches.
