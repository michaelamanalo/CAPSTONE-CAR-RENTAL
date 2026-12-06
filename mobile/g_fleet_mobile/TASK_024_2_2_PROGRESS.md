# Task 024.2.2 progress and implementation plan

Initial state: clean working tree on FLUTTER-FRESH-START. No AGENTS.md found.
Task 024.2.1 foundation inspected: persisted, customer-owned timed reservations,
serialized admission, terminal expiry and restored profile identity are present.
Baseline analysis and all 405 existing tests passed. No commits/branch/backend/web/SQL changes.

Design and sequence:
1. Add test-first receipt domain/repository cases; retain booking architecture.
2. Extend LocalBooking with a private receipt draft reference, submission time,
   Submitted payment status and Awaiting Payment Verification reservation state.
   Retain v1 booking snapshots with optional receipt fields for compatibility.
3. Add configurable demo payment instructions and receipt validation/storage.
   Use image_picker (no existing picker) and existing transitive path_provider
   as a direct dependency. JPEG/PNG only, 5 MiB cap, signature and decoder checks,
   bounded image dimensions. Copy validated images into application-support
   storage with random internal filenames; never log receipts or financial data.
4. Serialize draft selection/removal/submission through BookingStore. Enforce
   current customer/visit, expiry again after asynchronous validation, durable
   submission before success, immutable submitted receipts and idempotent taps.
   Submitted/unverified bookings retain schedule locks and count toward the
   existing one-unpaid/pending hold limit until future staff verification.
5. Show payment instructions after save; provide Continue later and Resume
   Payment in history/details. Preserve original booking/deadline across restart,
   and retain selected receipt drafts once their private copy is saved.
6. Test selection/preview/errors/replacement/removal, expiry during selection,
   submission/locks/idempotency, restart/customer isolation and regressions.
   Run pub get, analyze, full tests and debug APK build, independent code review,
   then finish REPORT and this checkpoint. Physical Android checks remain manual.

No real accounts, payment QR codes, gateway actions, receipt verification,
auth changes, live Supabase/Storage, SQL, migrations or web changes are included.

Verification checkpoint:
- Baseline: analyze clean and all 405 existing tests passed.
- New state RED test reproduced missing awaitingVerification state.
- Independent review identified slow-write expiry resurrection and unsafe narrow
  image upscaling; fixed with persisted expiry reconciliation and bounded decode.
- Slow select/remove/submit write RED tests reproduced late success, now pass.
- Continue later RED test reproduced extra navigation pops, now guarded.
- New tests: 26 repository/private-file cases and 10 widgets, all pass.
- Final flutter test --reporter expanded: all 441 passed, exit 0, 3m35s.
- Final flutter analyze: no issues, exit 0. flutter pub get: exit 0.
- git diff --check: exit 0. SUPABASE_AUTH_APPROVED remains false.
- Debug APK build passed, exit 0, Gradle 321.0s, using the process-only workaround.
- Native Android gallery, external-app return and force-stop tests remain manual.
- No auth, SQL, backend, web, account/payment integration or Git history changes.


Final status: COMPLETE - Task 024.2.2 local/mock implementation and automated
verification. All 441 tests pass (405 existing + 36 new); analysis/pub get/diff
check/build exit 0. APK: build/app/outputs/flutter-apk/app-debug.apk. Manual native
Android/force-stop/external-app checks remain pending, with checklist and known
limits in TASK_024_2_2_REPORT.md. No subsequent task, commit or branch change.
