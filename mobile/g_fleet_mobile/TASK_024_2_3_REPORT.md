# Task 024.2.3 - Mobile booking lifecycle and payment status

Date: December 7, 2026 (Asia/Manila).
Scope: mobile/g_fleet_mobile only.
Status: COMPLETE - local/mock implementation and automated verification passed; manual Android/release checklist pending.

## Initial state and inspection

Branch FLUTTER-FRESH-START. The profile screen already had an uncommitted debug
logout addition; that exact change was preserved and is not part of this task's
implementation inventory. No commits, staging, pushes, merges, resets or branch
switches were performed. No AGENTS.md was found in the repository/inspected
ancestors. Reports 024.2.1 and 024.2.2 and the current booking/payment, persistence,
availability, countdown, debug-fixture and notification implementations were read.
Baseline analysis was clean and all 441 existing tests passed in 3m38s.

Existing LocalBooking combined reservation/payment state in ReservationState.
The store already persisted deadlines and receipts, serialized writes and guarded
expiry/ownership. Details showed schedule-only pickup/return indicators for all
bookings. Notifications were visit-owned memory with a temporary preview owner
for unconfigured local auth, so refreshed/restored Home visits could recreate them.
Existing Developer Tools provided opt-in memory-only DEV records and a backend/
release guard; this architecture is reused.

## Separate states and compatibility

LocalBooking now exposes BookingState and PaymentStatus independently:

- Booking: Pending, Approved, Active, Completed, Cancelled, Expired, Rejected.
- Payment: Unpaid, Submitted, Verified, Rejected.

Refunded was not needed for existing display compatibility and was not added.
No refund behavior exists. PaymentStatus.notSubmitted remains an alias of Unpaid
for previous callers. ReservationState is now a legacy snapshot/API projection,
not a separately mutable lifecycle. Existing pending/receipt v1 snapshots still
restore without resetting their timestamps. New snapshots store canonical booking
and payment states and event timestamps alongside the compatibility projection.

State/history validation rejects incompatible payment/booking combinations,
missing milestones, out-of-order timestamps, contradictory approval history on
pending/unpaid records, and mismatched legacy/canonical state projections.
Only publicRejectionReason is modeled for customer display. There is no field for
internal administrative notes.

## Local transition matrix

The matrix describes the local value-model and controlled fixture transitions,
not a database enum/schema or business authorization contract. Customer-store
mutations remain reservation creation, receipt draft/submission and unpaid expiry.
There is no customer repository method to approve, verify, activate, complete,
reject, reopen or cancel a booking.

| Event | Required state | Result | Source available in this task |
| --- | --- | --- | --- |
| Reservation saved | Valid schedule and local availability | Pending + Unpaid, original configured hold | Existing customer booking store |
| Receipt submitted | Pending + Unpaid, valid private receipt before deadline | Pending + Submitted | Existing serialized customer submission |
| Payment verified | Pending + Submitted | Pending + Verified | DEV fixture/test simulation only |
| Payment rejected | Pending + Submitted | Rejected + Rejected, optional public reason | DEV fixture/test simulation only |
| Booking approved | Pending + Verified | Approved + Verified | DEV fixture/test simulation only |
| Pickup confirmed | Approved + Verified | Active + Verified | DEV fixture/test simulation only |
| Return confirmed | Active + Verified | Completed + Verified | DEV fixture/test simulation only |
| Booking rejected | Pending | Rejected, payment history retained | DEV fixture/test simulation only |
| Cancellation history example | Pending or Approved fixture | Cancelled, payment history retained | DEV fixture/test simulation only |
| Hold expired | Pending + Unpaid at/after original deadline | Expired + Unpaid | Existing local reconciliation |
| Any further event after Completed/Cancelled/Expired/Rejected | Terminal | Rejected | No automatic reactivation/replacement |

No existing customer cancellation policy or action was found. None was invented:
cancellation examples represent a supplied staff-originated historical result,
not a customer eligibility/refund/reopening workflow. Future server authorization
must determine actual cancellation rules. Receipt correction/reopening after
rejection is deliberately unavailable. Repeated receipt submission stays idempotent
through the existing store and never approves a booking or restarts its deadline.

## Availability

The common LocalBooking.blocksAt predicate protects Pending + unexpired Unpaid,
Pending + Submitted, Pending + Verified, Approved, and Active schedules. Completed,
Cancelled, Expired and Rejected release their intervals while retaining history.

