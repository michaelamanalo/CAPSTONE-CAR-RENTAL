# Task 024.2.5 — Mobile booking rework integration verification

## Executive summary

Date: 2026-12-07 (Asia/Manila). Scope: mobile Flutter application only.
Verification covers the integrated local workflow delivered in Tasks 024.2.1–024.2.4.
The unmodified baseline passed all 514 tests. Eleven additional integration tests
exercise combined profile, booking, receipt, reference, notification and UI paths.
Their focused run passed. No reproducible production implementation defect was
found, so no application source, dependencies or configuration were changed.
Final full-suite results and classification are recorded at the end of this report.

Physical Android testing has NOT been performed. Process termination, external-app
return and gallery selection are modeled in automated tests; native behavior is
listed separately in the manual checklist. Live backend integration and RLS
verification remain pending and are not claimed complete.

## Initial repository state

- Branch: `FLUTTER-FRESH-START`; working tree clean at this task's first inspection.
  Earlier reports describe their own historical dirty states. Current inspection
  governs this task; existing implementation and reports were preserved.
- No `AGENTS.md` found in the repository or inspected ancestors (`D:/`,
  `D:/Codestuuf/`). Read reports `TASK_024_2_1_REPORT.md` through
  `TASK_024_2_4_REPORT.md` and relevant tests/source.
- `config/staging.local.json`: `SUPABASE_AUTH_APPROVED=false` inspected and retained.
- No Git writes, staging, commits, branch changes, resets, merges or pushes.
- No live Supabase connection, SQL, schemas/migrations, web code, payment services,
  CAPTCHA, email OTP recovery, Tracksolid or customer-vehicle proximity work.

## Reviewed implementation files

| Area | Reviewed source |
| --- | --- |
| Application/session routing | `lib/app/app.dart`, `lib/app/router/app_router.dart`, `lib/features/auth/customer_auth.dart`, `customer_auth_controller.dart`, existing mock/backend auth adapters and profile/auth navigation tests |
| Profile persistence/ownership | `lib/features/profile/customer_profile.dart`, `customer_profile_controller.dart`, `customer_profile_repository.dart`, `supabase_customer_profile_repository.dart`, profile screen |
| Booking state/admission | `lib/features/bookings/domain/booking_draft.dart`, `local_booking.dart`, `rental_pricing.dart`, `rental_schedule.dart`, `data/booking_store.dart` |
| Booking persistence/receipts | `lib/features/bookings/data/booking_persistence.dart`, `receipt_files.dart`, payment instructions model and screen |
| Booking presentation | Booking form, review, My Bookings and Details screens; booking card, reservation countdown and lifecycle summary widgets |
| Vehicle identity | `lib/features/home/data/sample_vehicles.dart`, Home and vehicle summary/details presentation |
| References | `lib/core/references/sgt_reference.dart`, `local_reference_registry.dart`, `local_fixture_references.dart`, reference scope and label |
| Notifications | Notification controller, preferences repository, booking event projection, notification model/center and Home reconciliation |
| Debug lifecycle | `lib/core/development/development_fixtures.dart`, `development_seed_controller.dart`, `development_tools.dart` |
| Other regression paths | Existing messaging, navigation/map, connectivity/offline, phone location and SOS controllers, repositories/presentation and their complete test suites |

All existing test files were included in the baseline and final full-suite commands.
New combined tests retain real repositories/models and replace native boundaries
only. No test or audit contacted a live backend; backend adapter tests intercept
HTTP using synthetic data at `unused.invalid`.

## Defects identified and corrections

No reproducible production defect was found in the audited local integration.
No speculative product fixes or unrelated features were introduced.

The initial new widget test had two test-harness errors: it jumped directly from
Paused to Resumed despite an active Flutter lifecycle listener, and selected an
incorrect receipt-submit label. The test now sends the valid
Inactive → Hidden → Paused → Hidden → Inactive → Resumed sequence and taps the
existing `Submit proof of payment` action. Initial focused result: 10 passed,
1 failed. Corrected focused result: all 11 passed in 7 seconds. These were test
corrections, not application behavior changes. The independent reviewer also
identified the selector mismatch before receiving the correction update and
found no further concrete production defect or important coverage gap.

