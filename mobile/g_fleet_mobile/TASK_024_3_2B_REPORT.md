# Task 024.3.2B — Local and backend data isolation

Date: 2026-12-08 (Asia/Manila). Classification: **PASS** for implementation and
automated verification. Physical Android verification remains unperformed.

## Initial state and verified risks

Repository `D:\Codestuuf\CAPSTONE-CAR-RENTAL`, Flutter project
`mobile/g_fleet_mobile`, branch `FLUTTER-FRESH-START`, HEAD `5296126`.
The initial working tree was clean. No applicable AGENTS.md was found in the
repository or inspected ancestors. Inspected the readiness/logout reports,
composition, auth/profile routing, booking persistence/receipts/references,
development tooling and existing messaging/notification/emergency guards.

Readiness findings S1/S2 were present: backend identities received the local
BookingStore, and its localReferences flag suppressed reference allocation
without preventing mock admission or ordinary local overlap checks. A new
widget test failed against the original code: a mocked backend identity with
the same owner string could retrieve a saved local reservation.

## Architecture and behavior

`CustomerDataSource` explicitly distinguishes `localPrototype`,
`developmentDemo` and `backend`. Existing auth/profile/demo state selects the
source; there is no new authentication system. App composition suspends local
access immediately on a backend identity change, before profile loading.
Home starts a visit with the selected source. Backend identity takes precedence
over even an explicitly supplied DemoCustomerSession. Same-owner local auth
notifications preserve the isolated demo source.

| Feature | Local prototype | Debug demo/development | Backend identity |
| --- | --- | --- | --- |
| Catalogue, sample pricing | Existing local sample UI | Explicit demo UI | Vehicle service unavailable |
| Reservation/availability | Existing local hold and overlap workflow | Separate in-memory visit records | Not connected; local operations rejected |
| Receipt selection/submission/preview | Existing owner-scoped saved workflow | Demo records only, no booking-history persistence | Rejected before file or record access |
| Booking/payment SGT IDs | Existing durable local bindings | Separate demo visit binding namespace | No local allocation |
| DEV fixtures | Explicit debug tooling only | Separate DEV collection | Loading rejected, clearing cannot touch saved history |
| Messages, notifications, SOS save | Existing local restrictions and behavior | Existing synthetic restrictions | Existing service-unavailable restrictions preserved |
| Profile, native map/navigation, debug logout | Existing behavior | Existing Exit Demo behavior | Existing auth/profile and debug-only logout restrictions preserved |

BookingStore retains ordinary local records in their original persistent map;
demo uses another in-memory map and its own internal sequence. Demo and ordinary
local reservations do not lock each other's schedules. Ordinary local owners
still share local overlap protection while seeing only their own history.
DEV fixtures remain separate and never enter ordinary booking persistence.

Backend guards run at the store boundary before restore, expiry reconciliation,
availability inspection, booking admission, reference allocation or receipt
file operations. Backend refresh is a safe no-op; booking lists/lookups expose
no local data, availability reports not connected, and mutations/previews fail
with controlled StateError. Catalogue/Home, Bookings and named booking/payment
routes show unavailable states. Direct booking screens also guard before local
pricing/private booking presentation. No remote success is simulated.

Async operations capture visits/owners and check after restoration, file reads,
reference work and durable saves. An already-started local write can finish for
its original local owner; its stale caller receives an error after an owner or
visit change, including local → backend → local transitions. No accepted saved
reservation is discarded to enforce presentation isolation. Receipt import
rejection cleans up only the new unused image; a durably saved attachment is
retained. Existing owner/source changes clear presentation and demo context.

Auth UUID/local identity continue to identify owners. Business customer UUIDs
remain profile data; SGT references remain display identifiers. No backend cache,
server schema, remote repository or cross-source migration was introduced.

## Data preservation and regression evidence

- The same-ID backend test cannot retrieve a local booking, create a mock, or
  bypass backend mode with a demo route argument. Booking/payment route probes
  show unavailable states.
- A seeded hold with a receipt was switched to backend, advanced past expiry,
  then subjected to refresh/read/availability/all receipt actions/admission and
  DEV installation. Spy counters show no local reads/writes/reference calls or
  receipt import/read/delete calls; saved booking and ledger snapshots match.
  Returning to local recovers the original booking/receipt and reconciles expiry.
- Demo can book the same schedule and submit/preview a receipt without reading,
  rewriting or locking ordinary saved history. Reusing a draft does not reuse
  its ordinary booking reference. DEV load/clear leaves the local snapshot intact.
- Delayed restoration cannot allocate references or publish local data in a
  backend visit. A paused local save is retained for its original owner while
  source/owner/visit changes reject its stale result. Local owner-B overlapping
  admission still waits for and conflicts with owner-A's durable reservation.
