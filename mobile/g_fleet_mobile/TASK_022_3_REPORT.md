# Task 022.3 — Passwordless Customer Registration

Status: COMPLETE — implementation and automated verification passed;
owner Android testing and live backend integration remain pending.
Date: December 2, 2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/ only

## Outcome

Added one-time customer profile registration with Full name, Email address and
Phone number. No username, password, confirmation, role selector or OTP is used.
Inputs are trimmed, basic email syntax is checked, and Philippine 09/+63 mobile
formats (including spaces/hyphens) normalize to +639xxxxxxxxx. Validation and
submission failures preserve input. Busy controls, controller guards and an
idempotent owner-scoped repository prevent duplicate profile creation.

Default unconfigured development entry is Landing → Continue → required profile
registration → Home. A completed local profile restores automatically on app
startup; Back returns to Landing without repeatedly auto-forwarding. Authenticated
backend owners automatically enter profile lookup/registration, without another
Continue step. Missing profiles never cause another anonymous signup. The default
backend profile operation is deliberately unavailable, with no local fallback.

The current Profile displays name, email, normalized phone and a business customer
reference, plus explicit local role/privacy wording. My Bookings, shop support,
fixtures and debug demo controls remain. An active debug demo requires its actual
DemoCustomerSession; a bare isDemo display flag cannot bypass the customer gate.
Demo identity/Exit Demo stay Profile-only; the compact DEMO indicator remains.

## Important files

Created:

- lib/features/profile/customer_profile.dart: immutable schema-compatible profile,
  contact normalization and owner/provenance validation.
- lib/features/profile/customer_profile_repository.dart: injectable lookup/create/
  local-identity contract, persistent local implementation and backend-unavailable
  boundary; no production RPC/table insert is invented.
- lib/features/profile/customer_profile_controller.dart: app-owned notifier/scope,
  bounded operations, auth coordination, stale-result and submission guards.
- lib/features/profile/presentation/customer_entry_gate.dart: shared entry guard
  for customer routes and direct Home construction.
- test/customer_registration_domain_test.dart: eight domain/repository tests.
- test/customer_registration_test.dart: ten registration/entry/layout tests.
- test/customer_profile_test_support.dart: explicit completed-profile fixtures
  for existing feature tests; no test detection is added to production code.
- docs/TASK_022_3_REQUIREMENTS.md, docs/CUSTOMER_REGISTRATION_DESIGN.md,
  TASK_022_3_PROGRESS.md and this report.

Modified:

- lib/app/app.dart and lib/app/router/app_router.dart: controller ownership,
  injection/scope, guarded existing routes and passwordless registration entry.
- lib/features/auth/presentation/registration_screen.dart: three-field form,
  honest privacy/errors, busy state and retry.
- lib/features/home/presentation/home_screen.dart and landing_screen.dart:
  guarded existing Home content and one-shot returning/backend entry.
- lib/features/profile/presentation/customer_profile_screen.dart: current-owner
  details and local role/privacy presentation.
- test/auth_ui_test.dart, customer_auth_navigation_test.dart,
  customer_profile_test.dart and widget_test.dart: updated changed registration,
  saved-profile and access-denied expectations; retained legacy Login/recovery,
  lifecycle and isolation checks.
- Existing regression setup in demo_customer_test.dart, development_seed_test.dart,
  emergency_test.dart, frontend_refinement_test.dart, home_screen_test.dart,
  messaging_test.dart, navigation_test.dart, notification_integration_test.dart,
  offline_integration_test.dart, offline_recovery_test.dart,
  phone_location_integration_test.dart and ui_redesign_test.dart: explicit profile
  prerequisites, automatic entry and guarded recovery expectations.
- README.md, docs/CUSTOMER_AUTH_DESIGN.md and
  docs/SUPABASE_BACKEND_HANDOFF.md: current entry, privacy and future server contract.

Prior uncommitted SOS/OSM work, including its dependencies/tests/docs, is preserved.
No dependency, build configuration, SDK auth controller/history repository,
staff/admin auth, database, backend or web changes were made by Task 022.3.