## Files created and modified

Created:

- `test/booking_workflow_integration_test.dart`: 11 combined workflow tests.
- `TASK_024_2_5_PROGRESS.md`: plan, decisions and verification ledger.
- `TASK_024_2_5_REPORT.md`: this report and device/backend checklists.

Modified existing tracked files: none. Application source, prior reports,
dependencies, authentication, configuration and debug logout are preserved.
Ignored diagnostic logs/exit markers: `.dart_tool/task02425_*`.

## Scenario results and evidence

“Automated PASS” means exercised using local repositories/widgets/test clocks,
not performed on a physical Android device. The final full-suite result below
qualifies these results together. Repository reconstruction models a completed
save followed by process recreation; it does not prove crash/power-loss atomicity.

| # | Scenario | Automated result and evidence |
| --- | --- | --- |
| 01 | Ordinary booking | PASS. New combined widget test registers a real local profile, browses Toyota Vios, completes date/time pickers, confirms review, and opens instructions with a 01:00:00 hold and SGT reference. Existing form/review tests check stored schedule and quote. |
| 02 | Conflicting reservations | PASS. Existing `reservation_hold_test.dart`: `simultaneous conflicting local customers serialize behind the first write` pauses the first save, queues the second owner and confirms only the first succeeds. New durable-owner overlap test also rejects January 11–13 against January 10–12 after repository recreation. One app-owned queue only; no distributed claim. |
| 03 | Non-conflicting reservations | PASS. New durable-owner cases allow January 20–22, January 12–14 and January 8–10 against January 10–12. Existing tests cover separate vehicles and the same customer's pending-unpaid restriction. Intervals are half-open, so exact return/pickup adjacency is allowed. |
| 04 | Termination/restart | PASS by simulation. New widget and private-file tests dispose/recreate app/repositories and restore the same owner, booking ID/reference, receipt and deadline; at +17 minutes the original hour has 43 minutes left. Existing countdown tests restore after expiry and preserve terminal history. Physical force-stop remains manual. |
| 05 | External payment simulation | PASS by simulation. New widget backgrounds/resumes with valid lifecycle events, retains the hold, reopens Resume Payment and selects a synthetic PNG through a picker double. Real private-file test deletes the original picked source, reconstructs storage and reads the private copy. No transaction or external payment service is used. Native app switching/gallery remains manual. |
| 06 | Receipt before expiry | PASS. New boundary case submits at deadline −1 microsecond with preferences/reference generation active: Pending + Submitted, payment reference assigned. Submission stays locked after the original deadline; widget shows the stopped payment countdown. No payment/booking approval is implied. |
| 07 | Expiration | PASS. New exact/after-boundary tests restore Expired history, unchanged expiry and released availability. Existing tests prove another customer can use released dates and that clock rewind does not revive persisted terminal expiry. |
| 08 | Late receipt | PASS. New deadline and +1 microsecond cases reject submission, assign no payment reference to the booking and remain expired after restart/retry. Existing `payment_screen_test.dart` checks the explicit SGT assistance copy; repository rejects even without relying on a disabled button. |
| 09 | Duplicate requests | PASS. New durable workflow issues four confirmations concurrently: one `MOCK-000001`/SGT booking and unchanged deadline. Repeated receipt submission after the deadline retains `SGT-Payment-00002` and original submission. Repeated notification sync produces only saved/submitted event IDs. Existing pending-button and slow-write tests cover queued callbacks/retries. |
| 10 | Unpaid limit | PASS. New owner-isolation workflow attempts another vehicle/date for the original unpaid owner and is rejected. Existing tests also preserve the cap for Submitted/unverified Pending bookings; verification/approval are distinct states. |
| 11 | Approval simulation | PASS. `booking_lifecycle_test.dart`, `booking_lifecycle_screen_test.dart` and development-seed tests exercise explicit fixture payment verification followed separately by approval. Ordinary screens lack Verify/Approve/Pickup/Return actions; fixture opt-in/debug/visit/backend guards remain. No customer method performs staff approval. |
| 12 | Active rental | PASS. Existing controlled-clock widget test displays 2d remaining, advances one hour to 1d23h, and checks Active-only rental timing. The original payment deadline does not expire a Submitted/Verified/Approved/Active booking. Time alone never confirms pickup. |
| 13 | Completed rental | PASS. Existing lifecycle/widget/persistence tests apply the controlled return event, stop active timing, release availability and retain history. Later clock advances cannot re-open or re-complete a terminal booking. |
| 14 | Reference identifiers | PASS. New combined workflow checks Customer 00002, Sedan 00001, Booking 00005, Payment 00002 and SOS 00002 while retaining UUID owner/profile separation, `MOCK-*` association and SOS internal booking ID. Existing reference tests cover all formats, copying, serialization, legacy fields, restart, role/category stability and missing backend values. Reserved DEV values explain non-00001 ordinary starts. |
| 15 | Existing functionality | PASS in full-suite automation. Registration/auth/profile/session suites; Home/vehicle/bottom-navigation/theme/accessibility suites; messaging/notification suites; map/navigation/OSM/phone-GPS/SOS suites; offline/connectivity/recovery suites all remain included. Actual GPS permissions, native gallery/clipboard, physical device layouts and release behavior remain unverified. |
| 16 | Customer data isolation | PASS locally. New test changes owner while private preview is pending and rejects its late result. The second owner cannot find, select/replace/remove, submit or preview the first owner's booking; persisted snapshot is unchanged and the first owner still reads its receipt. Existing tests cover owner changes during copy, stale visits, restoration and route availability. Live authenticated RLS and private Storage policy verification remain pending. |