Conflicts still require the same sample make/model and half-open overlap
[newPickup < existingReturn && existingPickup < newReturn]. Adjacent and unrelated
dates remain available. Actual fleet IDs remain a backend requirement.

The existing abuse limit remains for a customer's one unpaid or unverified
Pending booking. A Submitted receipt is not proof of payment. Verified, Approved
and Active records no longer hit that unpaid cap, so that owner may book unrelated
available dates/vehicles. Selected-schedule feedback and repository admission now
agree about the owner cap as well as overlap protection. Other customers remain
able to book non-overlapping dates throughout.

Explicitly installed lifecycle DEV holds participate in local overlap checks while
opted in, permitting approval/active availability verification. Default legacy DEV
schedule examples remain display-only. Clear/end visit removes synthetic locks;
no DEV record enters the customer's persistent booking snapshot.

## Countdown and interface

My Bookings, Details and payment information show lifecycle and payment labels
separately. Pending/Unpaid retains Complete Payment through the existing Resume
Payment action. Submitted receipts expose View submitted receipt. Approved shows
Booking confirmed and explains that pickup requires staff confirmation. Active
has a remaining-rental-time detail view and preserves existing map/SOS functions.
Completed stops its countdown and keeps history. Rejected displays only a supplied
public reason. Expired cards offer Create a new reservation through the ordinary
browse/form/availability flow; this never reactivates the old booking.

ReservationCountdown is only a running payment countdown for Pending + Unpaid.
Pending + Submitted explicitly says the timer stopped while awaiting verification.
There is no invented review deadline. Verified/Approved have no running rental
countdown. Details computes active remaining time only after the Active state is
supplied, using scheduled return minus the injected store clock. Return-time
passage alone never confirms pickup/return or completes a booking. An overdue
Active record displays that staff return confirmation is still required.

The existing minute refresh for rental duration is preserved, with foreground/
resume handling and an injected clock. Completed cancels it. Legacy non-lifecycle
DEV schedule examples keep their clearly labeled schedule-only indicators.
Themes, layout conventions, pricing snapshots, navigation, authentication,
registration, messaging, maps and SOS remain in place.

## Debug fixtures

The existing Developer Tools gains a Booking lifecycle fixture (debug only)
selector. Scenarios: legacy standard, awaiting payment, receipt submitted,
payment verified/rejected, booking approved, pickup confirmed, return confirmed,
booking rejected, cancelled and expired. Load/Reset installs the selected snapshot;
Clear removes it. IDs use DEV-, simulated steps use the same pure transition rules,
and all fixture timestamps are deterministic relative to the supplied clock.

Fixture examples do not modify a customer's saved booking to simulate approval.
They have no real receipt file, show an explicit development notice in payment
details, and do not expose ordinary receipt editing on their synthetic snapshots.
They never persist as bookings or notifications. Their unpaid expiry also
reconciles consistently in memory. Existing kDebugMode/opt-in/visit/backend guards
apply to both selector and installation. There is no fake live administrator
screen and no ordinary customer approval/pickup/return capability. Release behavior
is guarded in code; no release APK/device verification was performed.

## Notification behavior and persistence

BookingNotificationEvents projects stable local event IDs for saved reservation,
nearing expiry, expired reservation, receipt submitted, payment verified/rejected,
booking approval and booking rejection. Milestone events have distinct IDs; a
payment rejection does not produce a duplicate booking-rejection notice for the
same rejection. Reasons are customer-safe supplied text, not staff notes.

The configurable nearing threshold defaults to five minutes. It only applies to
Pending + Unpaid, and reminder timestamps cannot predate creation for short
configured holds. It is a reminder threshold, not a new hold/review deadline.

The existing NotificationController/UI remains. PreferencesNotificationRepository
stores non-development local events and read flags under an owner-scoped versioned
SharedPreferences key. IDs and read flags survive Home/app restoration. Read state
merges monotonically, including initial-load versus mark-read races. An app-owned
NotificationRepositoryScope shares one serialized writer across Home visits and
owners. Disposing Home no longer erases durable event history. Demo notifications
still use the original memory repository and seeded events are never persisted.