## Ownership, persistence and security

GFleetApp owns CustomerProfileController above Navigator alongside existing auth
and BookingScope. It observes CustomerAuthController instead of creating a second
authentication implementation. Existing SDK restore/refresh/ambiguous-signup and
identity-loss protections remain unchanged. A profile is not authentication or
server authorization. No actual Supabase signups, requests or account inserts
were used for implementation/test verification.

LocalCustomerProfileRepository reuses SharedPreferences under separate
`g_fleet.local_customer_identity.v1` / owner-keyed profile namespaces. It persists
one Random.secure-generated UUID identity and that owner's profile across local
app restarts. This is app-private, unencrypted prototype contact storage, clearly
disclosed in the UI; it is not production PII protection. No tokens, IMEI or
hardware-derived IDs are stored. Clearing app data removes this local profile.

Business user_id and auth_user_id remain distinct. Role is fixed customer with
separate local provenance and Local customer UI wording. The local JSON marker
is metadata, not a proposed public.USERS column. Local timestamps/roles/IDs grant
no permissions. Corrupt, foreign, inactive, invalid-role and invalid-provenance
records fail closed, without replacing the current identity. Backend owners
cannot read/create local fallback profiles. No contact-based cross-owner search
or PII logging exists.

Read/write operations have 20-second bounds. Repository creation is single-flight
per owner and returns an existing profile without overwriting it. Controller
epochs discard late completions after timeout/retry/owner changes. Same-owner
refresh retains profile and visit state; temporary backend auth failures hide
private Home/forms and reject submission. The same owner's unfinished form stays
mounted offstage for recovery. A different owner resets navigation/visit data and
discards private form input. Resolved local mock owners remain explicitly local
during mock connectivity failures. Registration cannot be bypassed using Back or
alternate named customer routes. No duplicate Home is pushed on form completion.

## Automated verification

Fresh baseline: clean analysis and all 310 tests passed.
Focused integration run: all 73 tests passed; final expanded registration UI
suite: all 10 passed. Final required command results are recorded below once run.
Final read-only source review found no remaining blocking findings; reviewer did
not run network, Flutter commands or mutate files.

| Command/check | Actual result |
| --- | --- |
| flutter pub get | Passed; no Task 022.3 dependency changes |
| dart format lib test | Passed; final run 125 files, 0 changed |
| flutter analyze | Passed; no issues found |
| flutter test --reporter expanded | Passed; all 317 tests, exit 0 |
| Focused integration run | Passed; all 73 tests |
| Final registration UI suite | Passed; all 10 tests |
| git diff --check | Passed; no whitespace errors |
| Android assembleDebug | Passed; BUILD SUCCESSFUL in 1m 32s, exit 0 |
| Final scoped source review | No remaining blocking findings |

The 317 tests are the 310-test baseline minus eleven superseded registration
tests, plus eighteen new domain/registration tests. The removed tests asserted
password registration or its old development entry layout; new passwordless
validation, three-field UI, retry and 320px/2x keyboard coverage replace them.
Legacy Login/recovery password behavior remains covered. An intermediate full
run found seventeen obsolete auto-entry/Profile/access-state expectations;
these were adapted to the approved flow while retaining functional assertions.
The final full run passed without ignored errors or disabled tests. Initial 23
style diagnostics were fixed; the final analyzer is clean. Pub lists 17 newer
packages outside current constraints; no upgrades were performed. Git reports
LF/CRLF conversion warnings without whitespace errors. Detailed logs are in
ignored .dart_tool/task0223_*.log.

Android compilation reused the documented Batch 02 cross-drive Kotlin workaround,
with session-only settings and no Gradle file edits. From the android directory:

```powershell
$env:JAVA_HOME='C:/Program Files/Android/Android Studio/jbr'
.\gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'
```