## Controlled time and persistence coverage

Tests do not wait one hour. Injected clocks verify original creation +60 minutes,
HH:MM:SS restoration, exact overlap/adjacency, −1/0/+1 microsecond submission,
restoration after expiry, background/foreground transitions and UTC/local schedule
equivalence. New payment-gate test pauses payment-reference allocation, advances
to expiry, releases allocation and confirms rejection, durable expired history
and released availability. Existing tests additionally cross expiry during image
copy/read and metadata write, reject malformed storage, and handle write failures.

The new private-file workflow uses a generated synthetic PNG, a dedicated system
temp directory, the real `PrivateReceiptFiles` validator/copy/read implementation,
real preference codecs and the real reference/notification repositories. Cleanup
validates the absolute temp prefix before recursive deletion. No user's receipt,
profile data or application storage is deleted by the tests.

## Manual Android verification — NOT PERFORMED

### Starting conditions and record sheet

Install/update `build/app/outputs/flutter-apk/app-debug.apk` on a QA Android device
without clearing existing app data or uninstalling. Preserve any existing data.
Use synthetic contact details and a demonstration PNG/JPEG saved in the device
gallery. Do not send money. Use local/unconfigured mode with approval false.
Choose pickup at least two days ahead so ordinary background/time testing does
not invalidate the rental schedule. Keep real saved bookings separate from DEV
fixtures: Load/Reset/Clear development samples do not approve or erase them.

For EACH numbered row record: date/time/timezone, device model/Android version,
APK version/build, starting owner/booking reference, starting state/deadline,
actions and elapsed/background interval, observed result, pass/fail/not-run,
exact error and screenshot filenames. Screenshot targets below are requested
evidence, not evidence already collected. A crash, overflow, owner/reference
change, duplicate record or unexplained deadline reset fails the relevant row.