Home uses the stable profile owner instead of the temporary preview visit reference.
It reconciles every 15 seconds while foregrounded and on resume, also reacting to
store changes. No background delivery, remote push or Supabase Realtime was added.
When the application is not running, notices are reconciled on the next foreground
load. A later visit/restoration does not recreate an event as a new unread notice.

## Files created

- lib/features/bookings/presentation/widgets/booking_lifecycle_summary.dart
- lib/features/notifications/domain/booking_notification_events.dart
- lib/features/notifications/data/preferences_notification_repository.dart
- lib/features/notifications/presentation/notification_repository_scope.dart
- test/booking_lifecycle_test.dart
- test/booking_notification_lifecycle_test.dart
- test/booking_lifecycle_screen_test.dart
- TASK_024_2_3_PROGRESS.md and TASK_024_2_3_REPORT.md.

## Files modified by this task

- lib/features/bookings/domain/local_booking.dart - canonical states, compatibility
  projections, validation, allowed transitions, lock and countdown predicates.
- lib/features/bookings/data/booking_store.dart - unified availability/owner cap,
  terminal receipt restrictions, fixture validation/expiry and existing admission.
- lib/features/bookings/data/booking_persistence.dart - backward-compatible states,
  milestones, public reason and consistency checks.
- lib/features/bookings/presentation/booking_details_screen.dart - lifecycle labels,
  approved/pickup distinction and Active-only rental countdown.
- lib/features/bookings/presentation/my_bookings_screen.dart and
  presentation/widgets/booking_card.dart - state summaries and applicable actions.
- lib/features/bookings/presentation/payment_instructions_screen.dart and
  presentation/widgets/reservation_countdown.dart - correct separate status/timer
  displays, terminal restrictions and explicit synthetic receipt information.
- lib/core/development/development_fixtures.dart, development_seed_controller.dart,
  development_tools.dart - controlled lifecycle scenarios in existing architecture.
- lib/features/notifications/presentation/notification_controller.dart - stable
  event projection, loaded/read merge and durable repository support.
- lib/features/home/presentation/home_screen.dart - stable notification owner,
  lifecycle synchronization and foreground/resume reconciliation.
- lib/app/app.dart - app-owned notification repository scope; auth unchanged.
- test/booking_details_test.dart - Pending must not start an active-rental timer.
- test/my_bookings_test.dart - tap explicit View Details, preserving distinct new
  reservation actions; scroll sufficiently through expanded 320px/large-text cards.

The preexisting debug logout profile diff remains preserved and is excluded from
this inventory. No new dependencies, SQL/PostgreSQL enums, migrations, database
schema, web application, backend/auth configuration or payment service changed.

## Verification and review

Baseline: clean analysis and all 441 tests passed. The initial missing-lifecycle
state test failed before implementation. New tests exercise all allowed and
forbidden matrix events, terminal protection, separate verification/approval,
approved/active overlap versus unrelated dates, owner cap, receipt restrictions,
completed history, old v1 migration and state restoration, contradictory snapshot
rejection, DEV isolation/expiry, notification types/read-race/dedup/restoration,
short-hold reminder bounds, Active countdown, and customer UI without staff actions.

Independent read-only review found an overly broad owner guard, a loaded unread
snapshot overwriting a concurrent read, and impossible restored milestone history.
These were corrected and covered. Focused lifecycle/notification checks pass 41
cases; focused lifecycle/detail/notification widget regressions pass 43 checks;
all 11 My Bookings tests pass after targeting the explicit detail action. An early
static notification queue caused pending-load timers across app instances; it was
replaced by an app-owned writer. A short-hold reminder test reproduced a timestamp
before creation; it now clamps to creation. Earlier working full-suite failures
were four history tap/scroll assumptions; no tests were removed.

Commands executed: read-only Git/rg/Get-Content inspection, baseline/final flutter
analyze, flutter pub get, dart format and targeted dart fix, controlled-clock
focused tests, full flutter test --reporter expanded, git diff --check, and flutter
build apk --debug. Logs are ignored .dart_tool/task02423_* files. The final Android
command uses only the previously verified process-local Windows workaround:

```powershell
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_OPTS = '-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process'
flutter build apk --debug
```

No global/project Gradle settings were edited. Final command results are recorded below. No application or receipt financial data was added to diagnostic logs.

## Manual verification checklist - NOT PERFORMED

- [ ] Create a local Pending/Unpaid booking: original deadline/countdown, overlap
      protection, Complete Payment and View Details; no active-rental countdown.
