# Task 024.2.2 - Mobile payment proof and booking recovery

Date: December 7, 2026 (Asia/Manila).
Scope: mobile/g_fleet_mobile only.
Status: COMPLETE - local/mock implementation and automated verification passed; manual Android checklist pending.

## Repository state and prerequisite inspection

The initial working tree was clean on FLUTTER-FRESH-START. No commits, staging,
pushes, merges, resets or branch switches were performed. No AGENTS.md was found
in the repository or inspected ancestors. Task 024.2.1's report and implementation
were inspected before editing. The persisted owner/deadline, serialized store,
terminal expiry, schedule overlap and profile identity restoration were present.
Baseline flutter analyze passed; all 405 existing tests passed in 2m23s.

There was no image-selection implementation/dependency. path_provider was already
a transitive dependency. Existing customer authentication/profile restoration
was reused unchanged. BookingStore remains the repository; no parallel booking
system, live backend or database integration was introduced.

## Implementation summary and state behavior

Reservation confirmation still saves the booking immediately. Its existing review
route now displays Payment Instructions after success. Continue later returns to
My Bookings without discarding the reservation. Resume Payment on active booking
cards and details opens the existing booking by reference, bypassing vehicle/form
entry. Submitted and expired bookings expose View payment details from Details.

| Booking state | Payment representation | Schedule and countdown |
| --- | --- | --- |
| Awaiting payment | Not submitted; optional saved private receipt draft | Original timed hold and overlapping schedule lock remain. |
| Awaiting payment verification | Submitted, with persisted submission timestamp and receipt reference | Original payment countdown stops; conflicting schedule remains locked. |
| Reservation expired | No receipt submission allowed; saved history retained | Rental schedule released; original deadline never resets. |

There is no approved, paid or payment-success transition. The success text is
"Payment receipt submitted. Awaiting verification by SGT." It explicitly says
this does not confirm payment or approve the booking. Until future staff review,
a submitted/unverified booking also counts toward the existing one-unpaid/pending
booking limit. It does not free a customer to create additional pending holds.

## Payment instructions design

PaymentInstructions is a configurable value object with GCash, Maya, bank
transfer and physical rental-shop options. Defaults identify themselves as
DEMONSTRATION ONLY and provide no payable account number, real account identifier,
QR code, invented address or contact number. The screen says not to send money
using demonstration information. It only displays instructions; actual payment
would occur outside G-FLEET. Physical payment copy is identified as that option.

The screen includes stored vehicle, exact rental schedule, booking reference,
estimated total from the stored rental quote, remaining hold, selectable receipt,
preview, remove/replace controls, submit action and Continue later. The established
BookingPage, pricing summary, layout/theme and separate rental countdown remain.

## Receipt selection, validation and private storage