| Step | Required start / exact actions | Expected result and failure conditions | Screens to capture / observations |
| --- | --- | --- | --- |
| 1 | Local entry or existing saved profile. If registration is offered, press Continue, enter synthetic name/email/PH mobile and Continue. Open Profile; then browse and open Toyota Vios. | No password/CAPTCHA; correct saved customer fields/reference and vehicle category reference. Fail if internal UUID replaces the display reference or fields/owner change unexpectedly. Existing complete profiles should restore directly. | Registration, Profile, vehicle details; record customer and vehicle reference. |
| 2 | No existing unpaid/unverified hold for this QA owner. Press Book This Vehicle; choose future pickup/return date/time; Continue to Review; record quote; Confirm Mock Booking. | One Pending/Unpaid hold, instructions accessible, approximately 01:00:00, one SGT booking reference, unchanged vehicle/schedule/quote. Fail if the app claims a confirmed payment or starts an active-rental counter. If owner already has a pending hold, use it for later rows; do not erase it to force this setup. | Form, review, payment instructions; record creation/deadline and reference. |
| 3 | Repeat quickly on confirmation while saving; navigate Continue later → Bookings → Resume Payment and return again. | One record and original deadline; navigation does not recreate/extend the hold. Fail if duplicate bookings appear or return navigation pops unrelated routes. | My Bookings list and reopened instructions with reference/time. |
| 4 | With the unpaid hold, attempt another future schedule/vehicle through ordinary browsing/form/review. | Existing-unpaid-reservation restriction; no second booking. Submitted/unverified Pending also remains restricted. | Restriction/error and booking list; record attempted vehicle/range. |
| 5 | Before submission, Home-switch to a harmless app (Notes/Gallery), then return; select the demonstration receipt image, preview it and use Continue later. | Same booking, reduced remaining time; selected image is a saved draft, not a submission/approval. Fail if external switching loses the booking or restarts the hour. | Instructions before/after switch; draft preview; record elapsed interval. |
| 6 | Saved hold/draft. In Android Settings → Apps → G-FLEET → Force stop, reopen G-FLEET; open Bookings → Resume Payment. Do not clear storage. | Same customer, reference, schedule, original deadline and recoverable saved draft; countdown reduced. If killed while native picker is still open, selection may need repeating; saved booking must survive. | Restored Home/Profile, booking list, draft/payment details; record original/restored deadline. |
| 7 | An UNSUBMITTED QA hold. To avoid an actual hour wait, use the controlled-clock automated cases as boundary proof. On a dedicated QA phone only, optionally disable automatic time, advance beyond the recorded deadline, resume G-FLEET, then restore automatic time. Do not change a primary-use phone's time for this check. | Expired history, released interval, no resurrection after automatic time is restored. DEV expired fixture can verify presentation only; it does not prove real timed reconciliation. If neither controlled harness nor dedicated-phone time change is used, mark native timed-expiry NOT RUN. | Expired list/details and new availability attempt; record clock method/deadline. |
| 8 | Expired record from row 7 or DEV expired display fixture. Open details → View payment details; attempt receipt action if present; for real expired record, attempt ordinary new reservation on released dates. | Old record cannot submit/reactivate. Contact SGT assistance text is visible; a separately validated new booking may succeed and receives a distinct reference. DEV fixture is display-only, not a real receipt write test. | Expired payment details/SGT guidance, old and new booking references. |
| 9 | A new real unexpired QA hold (after old expiry), valid synthetic draft. Select image and tap Submit proof of payment, including rapid repeated taps. Continue later and reopen. | Submitted + Awaiting Payment Verification; one payment reference, payment timer stopped, original expiry retained; no approval. Fail if it becomes paid/approved or another hold is created. | Submitted receipt/payment details and My Bookings; record booking/payment reference and submission time. |
| 10 | Submitted record; leave/reopen app, then open notifications, mark relevant notices read, close/reopen notifications and restart app. | Booking and submitted receipt remain; notices/read flags are not duplicated/reset. No claim of staff notification or remote delivery. | Notification center before/after restart and submitted booking history. |
| 11 | Debug local Profile. Under Developer Tools (debug only), choose Booking lifecycle fixture `paymentVerified`, Load/Reset; inspect its DEV details. Then choose `bookingApproved`, Load/Reset and inspect again. | Verified does not itself imply Approved; Approved says pickup requires staff confirmation. No ordinary customer Verify/Approve controls; real saved records unchanged. | Developer Tools selections, verified details, approved details. |
| 12 | Same debug tools; choose `pickupConfirmed`, Load/Reset; open DEV details; background/resume and record remaining rental time. | Active rental remaining is displayed independently of the old payment hold; no payment countdown restart. Time passage alone must not mark Completed. | Active details, lifecycle/payment labels and return schedule. |
| 13 | Choose `returnConfirmed`, Load/Reset; open DEV details; then Clear development sample data and revisit actual saved history. | Completed says rental counter stopped; no active countdown. Clearing DEV fixtures removes synthetic records, preserving actual saved bookings/history. | Completed details, cleared list and preserved real history. |
| 14 | Open SOS, allow/deny phone location deliberately, choose a friendly incident, review and Save locally; copy the SOS reference. Copy profile/vehicle/booking/payment references into Notes. | Approved SGT formats and exact copied text; location permission outcomes explicit; SOS is saved locally with no staff/emergency-service delivery claim. SOS history is visit-owned and is not expected after app recreation. | Permission/result UI, SOS review/saved details, pasted references; avoid sharing precise real coordinates. |
| 15 | Send a fictional local message; inspect notifications; open Map/Navigation and return via Back; cycle bottom tabs/Profile; repeat offline and in light/dark/large-text settings. Exercise profile debug logout if applicable. | Stable navigation and customer identity, usable layout; honest local/offline/unavailable states and GPS permission guidance; no real staff delivery/tracker/proximity claim. Backend network failure must not invent a new authenticated identity. | Messages, notifications, map/GPS result, offline banner, large-text screens, logout entry state. |
| 16 | Cross-customer cases require a controlled same-store mock-owner harness. Stock local APK has no ordinary owner-switch UI; do not invent a switch control, clear data, or use two independent phones as shared-concurrency proof. Run the owner/overlap integration tests and existing paused-write test; reserve physical cross-owner checks for such a QA harness. | Only first overlapping hold succeeds; distinct/adjacent ranges allowed subject to each owner's cap; no foreign retrieval/edit/receipt action. Mark physical multi-owner case NOT RUN on stock APK. Live RLS remains PENDING regardless of local test result. | Harness identity/state/operation evidence if available; otherwise attach automated test output and explicit native NOT RUN. |