- [ ] Submit a synthetic receipt: Pending/Submitted, stopped payment timer, held
      schedule, no approval and no arbitrary verification deadline.
- [ ] Force-stop/relaunch without clearing data: restore owner, booking/payment
      state, unchanged original deadline and notification/read-state history.
- [ ] Load Developer Tools lifecycle samples: verified without approval, approved
      without pickup, Active with remaining time, Completed with stopped timer.
- [ ] Check rejected public reason and Cancelled/Expired history; receipts disabled,
      no customer approval, refund, correction or reopening action.
- [ ] Expire a short configured hold; near/expired notices occur once, and manual
      Create a new reservation uses normal validation without changing history.
- [ ] Verify adjacent/non-overlapping schedules and same-owner approved/active
      compatibility; unpaid/unverified owner cap remains enforced.
- [ ] Clear DEV samples; actual saved records/notices/read flags remain intact.
- [ ] Check 320px/large text, light/dark themes, map/SOS, messages, profile/logout
      and navigation regressions. Confirm no debug approval controls in release.

## Backend and walk-in integration requirements

Web-registered walk-in customers and mobile customers MUST use the same
authoritative fleet availability and concurrency rules. The backend must own
stable vehicle IDs, authenticated ownership, transactional interval exclusion,
pending/unverified abuse limits, idempotency and authoritative server time.
Neither Flutter nor separate web booking logic may independently promise a car.

Authorized staff must verify/reject payment and separately approve, activate and
complete rentals, with audited event timestamps and customer-safe reason fields.
Actual cancellation/reopening/correction/refund policies require business approval
and server enforcement; none are authorized customer actions here. Persist and
deduplicate backend notifications, define read synchronization/retention, secure
receipts and distinguish in-app display from future remote delivery. These mobile
states are not an approved database enum/schema contract. No walk-in registration,
administrative booking creation, refund or future backend work was implemented.

## Known limitations

All behavior remains a local prototype using device time and unencrypted local
preferences/private receipt storage from Task 024.2.2. State validation is not an
authorization boundary against local tampering. No actual staff/vehicle/payment
or remote event is verified. The single app-owned queues do not provide database,
cross-process or distributed concurrency protection. Storage failure, uninstall,
app-data clearing or interrupted writes can affect local recovery/deduplication.
Notification history has no new retention-management UI. Only foreground/resume
reconciliation runs; no background near-expiry delivery is claimed. Submitted
review and overdue Active states require future staff resolution and are never
automatically approved, completed or reassigned. Actual Android/device and release
behavior remain on the unchecked manual list.

SUPABASE_AUTH_APPROVED=false was checked and preserved. No live Supabase auth,
Storage/Realtime, payment APIs/transactions, CAPTCHA, SQL/database/web changes,
actual refunds, commits or branch changes. No subsequent task was started.


## Final automated results

| Check | Actual result |
| --- | --- |
| Baseline analysis/full tests | PASS; no issues, all 441 tests, 3m38s. |
| flutter pub get | PASS, exit 0; no dependency changes. |
| flutter analyze | PASS, exit 0; no issues, 3.1s. |
| Focused lifecycle/notification checks | PASS, 41 cases. |
| Focused lifecycle/details/notification widgets | PASS, 43 cases. |
| My Bookings regressions | PASS, all 11 cases. |
| flutter test --reporter expanded | PASS, exit 0; all 492 tests in 3m03s (441 existing + 51 new). |
| git diff --check | PASS, exit 0. |
| Final format check | PASS; zero changes required. |
| flutter build apk --debug | PASS, exit 0; Gradle 154.5s with process-only workaround above. |
| Actual Android force-stop/native UI/release checks | NOT PERFORMED. |

APK: build/app/outputs/flutter-apk/app-debug.apk, 189,371,067 bytes at the final
build. Flutter reported Built build/app/outputs/flutter-apk/app-debug.apk. No
installation or physical-device success is claimed.

## Final task status

COMPLETE for Task 024.2.3's local/mock implementation and automated checks. Booking
and payment lifecycle, availability, countdowns, fixtures, persistence and in-app
notification behavior are reconciled. All 492 tests and requested commands passed.
The manual Android/release checklist remains unverified. Existing debug logout
work remains preserved and all changes remain uncommitted on FLUTTER-FRESH-START.
No subsequent task was started.