APK: build/app/outputs/flutter-apk/app-debug.apk. Existing Gradle/plugin
deprecation warnings remain; they did not fail compilation. No APK was installed
or run on a physical device. Final branch/scope checks confirm
FLUTTER-FRESH-START with no changes outside mobile/g_fleet_mobile/.

Coverage includes normalization, fixed role/distinct IDs, repository recreation,
owner isolation/corrupt records, unavailable backend, lookup retry, timeout/late
save, duplicate submit, first/return registration, exact Profile display, Back/
alternate routes, same-owner draft recovery, new-owner draft removal, queued
callbacks, false demo flag and 320x568/2x-text/keyboard in both themes. Existing
booking, auth recovery, demo, messaging, notification, offline, SOS, OSM and phone
location regressions remain. Registered-profile display assertions replace the
old empty-preview copy; no password feature is claimed for customer registration.

## Known limitations and pending backend work

- Physical Android 12, process-death/device restart, actual keyboard/accessibility,
  profile/release and live-service verification are pending; compilation is a
  separate check and does not prove device behavior.
- Production profile retrieval/creation is unavailable until an approved adapter
  and server contract exist. No extra table, SQL, RPC name or permissions assumed.
- The future backend must derive auth_user_id from auth.uid(), generate business
  UUID/timestamps, enforce customer role/active state, unique auth_user_id,
  idempotent creation and owner-only access. Review staff/admin compatibility,
  sanitized schema/RLS/grants/triggers, abuse/retention and secure PII storage first.
- Contact syntax is not ownership verification. Unverified contacts cannot recover
  a lost anonymous account. Optional verified linking/recovery remains future work.
- Local profile data is not encrypted or editable and can be lost on clearing app
  data/reinstallation. Existing bookings/messages remain visit-local mock data;
  they are not persisted or promoted into actual reservations/transmissions.

## Android 12 manual checklist (pending)

Use fictional contacts only. From repository root:

```powershell
cd mobile/g_fleet_mobile
flutter run -d 35a01127
```

If the known cross-drive Kotlin incremental-cache issue recurs, use the build
workaround recorded in the final verification section, then launch its APK with
`flutter run -d 35a01127 --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk`.

1. On a fresh local install/data state, Continue from Landing: see exactly three
   registration fields, automotive colors and no password/role/OTP controls.
2. Submit blanks, malformed email and invalid mobile; verify helpful errors and
   retained values. Try 09 and +63 with spaces/hyphens; Profile should show +639….
3. Submit valid fictional data, including rapid repeated taps. Confirm one Home,
   matching Profile contacts/reference, local role/privacy notice and no DEMO.
4. Close/reopen without clearing app data. Confirm Home restores without repeated
   registration and Profile reference stays stable. Back then Continue must not
   add duplicate Home routes. Leaving Home still clears visit-local records.
5. Check Home/Bookings/Messages/Map/SOS, top Profile/bell and unread counts. Exercise
   mock booking/review/details, messages, notifications and fixtures. Map retains
   automatic foreground phone snapshot, OSM attribution and existing SOS flow.
   Selecting SOS alone must not transmit anything or skip confirmation.
6. From Landing, Development Login → Continue as Demo Customer needs no email or
   password. DEMO persists; fictional identity/Exit Demo remain Profile-only. Exit
   returns to Login and clears the visit. Local profile and demo remain separate.
7. Repeat registration/Profile in light/dark mode, small display, enlarged text and
   keyboard. Scroll to every field, Continue, errors and support/fixture controls.
8. No live backend testing is authorized here. Automated fakes cover backend
   missing/unavailable profiles, auth recovery hiding/restoring the same draft,
   different-owner isolation and false demo arguments. Validate these on an
   approved staging backend only after separate backend authorization.

## Next step and scope confirmation

Owner Android review comes next, followed by backend-team review of the existing
public.USERS contract and storage/ownership policies before connecting an adapter.
No subsequent task was started. No database/web/backend changes, actual accounts,
reservations, messages or emergency transmissions, commits, pushes, merges or
branch switches occurred.
