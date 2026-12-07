# Task 024.2.3 progress / implementation plan

Initial branch FLUTTER-FRESH-START. Preexisting uncommitted change:
lib/features/profile/presentation/customer_profile_screen.dart (debug logout),
preserved. No AGENTS.md found. Reports 024.2.1/024.2.2 and current booking,
payment, availability, countdown, debug and notification code inspected.
Baseline analysis passed and all 441 existing tests passed.

Design: extend LocalBooking with separate BookingState and PaymentStatus;
keep legacy ReservationState as a compatibility projection for saved v1 records.
Centralize validated transitions and availability predicates. Expiry applies only
to Pending+Unpaid. Pending+Submitted/Verified, Approved and Active protect their
overlapping schedule. Terminal states release it. No customer staff/cancellation
or reopening APIs: only receipt submission and expiry are customer-store writes.
Debug fixture scenarios use the existing opt-in DEV architecture and pure domain
transitions; they never persist or mutate actual customer bookings.

Plan:
1. Test-first missing lifecycle states; implement model/transition matrix and
   compatible snapshot validation/restoration.
2. Align store admission, receipt rules, status/action display; restrict active
   rental countdown to staff-activated Active records. Preserve maps/SOS and
   legacy non-lifecycle fixture schedule examples.
3. Add explicit lifecycle fixture scenario selector to existing Developer Tools.
4. Project stable lifecycle event notifications into the existing controller;
   persist non-development local notices/read state by stable owner to deduplicate
   refresh/restart. Reconcile in foreground/resume, no background delivery/review
   deadline. Near-expiry reminder threshold is configurable (default 5 minutes).
5. Test transitions/invalid states/availability/persistence/countdown/notification
   dedup/debug isolation and regressions. Run pub get/analyze/full test/debug APK,
   independent review, then complete report and manual verification checklist.

No SQL/database enums, web, live auth/backend/payments/refunds, production approval
controls or Git history/branch operations. Cancellation/reopening/refund customer
policies do not exist and will not be invented. Walk-in/mobile must eventually
share authoritative backend availability and concurrency.


Final checkpoint:
- Separate canonical booking/payment states; legacy v1 projection remains readable.
- Transition matrix validated, no customer staff-event mutation API or refund/
  cancellation/reopening workflow. Approved/Active no longer hit unpaid quota.
- DEV scenarios use guarded existing fixture architecture, never durable customer
  history, and expire coherently. Debug logout change preserved unchanged.
- Notifications use stable owner/event IDs/read merge and one app-owned writer;
  no background/remote delivery or review deadline. Short-hold reminder time clamped.
- Independent review's owner guard/read race/contradictory snapshot findings fixed.
- Working UI test failures were pending static-queue load timers and card tap/
  long-scroll assumptions; app-owned queue and explicit detail actions resolve them.
- Final pub get/analyze/test/build/diff check: exit 0. All 492 tests passed in
  3m03s (441 existing + 51 new); debug APK Gradle 154.5s with process-only workaround.
- APK: build/app/outputs/flutter-apk/app-debug.apk. No physical Android/release run.
- SUPABASE_AUTH_APPROVED=false, no live backend/auth/payments/SQL/web/Git history
  changes. Full matrix/results/manual checklist/limits in TASK_024_2_3_REPORT.md.

Final status: COMPLETE - Task 024.2.3 local/mock implementation and automated
verification. Manual Android/release checklist pending. Stop here; no next task.