Added image_picker 1.2.4 for existing-image gallery selection and promoted
path_provider 2.1.6 to a direct dependency. image_picker supplies the platform
selection UI; the application requests only ImageSource.gallery, with no camera
capture, metadata request or new broad storage permissions. path_provider supplies
application-support storage. These choices reuse Flutter-maintained packages:
[image_picker](https://pub.dev/packages/image_picker) and
[path_provider](https://pub.dev/packages/path_provider).

PrivateReceiptFiles copies selected bytes into payment_receipts under application
support storage, with random 128-bit hexadecimal internal filenames. No picker
cache path or original filename is persisted. ReceiptAttachment stores only the
internal filename and byte count. It rejects path traversal references.

Validation checks non-empty content, a default 5 MiB limit, JPEG/PNG extension
(case-insensitive), corresponding binary signature, and an actual image decode.
Input images are capped at 16 million pixels. Validation decode dimensions fit
inside 512 by 512 without upscaling, including narrow portraits. Streamed reads
are bounded even if a source changes after its initial length check. Missing,
modified, corrupt, unsupported and oversized files produce sanitized errors.
This is image validation only; no OCR or financial verification occurs.

Draft metadata is saved only after the private copy succeeds. Replacement/removal
updates the booking snapshot before deleting the superseded copy. Unused imported
files are cleaned up when ownership or expiry invalidates the selection. A failed
metadata save leaves the previous draft intact. Submitted receipt data is immutable
through customer controls. Selected and submitted previews read through the
owner-checked store, not an arbitrary path supplied by the widget.

## Persistence, recovery and customer isolation

The existing g_fleet.local_reservations.v1 preference snapshot gains optional
receipt metadata and receiptSubmittedAt fields. Older records without those fields
remain readable. Awaiting verification is an explicit additional reservation state;
payment status Submitted is derived from the submission timestamp. Snapshot loading
validates metadata, internal filename, size and consistent state/timestamps.

The existing persisted local customer identity continues to own the booking.
Neither sign-in nor account recovery was changed. Reopening as that customer
restores the original booking/deadline and selected draft without rerunning the
vehicle selection or booking form. A submitted receipt also restores its pending
verification state and keeps its schedule lock after the original hold deadline.
History/ID lookup, draft selection, removal, preview and submission are restricted
to the active owner and visit. Ownership is checked again after asynchronous copy
and preview work. A private copy already durably attached to its captured owner
never becomes another customer's booking when navigation or identity changes.

Demo bookings remain visit-scoped. Once an image selection has returned and its
private copy/metadata save completed, the receipt draft is recoverable. An Android
kill while the native picker itself is still open may require selecting the image
again; no unowned lost-picker result is automatically attached to a reservation.
The already-saved booking remains recoverable regardless. This limitation is
separate from the primary external-payment/reopen scenario.

## Expiration, submission and concurrency

All draft mutations and submission use the existing single-isolate store queue.
Submission revalidates the private image and then rechecks current customer,
booking state and clock before saving the submission timestamp. It additionally
checks the deadline after the asynchronous metadata write. A write that crosses
expiry is reconciled back to durable expired history and rejected, instead of
publishing an awaiting-verification state or resurrecting an expiry observed by
a countdown. Selection/removal also preserve terminal expiry across slow writes.

Repeated submitted-receipt requests resolve to the original timestamp/record,
including after the original deadline. They create no additional booking or
receipt submission. UI actions disable while pending, and duplicate Continue later
callbacks cannot pop extra routes. Submission is disabled for expired records and
rejected by the store regardless of screen state. Expired payment details display:

- "This reservation has expired. Payment receipts can no longer be submitted for this booking."
- "If you have already made a payment, please contact SGT Car Rentals for assistance."

No automatic refund, alternative-vehicle assignment or rescheduling is implemented.
No contact details were fabricated. Device time remains non-authoritative; these
local checks do not claim server or distributed concurrency protection.

## Files created

- lib/features/bookings/domain/payment_instructions.dart
- lib/features/bookings/data/receipt_files.dart
- lib/features/bookings/presentation/payment_instructions_screen.dart
- lib/features/bookings/presentation/widgets/resume_payment_button.dart
- test/payment_proof_test.dart
- test/payment_screen_test.dart
- test/payment_test_support.dart - synthetic non-financial PNG/JPEG test inputs.
- TASK_024_2_2_PROGRESS.md and TASK_024_2_2_REPORT.md.

## Files modified

- lib/features/bookings/domain/local_booking.dart - receipt draft, submitted
  timestamp/payment status and explicit unverified reservation state.
- lib/features/bookings/data/booking_store.dart - serialized owner/expiry-checked
  selection, preview, replacement/removal and durable idempotent submission.
- lib/features/bookings/data/booking_persistence.dart - compatible optional fields
  and receipt/state validation in the existing booking snapshot.
- lib/features/bookings/presentation/booking_review_screen.dart - payment screen
  after saved confirmation, retaining the existing return-to-history contract.
- lib/features/bookings/presentation/booking_details_screen.dart and
  presentation/widgets/booking_card.dart - recovery/payment detail actions.
- lib/features/bookings/presentation/widgets/reservation_countdown.dart - stop the
  payment timer and show submitted/unverified explanation.
- lib/app/router/app_router.dart - guarded payment-instructions route by booking ID.
- pubspec.yaml and pubspec.lock - image_picker and direct path_provider plus
  resolved picker platform dependencies; no payment/network service package.
- Generated plugin registration: linux/flutter/generated_plugin_registrant.cc,
  linux/flutter/generated_plugins.cmake, macos/Flutter/GeneratedPluginRegistrant.swift,
  windows/flutter/generated_plugin_registrant.cc and generated_plugins.cmake.
- test/frontend_refinement_test.dart - target the card's own InkWell now that its
  Resume Payment button also has an InkWell; duplicate-route assertions retained.

No authentication/profile implementation, SQL, schemas, migrations, web application
source, payment account configuration or Supabase settings were modified.

## Verification and review

Commands: read-only Git/rg/Get-Content inspection; flutter pub add image_picker
path_provider; flutter pub get; dart format; dart fix for style findings; baseline
and final flutter analyze; focused receipt/payment tests and existing booking
regressions; flutter test --reporter expanded; flutter build apk --debug.
Logs are ignored .dart_tool/task02422_* files. No receipt bytes, receipt paths or
financial information are emitted by application diagnostic logging.

Baseline: 405 tests passed. The new unverified-state test failed before the enum
was extended. Independent read-only review identified a slow-write expiry race
and unbounded validation upscaling. Three paused-write tests reproduced selection,
removal and submission success across terminal expiry; the implementation now
rejects each and preserves expired memory/persistence. Decode bounds have a
portrait/landscape regression. A queued Continue later test reproduced extra-route
popping and passes after the navigation guard. Initial test harness errors in
synthetic XFile names and off-screen test tapping were corrected; Android XFile
uses its path basename rather than the optional name argument.

New tests cover instructions/configuration, immediate payment screen, booking
information, PNG/JPEG preview/validation, mismatch/corruption/empty/size/dimension
limits, selection/cancel/removal/replacement, private-copy survival after source
deletion, traversal/missing/changed files, timely and duplicate submissions,
unverified status/lock/countdown behavior, missing receipt, expiry during picker,
copy, validation and metadata save, customer changes/isolation, failed save retry,
restart and draft/session recovery, and 320px/large-text presentation.

Final automated command results are recorded below.

## Privacy and known limitations

Receipt copies and booking preferences are app-private local prototype storage,
not an encrypted financial document vault. They follow device/OS storage and
backup policies; no cloud receipt upload or cross-device recovery was implemented.
Existing history, including selected expired drafts and submitted receipts, is
retained locally. Replace/remove deletes superseded draft copies; there is no new
retention-management interface. App-data deletion/uninstall can remove local data.
Files orphaned by a process kill between file copy and metadata save may remain
private until app-data cleanup; no unrelated user files are scanned or deleted.

Private-file creation and SharedPreferences snapshot writes are separate local
operations, not a database transaction. Failed writes do not publish success;
post-write expiry rollback must also reach storage. Abrupt process/power loss or
storage failure during those operations cannot have server-grade atomicity.
Ordinary restart after a completed save is covered by automated reconstruction
checks; actual Android force-stop, native picker behavior and external-app return
remain manual checks. Device-clock manipulation is not prevented. Pending
verification locks have no customer-side release/approval; future staff review
must resolve them. No live payment, receipt authenticity or staff delivery is claimed.

## Manual Android checklist - NOT PERFORMED

- [ ] Install the new debug APK; restore/register the local customer.
- [ ] Create a reservation; verify instructions, amount, reference and timer.
- [ ] Use Continue later and Resume Payment without repeating vehicle/form entry.
- [ ] Background G-FLEET as if switching to an external payment app; force-stop
      and reopen without clearing app data. Verify the same owner/reference and
      unchanged original deadline with correctly reduced remaining duration.
- [ ] Select synthetic JPEG/PNG screenshots from the native gallery picker;
      preview, replace and remove them. Verify canceled/invalid/oversized input.
- [ ] Select a draft, force-stop and reopen; verify private draft restoration.
- [ ] Submit before expiry, rapidly tap submission, and verify only Submitted /
      Awaiting Payment Verification, with stopped timer and preserved overlap lock.
- [ ] Expire during selection and while backgrounded; verify submission rejection,
      retained expired history and manual-assistance explanation.
- [ ] Check customer isolation with controlled local test owners.
- [ ] Check 320px/large text, light/dark themes, navigation, messages,
      notifications, map/SOS regressions and lack of broad media permissions.
- [ ] Confirm no real account/QR, actual transaction, receipt approval or staff
      notification is implied by this prototype.

## Future backend requirements

Use authenticated server-derived customer ownership, durable object storage with
private access rules and safe media processing, server-time expiry and atomic
receipt-acceptance versus expiration decisions, transactionally enforced overlap
and pending-booking constraints, durable idempotency, upload failure/retry handling,
audited receipt retention/deletion and authorized staff review in the web system.
Only authorized staff may verify/reject a payment and resolve the schedule lock.
Refunds, disputes, rescheduling and alternative vehicles remain manual business
processes. No backend work or subsequent task was started here.

SUPABASE_AUTH_APPROVED=false was checked and preserved. No live authentication,
Supabase Storage, SQL, database/web changes, OCR, gateway API, financial transaction,
CAPTCHA or customer-side approval was introduced.

## Final automated results

| Check | Actual result |
| --- | --- |
| Baseline flutter analyze | PASS; no issues found. |
| Baseline full tests | PASS; all 405 tests, 2m23s. |
| flutter pub get | PASS, exit 0; image_picker and direct path_provider resolved. |
| Final flutter analyze | PASS, exit 0; no issues, 19.3s. |
| Focused new payment tests | PASS; 36 tests (26 repository/storage/validation, 10 widgets), 9s. |
| Final flutter test --reporter expanded | PASS, exit 0; all 441 tests in 3m35s. |
| git diff --check | PASS, exit 0. |
| flutter build apk --debug | PASS, exit 0; Gradle 321.0s, APK built with process-only workaround below. |
| Physical Android verification | NOT PERFORMED; checklist above remains unchecked. |

The working full-suite run preceding the final run failed two checks: the existing
queued-booking-card finder matched both card and Resume button InkWells, and the
new queued-Continue-later test reproduced extra-route popping. Both were corrected;
no tests were removed, and all 441 pass in the final run.

The Android command uses the Task 024.2.1 process-only workaround for this Windows
C:/D: Kotlin incremental-cache environment:

```powershell
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_OPTS = '-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process'
flutter build apk --debug
```

No project/global Gradle settings were edited.


## Android build and final task status

Final flutter build apk --debug exited 0. Gradle completed in 321.0s and Flutter
reported Built build/app/outputs/flutter-apk/app-debug.apk. Existing Java native
access/Gradle notices remain; no source/build setting changes were needed beyond
the process-only workaround. No APK was installed or manually run on a device.
The merged debug manifest was checked for broad media/storage/camera permissions;
none of READ_MEDIA_*, READ_EXTERNAL_STORAGE, WRITE_EXTERNAL_STORAGE or CAMERA
were found.

Task 024.2.2 is COMPLETE for the local/mock implementation and automated checks:
441 tests, analysis, dependency installation, diff check and debug APK build pass.
Manual Android checks remain unverified. No real receipt or financial information
was used in automated tests. Working changes remain uncommitted on the original
branch. No subsequent task was started.
