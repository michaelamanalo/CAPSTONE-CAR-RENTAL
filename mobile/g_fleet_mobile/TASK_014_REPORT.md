# Task 014 — Anonymous customer authentication
Status: Implementation complete. Configuration pending. Live verification pending.
Date: November 27, 2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START. Scope: mobile/g_fleet_mobile/

## Implementation
The application owns a single CustomerAuthController and repository. Startup
restores an SDK-managed session or creates an anonymous provider identity once.
Repository initialization and controller startup are single-flight. The official
Supabase Flutter SDK handles persistence, refresh and app lifecycle. No access or
refresh token appears in auth domain state, Profile or app tables. Non-anonymous
SDK users are rejected by the customer adapter to avoid treating staff as customers.

Build-time public URL/key plus SUPABASE_AUTH_APPROVED enable the configured path.
Default, invalid or unapproved configuration displays explicit preview and
performs no auth request. The approval flag is an operational rollout control,
not backend security. Task 013 found no schema/web evidence, so backend review,
configuration and live verification remain pending. No live project was accessed.

Landing shows initialization/restoration/establishment or sanitized failure
feedback and explicit Retry. Browsing and mock bookings remain available.
Requests time out after 20 seconds. Retry is user controlled. Definite rejected
signup can retry, while ambiguous network/timeout results only permit restoring
the possible identity. A separate project-scoped nonsecret boolean survives
restart to prevent unnoticed replacement after SDK session loss. SDK storage
retains credentials. No replacement-identity or prominent sign-out UI was added.

Profile shows the full provider authentication user ID with a label when verified.
Preview and fictional debug demo remain clearly identified. No personal details
are fabricated. Auth events distinguish expiration, sign-out and identity rejection.
Same-owner transient errors deny verified operations but retain local bookings.
Owner changes/sign-out reset all routes to Landing and clear booking records.
Home exit still ends only the booking visit, retaining provider identity.

## Files created
- lib/features/auth/customer_auth.dart
- lib/features/auth/customer_auth_controller.dart
- lib/features/auth/customer_auth_scope.dart
- lib/features/auth/data/supabase_customer_auth_repository.dart
- lib/features/auth/data/mock_customer_auth_repository.dart
- lib/features/auth/data/customer_identity_history.dart
- lib/features/auth/presentation/customer_auth_notice.dart
- test/customer_auth_test.dart
- test/customer_auth_navigation_test.dart
- test/customer_identity_history_test.dart
- test/supabase_auth_repository_test.dart
- docs/SUPABASE_CONFIGURATION.md, TASK_014_REPORT.md and batch reports/checkpoint

Modified app/app.dart, Landing and Profile presentation, main Android manifest
(INTERNET), pubspec.yaml/lock and SDK-generated Linux/macOS/Windows plugin
registrations. README and docs/CUSTOMER_AUTH_DESIGN.md document actual behavior.
Requirements and audit/handoff files are listed in the Batch 02 report.

supabase_flutter 2.18.3 is the official compatible stable SDK. shared_preferences
is a direct dependency for the nonsecret safety marker, already used by SDK
persistence. http is a dev dependency for entirely mocked SDK HTTP tests.
No unrelated package upgrade was requested. Six newer constrained packages noted.

## Validation and review
| Check | Actual result |
| --- | --- |
| Baseline flutter analyze / flutter test | Clean, 134 passed |
| flutter pub get | Passed after workspace plugin junction setup |
| dart format lib test | Passed, 64 files and 0 changes in final check |
| flutter analyze | Passed, no issues found |
| flutter test --no-pub --reporter expanded | Passed, all 153 tests |
| git diff --check | Passed, line-ending advisories only |
| Independent read-only review and follow-up | Findings corrected and covered by regressions |

The 19 added tests cover controller single-flight and retries, stale restoration
races, mocked SDK signup/refresh/persistence, history across recreation, auth
errors, navigation, lifecycle, owner isolation and startup timeout. All existing
134 tests remain. No automated test contacted a live backend.

Baseline was 134 passing tests and clean analysis. Review caught restart marker,
transient-error booking clearing and initialization retry issues. Corrections
have focused regression coverage. Follow-up review confirmed those fixes.
Two auth-event edge cases were also corrected for expired and non-anonymous
sessions. A transient loading animation in unconfigured startup caused two old
theme tests to fail. Missing config is now reported synchronously, and those
theme tests pass. Several style/import/test-fixture errors were corrected during
implementation and are included in final verification.

## Limitations and remaining actions
Configuration pending. Live verification pending. Production readiness unverified.
The checkout contains no backend source/schema or web app. Required schema
changes cannot be determined. No SQL was invented/applied. Default SDK session
storage is SharedPreferences, not encrypted hardware-backed storage. Review the
supported SDK storage and Android backup policy before production.
The nonsecret marker can be lost with app data/reinstall. Such loss or another
phone can prevent access to the previous anonymous identity. Optional verified
phone/email linking and secure staff recovery remain future proposals.

No production booking persistence, payments or live tracking were added.
Existing 134 regression tests remain intact. Physical Android tests and actual
Supabase sign-in/persistence tests remain owner tasks. See BATCH_02_REPORT.md for
the Android checklist and SUPABASE_BACKEND_HANDOFF.md for backend approval steps.
No commits, pushes, merges, branch switches or Task 015 work occurred.

## Android build result
Default flutter build apk --debug and the environment-property retry failed in
Kotlin incremental caches spanning the C: package cache and D: project.
Recovery succeeded using the existing Android Studio JBR process-locally and:

    android/gradlew.bat assembleDebug "-Pkotlin.incremental=false" "-Pkotlin.compiler.execution.strategy=in-process"

Run the command from android/ with JAVA_HOME pointing to Android Studio's JBR.
BUILD SUCCESSFUL. Debug APK exists at build/app/outputs/flutter-apk/app-debug.apk.
No persistent Gradle/JDK setting was changed. Gradle installed required SDK35
and CMake components. Deprecation/native-access warnings remain toolchain notices.
This verifies debug compilation only. Physical Android and profile/release
verification remain pending.