No physical, release-mode, native picker, native clipboard or real GPS-permission
success is claimed by this checklist or the automated results.

## Remaining mobile limitations

- The clock is device-controlled; it is not authoritative or tamper-resistant.
  Expiry reconciles during reads/foreground/resume; no worker runs when killed.
- One app-owned store/registry/write queue is not cross-process, cross-device or
  distributed enforcement. Two devices do not share local reservations.
- Preferences are unencrypted prototype storage. Private receipt files are
  app-scoped copies, not server-enforced authorization. Tampered local data is
  outside the local trust model; clearing data/uninstalling removes local history.
- Receipt file, booking metadata, reference ledger and notification writes are
  separate operations. Interrupted writes/power loss cannot provide database
  transactional guarantees. Reserved reference gaps are intentional and not reused.
- Android termination while gallery picker is open may require reselecting the
  image. Completed receipt-copy/save recovery is covered automatically; native
  picker/process lifecycle behavior is still manual.
- Normal customer UI cannot approve/reject payments, approve bookings, confirm
  pickup/return or resolve indefinite verification/overdue Active states. Only
  controlled DEV fixtures simulate staff events; no actual staff access exists.
- References are local demonstration values, not globally authoritative IDs.
  UUID/internal associations remain authoritative within the local app.
- Notifications are local, foreground-reconciled in-app history, not background
  delivery/push or staff messages. SOS/messages remain scoped according to their
  existing local/demo architecture; persistent SOS/GPS history was not added.
- Actual Android installation, release build/guard behavior on device, native
  permissions/clipboard/gallery, real customer sessions and live RLS/Storage
  policy verification remain unperformed.

## Future backend integration checklist — DOCUMENT ONLY / NOT IMPLEMENTED

- [ ] Generate authoritative reservation creation/expiry timestamps from server
      time; return the same timestamps on restore/retry.
- [ ] Create reservations atomically with transactional availability/owner checks.
- [ ] Protect distributed concurrency across all app instances and web clients.
- [ ] Enforce schedule overlap constraints using stable fleet IDs and agreed
      interval/boundary rules, including walk-ins.
- [ ] Process expiration authoritatively and retain terminal history; serialize
      expiry against receipt acceptance so a late receipt cannot revive a hold.
- [ ] Provide server-side durable idempotency keys with owner/payload validation
      for booking creation and receipt submission.
- [ ] Enforce server-side rate limiting and pending/unverified reservation limits.
- [ ] Store receipts privately with authenticated owner/staff access policies,
      validated uploads, size/type limits and safe retention/cleanup.
- [ ] Supply audited staff-only manual payment verification/rejection RPCs;
      approval/pickup/return remain separate authorized transitions.
