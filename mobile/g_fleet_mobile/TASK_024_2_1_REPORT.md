# Task 024.2.1 - Mobile timed reservation hold system

Date: December 7, 2026 (Asia/Manila).
Scope: `mobile/g_fleet_mobile/` only.
Status: COMPLETE - local/mock implementation and automated verification passed; manual Android checklist pending.

## Initial repository state and inspection

- Branch: `FLUTTER-FRESH-START`. No branch switch, commit, push, merge or reset.
- The working tree was already dirty. Existing CAPTCHA-removal work affected
  auth source/tests, app wiring, profile screen, dependencies, generated macOS
  registration, README and historical reports/backend handoff documentation.
  Two removal reports and the root `tatus --short` file were already untracked.
  That work was preserved. This task also extends the already-modified app file.
- No AGENTS.md was found in the repository or inspected ancestor directories.
- Reviewed the 024.2 removal and 024.1.1 reports, booking source/tests, Home,
  development fixtures, authentication ownership and local profile persistence.
- Existing BookingStore was memory-only and cleared on Home exit. Its duplicate
  protection used BookingDraft object identity. It had no overlap or expiry rules.
- LocalBooking held an immutable schedule and quote with a `Local mock` label.
- Booking Details already had a minute-refreshed pickup/return schedule indicator.
  This remains separate from the new reservation deadline.
- LocalCustomerProfileRepository already persisted a stable local owner UUID
  with SharedPreferences. This is reused; no authentication implementation changed.
- Baseline analysis passed. The baseline test run passed all 380 existing tests;
  two newly added test-first cases failed as expected (status and reconstructed
  duplicate), so that combined baseline/red command exited nonzero.

## Implementation and booking behavior

The existing BookingStore remains the reservation repository. It now serializes
asynchronous confirmation and saves the local record before publishing success.
The review action is guarded immediately and disabled while saving.