- Existing regression suites retain configurable holds, pending cap, payment
  drafts, Awaiting Payment Verification, expired history, reference restoration,
  cross-owner receipt protection, notifications/messages/SOS and debug logout.
  Existing backend tests now assert unavailable Home rather than sample vehicles;
  authentication/session-recovery assertions remain.

No existing application data, customer records, receipts or reference counters were
deleted, reset, migrated or uploaded. Test preferences and file adapters are
synthetic. No live Supabase/database connection was made. No SQL, web code,
backend functions, dependencies, registration contracts or auth configuration
were changed. SUPABASE_AUTH_APPROVED remains false; no enabling defines were
passed. No commit, push, merge, reset or branch switch was performed.

## Modified files

New source files:
- `lib/core/data/customer_data_source.dart`
- `lib/core/widgets/data_source_unavailable.dart`
- `lib/features/bookings/presentation/booking_source_gate.dart`

Changed source files:
- `lib/app/app.dart`, `lib/app/router/app_router.dart`
- `lib/features/home/presentation/home_screen.dart`
- `lib/features/profile/customer_profile_controller.dart`
- `lib/features/profile/presentation/customer_entry_gate.dart`
- `lib/features/bookings/data/booking_store.dart`
- Booking presentation: `booking_form_screen.dart`, `booking_review_screen.dart`,
  `booking_details_screen.dart`, `my_bookings_screen.dart`,
  `payment_instructions_screen.dart`

Tests: new `test/booking_source_isolation_test.dart`; changed
`customer_auth_navigation_test.dart`, `customer_logout_preservation_test.dart`,
`offline_integration_test.dart`, `reservation_hold_test.dart`,
`sgt_reference_test.dart`, `supabase_customer_entry_test.dart`.
Deliverables: this report and `TASK_024_3_2B_PROGRESS.md`.

## Automated verification

Initial isolation and demo-notification regression tests failed against their
uncorrected implementations. The demo replay test also caught a shared binding
key; demo reference namespaces fixed it. Independent read-only review identified
the same-owner demo notification and stale confirmation-result issues. Both were
fixed and re-reviewed with no remaining important findings.

| Check | Result |
| --- | --- |
| First full suite before review fixes | PASS: 545 tests, exit 0, 3m08s |
| Focused isolation/holds/demo/offline after review fixes | PASS: 41 tests |
| Final `flutter analyze` | PASS: no issues, exit 0, 5.5s |
| Final `flutter test --reporter expanded` | PASS: all 547 tests, exit 0, 2m56s (539 prior + 8 new) |
| Final `flutter build apk --debug` | PASS: exit 0, Gradle 78.6s |
| Modified Dart formatting / `git diff --check` | PASS: 21 Dart files unchanged; both exit 0 |
| Independent review | Review fixes accepted; no remaining important findings |
| Physical Android, live backend, profile/release AOT | Not performed |

Build uses only the previously documented process-local Windows Kotlin-cache
workaround, without modifying project/global Gradle settings:

```powershell
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_OPTS='-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process'
flutter build apk --debug
```

APK: `build/app/outputs/flutter-apk/app-debug.apk`. Ignored verification logs and
exit markers: `.dart_tool/task02432b_*`. Existing Java native-access warnings and
map-provider policy notices are not application failures.

## Physical Android checklist — not performed

- [ ] In a preserved local install, restore the same owner, create a hold, select
      a receipt, restart, preview/submit, and verify Awaiting Payment Verification.
- [ ] Confirm local multi-owner schedule overlap/pending restrictions, expiry
      history, saved receipts and unchanged SGT bindings.
- [ ] In a synthetic/mock-auth debug harness (no live Supabase), switch to a
      backend identity and confirm catalogue/bookings/booking/payment routes say
      not connected; no mock success, local history, receipt preview or DEV load.
- [ ] Switch back to the original local owner and recover the saved records;
      repeat with delayed actions and owner/source switches.
- [ ] Enter demo; book a local-conflicting schedule, exercise receipt flow and
      DEV load/clear, exit and verify ordinary customer history is unchanged.
- [ ] Confirm backend Messages/notifications/SOS save remain unavailable and
      owner changes remove prior private presentation.
- [ ] Confirm debug logout still requires confirmation, warns of anonymous
      identity loss and preserves records; cancel retains access.

## Remaining dependencies and limits

Actual backend catalogue, pricing, availability, reservations, receipts,
references, messaging, notifications and SOS delivery require approved remote
contracts/connectors and server authorization. Future caches must be scoped to
the correct project and authenticated owner; none are invented here. Local
admission remains a single-isolate prototype, without distributed locking.
Demo history is visit-scoped; its local reference ledger remains monotonic.
Existing local data is kept local even if an old build used a backend-looking
owner string; this task does not infer or upload backend ownership.
Account recovery remains deferred. Physical-device and live-service behavior
are not claimed. All required automated checks passed; no final tests failed or
were skipped. Task 024.3.2B is complete. No subsequent task started.