- [ ] Enforce customer ownership on every booking, receipt, event and lookup using
      authenticated identity; verify actual RLS/Storage policies with two users.
- [ ] Synchronize authoritative booking/payment state and event history into the
      app after reconnect/resume; define notification dedup/read synchronization.
- [ ] Apply the same fleet availability and concurrency rules to walk-in bookings
      and mobile bookings; neither frontend independently promises a vehicle.
- [ ] Generate immutable database reference identifiers with atomic uniqueness,
      non-reuse and legacy backfill, preserving UUID primary/foreign keys.
- [ ] Verify authenticated customer sessions on the server and retain approved
      recovery/ownership behavior; never authorize by a display SGT reference.

Backend schemas, migrations, SQL, RPCs, auth enablement, production payment
services and integrations remain separately authorized future work.

## Automated totals, static analysis and Android build

| Check | Actual result |
| --- | --- |
| Unmodified baseline `flutter test --reporter expanded` | PASS, exit 0; all 514 tests, 7m52s. |
| New integration suite, initial run | 10 passed, 1 failed due to the two test-harness errors documented above; corrected. |
| New integration suite, corrected run | PASS, exit 0; all 11 tests, 7s. |
| `flutter pub get` | PASS, exit 0; existing dependency files unchanged. |
| `flutter analyze` | PASS, exit 0; no issues, 22.0s. |
| Final `flutter test --reporter expanded` | PASS, exit 0; all 525 tests (514 existing + 11 new), 2m44s. |
| Modified-Dart format check | PASS, exit 0; `dart format --output=none --set-exit-if-changed test/booking_workflow_integration_test.dart`, zero changes required. |
| `git diff --check` / tracked-file preservation | PASS, exit 0; no modified tracked files. Only the three task files are new. |
| `flutter build apk --debug` | PASS, exit 0; Gradle 46.6s. |
| Independent final review | No additional concrete integration defects or important verification gaps found. |
| Skipped automated tests | None reported in the final run; no test skip annotations found. |
| Physical Android/native tests | NOT PERFORMED; numbered checklist above. |
| Live backend/RLS/Storage verification | NOT PERFORMED / PENDING. |

APK: `build/app/outputs/flutter-apk/app-debug.apk`, 189,371,067 bytes.
Build success does not imply device installation or native behavior verification.
The existing Windows dependency-source C:/project D: Kotlin-cache workaround was
applied only to the command process:

```powershell
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_OPTS='-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process'
flutter build apk --debug
```

No global environment or project Gradle configuration was changed.

### Warnings, failures and exclusions

- `flutter pub get` reported 19 newer packages incompatible with current
  constraints. No dependency upgrade was performed.
- Map/widget runs printed the existing `flutter_map` public-OpenStreetMap tile
  service policy notice. No new map feature or service configuration was added.
- Android build printed Java native-access/restricted `System.load` warnings
  from Gradle's native-platform dependency. Build still exited 0; these are
  environment/toolchain warnings; the build completed successfully.
- The initial new widget test failure was corrected as detailed above. No final
  test failure, analyzer finding or formatting failure remains.
- Actual device, release-mode and live security testing is pending rather than
  counted as skipped automated tests or successful physical checks.

Logs and exit markers: `.dart_tool/task02425_baseline_tests.*`,
`task02425_workflow.*`, `task02425_pub_get.*`, `task02425_analyze.*`,
`task02425_tests_final.*`, `task02425_format.*`, `task02425_build.*`.

## Final task status

**PASS — local prototype integration verification.** All 16 required scenarios
have passing automated evidence; the requested commands, modified-Dart formatting
and debug build passed. The numbered physical-device checklist and every requested
future backend integration item are documented. No reproducible production mobile
defect required a source correction; verification coverage was expanded instead.

This classification covers the authorized local/test scope. Physical Android,
release behavior and live backend/RLS/Storage enforcement remain unverified.
`SUPABASE_AUTH_APPROVED=false` is unchanged. No production backend, actual payment,
authentication, database, SQL, web or external integration work was performed.
No Git history/branch operations were performed. Existing work and profile debug
logout are intact. Stop at Task 024.2.5; no subsequent task was started.