A successful new reservation contains a unique local reference, stable customer
owner, request token, selected vehicle/rental schedule, immutable pricing snapshot,
creation timestamp, expiration timestamp, and awaiting-payment state. The single
hold default is the BookingStore constructor's `holdDuration = Duration(minutes:
60)`. A positive injected duration configures future changes without rewriting
booking logic. No admin settings screen was added.

| State | Local behavior |
| --- | --- |
| Awaiting payment, before expiry | Locks only the overlapping schedule of its selected vehicle; counts toward the customer's one unpaid hold. |
| Expired, at or after expiry | Terminal state, zero remaining time, no schedule lock; preserved in the owner's history. |
| Development fixture (`DEV-`) | Existing sample display record; does not create availability locks and is not persisted. |

An identical request token returns its original record even after expiration,
without extending the deadline. Equivalent active schedules from the same customer
also return the original hold, including reconstructed UTC/local date values.
A different vehicle or schedule while that customer has an unpaid hold is rejected.
An explicit new draft after expiry undergoes availability and schedule validation;
it receives a new reference only if valid. An expired record is never reactivated.
There is no receipt submission or paid/approved transition in this task.

## Schedule overlap and priority

Rental intervals use exact timestamps with half-open boundaries `[pickup, return)`.
A conflict requires the same vehicle and both `newPickup < existingReturn` and
`existingPickup < newReturn`. Thus December 10-12 conflicts with December 11-13,
while December 20-22 and a rental starting exactly at the previous return remain
available to another customer. Existing future-pickup, positive-duration and
24-hour billing semantics remain unchanged.

The current sample catalogue has no vehicle IDs. Its unique make/model pair is
the local vehicle key. Backend integration must replace this with a fleet ID.

The first valid request reaching the app-owned queue wins; pending writes finish
before the next request can validate availability. Failed saves publish no record
and do not leave phantom locks. Old visit requests are rejected before admission.
A save already in progress can finish for its captured owner after its screen
closes; it never becomes another customer's booking.

## Persistence, ownership and restoration

PreferencesBookingPersistence stores one versioned JSON snapshot under
`g_fleet.local_reservations.v1`, using the existing SharedPreferences dependency.
Only real local customer-owned holds enter that snapshot. It stores the minimum
schedule/vehicle/quote snapshot needed to restore the same historical booking,
owner/reference/request token, timestamps and terminal state; it stores no
credentials, receipt data or new contact data.

Ownership comes from CustomerProfileController.owner.userId, not the temporary
Home preview reference. History and ID lookups are filtered by the active owner.
Home exit hides records; returning as that owner restores them. Changing customer
ownership replaces Home's state. Demo holds and development fixtures remain
visit-scoped, and do not overwrite the customer's persisted booking history.

App startup/Home entry restores before reservation admission. Restoration failures
fail closed and surface a retry in My Bookings; malformed history is not erased.
The next local ID is derived from restored IDs. Rental timestamps are saved in
UTC and restored to device-local time for consistent displayed schedules.

Expired state is reconciled on reads, confirmation, Home restoration, app resume,
and countdown refresh. Reconciliation persists terminal transitions before an
idempotent submission returns. Expiry revisions prevent a later expiry observed
while a write is pending from being incorrectly treated as already persisted.
When the process is absent, no background worker runs; the saved deadline releases
the schedule when the application next evaluates it. No timer restarts on reload.

## Countdown and UI

A separate ReservationCountdown widget displays HH:MM:SS on saved review, booking
cards and details, based on `expiresAt - store.clock()` rather than decrementing
an independent counter. Positive partial seconds round upward; expired values
clamp to zero and display the expired message. The default view starts at 01:00:00.
A one-second timer refreshes visible holds and stops on background/dispose/expiry;
resume re-evaluates the saved deadline. The repository accepts an injected clock.

The existing layout, theme, schedule/pricing summary, navigation, messaging,
notifications, maps and SOS are retained. The form/review explain local schedule
availability and surface temporary conflicts or the one-unpaid-hold restriction.
Review status listens to the store, so it changes together with its countdown.
No receipt interface, payment API or customer administrative approval was added.

## Files created

- `lib/features/bookings/data/booking_persistence.dart`
- `lib/features/bookings/presentation/widgets/reservation_countdown.dart`
- `test/reservation_hold_test.dart`
- `test/reservation_countdown_test.dart`
- `test/reservation_test_support.dart` - explicit expired history for list fixtures.
- `test/flutter_test_config.dart` - isolated mock preferences per automated test.
- `TASK_024_2_1_PROGRESS.md` and `TASK_024_2_1_REPORT.md`.

## Files modified by this task

- `lib/features/bookings/data/booking_store.dart` - admission, expiry, ownership,
  persistence queue, overlap, idempotency and test clock/configuration.
- `lib/features/bookings/domain/booking_draft.dart` - stable request token.
- `lib/features/bookings/domain/local_booking.dart` - hold metadata and states.
- `lib/features/bookings/presentation/booking_review_screen.dart` - async guarded
  submission, availability/error feedback, countdown and reactive status.
- `lib/features/bookings/presentation/booking_form_screen.dart` - local hold copy.
- `lib/features/bookings/presentation/my_bookings_screen.dart` - persistent history
  explanation and restoration failure retry.
- `lib/features/bookings/presentation/booking_details_screen.dart` and
  `presentation/widgets/booking_card.dart` - separate reservation countdown.
- `lib/app/app.dart` - production preferences adapter, injectable store and resume.
- `lib/features/home/presentation/home_screen.dart` - stable owner, restoration,
  owner-keyed Home state and corrected notification description.
- Tests: `booking_store_test.dart`, `booking_details_test.dart`,
  `booking_review_test.dart`, `my_bookings_test.dart`, `customer_profile_test.dart`,
  `development_seed_test.dart`, `frontend_refinement_test.dart`,
  `vehicle_details_test.dart`, `customer_auth_navigation_test.dart`,
  `emergency_test.dart`, `navigation_test.dart`,
  `notification_integration_test.dart`, `offline_integration_test.dart`.
  Existing confirmations now await saves; obsolete visit-clearing/multiple-unpaid
  expectations were updated. Scroll/list tests use expired history, preserving
  their original navigation, ordering, pricing and accessibility assertions.

The preexisting auth/dependency/report changes are not part of this inventory.
No new package was introduced.

## Verification and review

Final command results are recorded below. Logs are ignored files
under `.dart_tool/task02421_*` and are not application data or deliverables.

Commands executed include read-only Git status/branch/diff checks, rg/Get-Content
inspection, `flutter pub get`, `dart format` over changed Dart areas/tests,
`dart fix` for braces/unused underscore style in booking code, baseline and final
`flutter analyze`, focused `flutter test --no-pub ... --reporter expanded`, full
`flutter test --reporter expanded`, and `flutter build apk --debug`.
An initial focused command was launched from the repository root and could not
open its log destination; it was rerun from the Flutter directory. New countdown
test setup initially had a Windows text encoding error and awaited a void
lifecycle method; these test harness errors were corrected before verification.

An independent reviewer found UTC/local schedule display and equality issues,
an expiry-persistence early return, and a stale review status. These were fixed.
Controlled tests cover default/configured duration, overlaps/adjacency/other
vehicle, first-write priority, rapid/equivalent duplicates, one unpaid hold,
expiry/release/history, original expired retry, owner isolation, stale visits,
preference restoration and configuration changes, failed/corrupt persistence,
terminal state after restart/clock rewind, UTC/local equality, HH:MM:SS,
navigation/resume, fresh app reconstruction, guarded pending save and reactive
review expiry. Existing mobile regression tests are retained.

## Manual Android checklist - NOT PERFORMED

- [ ] Install the new debug APK and complete local customer registration.
- [ ] Create a hold and see Awaiting payment and approximately 01:00:00.
- [ ] Repeatedly tap confirmation; verify one record/reference and deadline.
- [ ] Return Home, open My Bookings/details, and verify the same deadline.
- [ ] Background/resume; then force-stop/relaunch without clearing app data.
      Verify the same local customer and correctly reduced countdown.
- [ ] With a temporary short injected hold, let it expire while foregrounded,
      backgrounded and force-stopped. Verify expired history and released dates.
- [ ] With controlled test identities, verify conflicting dates are blocked,
      adjacent/non-overlapping dates allowed, and one unpaid hold per customer.
- [ ] Check schedule time/date after restart in Asia/Manila; inspect large text,
      light/dark themes, rental schedule display, notifications, maps and SOS.
- [ ] Confirm no receipt flow or real payment/admin action exists.

## Limits and future backend integration

Local serialization covers one BookingStore in one Dart isolate only. It is NOT
transactional database exclusion, a cross-device/process lock, distributed
concurrency protection or server rate limiting. Storage is unencrypted prototype
preferences, removable with app data/uninstall, and not guaranteed against power
loss or externally modified storage. Android process recreation is modeled in
widget tests; actual force-stop/device testing remains unchecked above.

The device clock is neither authoritative nor tamper-resistant. Saved terminal
expiry is never reversed, but a clock change before expiry is observed can alter
remaining time. No server-time guarantees are claimed. Receipt submission and
payment review are deliberately deferred to Task 024.2.2.

Backend integration must derive authenticated customer ownership server-side,
use stable fleet IDs, enforce overlap and one-unpaid-hold constraints atomically,
implement durable idempotency keys with payload checks and rate limits, calculate
expiry with authoritative server time, persist terminal history and reconcile
expiry, and make receipt submission versus expiry an atomic server decision.
Backend security, database design/migrations and payment integration remain future
work; none were implemented here.

`SUPABASE_AUTH_APPROVED=false` was checked and preserved. No live Supabase calls,
SQL, schema/migration/web changes, CAPTCHA, OTP/recovery changes or payment
transactions were made. No subsequent task was started.

## Final automated results

| Check | Actual result |
| --- | --- |
| `flutter pub get` | PASS, exit 0; no new dependencies. Existing newer-package notices only. |
| `flutter analyze` | PASS, exit 0; no issues found. |
| `flutter test --reporter expanded` | PASS, exit 0; all 405 tests passed in 2m44s (380 existing, 25 new). |
| Reservation repository focused tests | PASS; 22 controlled-clock cases in the final full suite. |
| Reservation widget focused tests | PASS; 3 navigation/lifecycle/restart/guard cases. |
| Task source/test `git diff --check` | PASS, exit 0. |
| Whole-working-tree `git diff --check` | Exit 2: preexisting `BATCH_02_REPORT.md:127` trailing whitespace/blank EOF line. Preserved as unrelated user work. |
| `flutter build apk --debug` | PASS on final run, exit 0, 25.0s, with process-only GRADLE_OPTS workaround described below. |
| Manual Android/device tests | NOT PERFORMED. |

### Android build environment and workaround

The initial `flutter build apk --debug` exited 1 after 234.1s. Kotlin incremental
compilation failed for package_info_plus, url_launcher_android and
shared_preferences_android: their dependency sources are on C: while the Android
project is on D:, and Kotlin could not relativize/cache paths across drive roots.
No mobile source compilation failure was reported.

With process-only JAVA_HOME set to Android Studio's JBR, the previously documented
workaround succeeded from `android/`:

```powershell
.\gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'
```

Result: BUILD SUCCESSFUL in 1m27s, exit 0, 302 tasks (35 executed, 267 up-to-date).
APK: `build/app/outputs/flutter-apk/app-debug.apk` (183,510,827 bytes at that build).

A Flutter retry using ORG_GRADLE_PROJECT environment variables still failed with
the same cache problem (59.8s). A diagnostic `gradlew.bat properties -q` confirmed
that the equivalent system properties in process-only GRADLE_OPTS are recognized:

```powershell
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_OPTS = '-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process'
flutter build apk --debug
```

Final result: exit 0, Gradle completed in 25.0s; Flutter reported Built build/app/outputs/flutter-apk/app-debug.apk. No Gradle project,
plugin, machine or global environment settings were edited. Existing Gradle,
Java native-access and deprecated Kotlin/Android plugin notices remain outside
this task. Future builds on this environment may need the same workaround.


## Final task status

COMPLETE for Task 024.2.1's local/mock implementation and automated checks.
All 405 tests, static analysis, dependency installation and final Flutter debug
APK build passed. The physical Android checklist remains unverified. Backend
integration, receipt UI and subsequent tasks were not started. Working changes
are intentionally uncommitted on the original branch.
