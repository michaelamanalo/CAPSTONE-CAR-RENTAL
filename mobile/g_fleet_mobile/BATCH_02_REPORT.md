# Batch 02 — Security audit and anonymous authentication
Date: November 27, 2026 (Asia/Manila). Branch: FLUTTER-FRESH-START.

## Completion classification
Task 013 repository audit/handoff COMPLETE. Deployed integration blocked by
missing backend information. Task 014 Flutter implementation and automated verification COMPLETE. Configuration and live verification
pending. Production readiness has not been established.

## Evidence and security findings
This checkout contains only the Flutter project. Backend configuration/schema,
tables, FKs, RLS, grants, signup triggers, functions, storage and React auth are
unknown. No deployed connection was authorized or attempted. Critical risk areas
are authenticated-role broad access, default staff roles, writable privilege
fields, customer ownership, price/payment/status manipulation and GPS exposure.
These are unverified risks needing evidence, not claimed deployed vulnerabilities.
No executable SQL was created because the schema is unavailable.
Required database changes remain undetermined.

The backend groupmate must supply sanitized DDL/policies/triggers/grants/API and
staff-auth contracts. Audit all CRUD operations, USING/WITH CHECK, permissive
policy composition and privileged functions before anonymous rollout. Verify
nullable-email signup compatibility and customer A/B isolation. Configure
anonymous signup and abuse controls in approved staging only, and supply public
URL/key after review. Authorize live tests explicitly. Details and rollback are
in docs/SUPABASE_BACKEND_HANDOFF.md.

## Delivered behavior and important files
- Token-free auth state, app-owned single-flight controller and SDK repository,
  injected fake and scope under lib/features/auth/.
- SDK restoration/sign-in/refresh/events, bounded error handling, explicit Retry,
  safe preview and Profile identity. A nonsecret project marker prevents silent
  identity replacement after ambiguous creation/session loss.
- Local booking ownership and navigation reset on identity changes. Same-owner
  connectivity problems retain local booking state. Existing mock visit semantics,
  pricing, shop instructions, countdown, demo gates and no-password entry remain.
- App, Landing, Profile, Android INTERNET permission, SDK dependencies/lock and
  generated native plugin registrations updated.
- Four new test files cover controller, navigation/isolation, persistence marker
  and mocked SDK transport/restoration. Prior tests remain intact.
- Requirements saved in docs/BATCH_02_REQUIREMENTS.md and scoped Task 013/014 briefs.
- docs/SUPABASE_SECURITY_AUDIT.md, docs/SUPABASE_BACKEND_HANDOFF.md,
  docs/SUPABASE_CONFIGURATION.md, updated CUSTOMER_AUTH_DESIGN.md, README,
  TASK_013_REPORT.md, TASK_014_REPORT.md, BATCH_02_PROGRESS.md and this report.

## Actual verification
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

Baseline passed 134 tests and clean analysis after a Flutter engine cache
contention retry. Plugin dependency generation initially failed because Windows
symlinks were unavailable. Ignored workspace-local plugin junctions resolved it.
No global setting was changed. Final review identified and verified corrections
to identity history, booking ownership and retry cleanup. Android build may
install missing SDK components through Gradle. No device or live auth success
is claimed.

## Android checklist

Local/default configuration:
1. Run flutter devices then flutter run -d <device-id>. Check explicit preview
   status and credential-free Continue. Retry must stay honest about missing config.
2. Browse, search/filter, view a vehicle, complete the single-shop form, Review,
   Edit and duplicate-safe confirmation. Verify My Bookings, Details, countdown,
   stored estimate, physical-shop/no-online-payment wording and Back/scroll.
3. Check Profile preview reference, My Bookings and support. Leave/re-enter Home
   and verify visit records clear. Development Login requires no credentials.
4. Exercise debug demo entry/Exit, fresh identity and empty re-entry. Verify
   identity remains Profile-only and DEMO display remains customer-visible.
5. Repeat themes, enlarged text, keyboard, small screens, Android Back and app
   background/resume. Profile/release must hide debug development entry.

Live staging checks require backend review/configuration and explicit permission:
1. Build with placeholder values replaced by approved public URL/key and rollout
   define per SUPABASE_CONFIGURATION.md. First launch should create one anonymous
   customer. No email/password required.
2. Record provider user ID, restart the app, background/resume and navigate
   ordinary tabs. Identity must persist and new anonymous accounts must not appear.
3. Repeat the complete local booking workflow. Verify its mock wording and Profile.
   This batch writes no booking records to the backend.
4. Disconnect before restoration and during signup/refresh. Confirm sanitized
   errors and bounded loading. Reconnect and Retry should recover the same identity.
   An ambiguous signup must not create another user.
5. Verify disabled sign-in, rate limits and expired session responses. Definite
   rejection may retry after correction. Unrecoverable identity prompts support
   and must not silently create a replacement.
6. Switch identities through approved test tooling. Confirm local records and
   old routes disappear. Verify customer isolation and staff/GPS denial at the
   backend separately. A display ID is never an authorization credential.
7. Verify loss of stored session (using disposable staging identities) reports
   recovery guidance. Clearing application data or reinstalling can lose access.
8. Repeat in debug, profile and release on Android, both themes, large text and
   background/resume. Record actual results before production readiness.

## Next step and scope
The backend groupmate supplies the missing audit evidence, corrects verified
authorization issues and configures approved staging. Then the owner authorizes
live identity persistence and Android verification. Provider secrets stay server
side. No React/backend/migration changes, database operations, live signups,
provider changes, real bookings, payments, GPS calls or Task 015 implementation.
No commits, pushes, merges or branch switches occurred.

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
 