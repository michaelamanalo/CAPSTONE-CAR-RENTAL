# Task 024.2.5 — Mobile booking rework integration verification plan and progress

**Goal:** Verify Tasks 024.2.1–024.2.4 as one local customer workflow; correct only
reproducible integration defects and produce evidence plus a device checklist.
**Architecture:** Retain the existing app-owned BookingStore, local preferences,
private receipt storage, reference ledger and notification repositories. Exercise
real repository/model combinations with controlled clocks and app widgets; replace
only native/external boundaries in automated checks. No new product features.
**Tech stack:** Flutter/Dart, flutter_test, SharedPreferences, app-private files.
**Spec:** User attachment 73ee54ad-8e3a-4f6c-b644-70a895ffdcff/Pasted text.txt.

## Initial state and constraints

- Branch FLUTTER-FRESH-START; working tree clean at this task's initial inspection.
  Prior task reports describe dirty states at their own start; current inspection
  takes precedence. No Git writes are authorized or planned; preserve all work.
- No AGENTS.md found in the repository or D:/, D:/Codestuuf/ ancestors.
- Read Task 024.2.1–024.2.4 reports and relevant booking/payment/auth/profile,
  persistence, vehicle, countdown, notification, reference and SOS code/tests.
- SUPABASE_AUTH_APPROVED=false inspected and retained. No live Supabase, SQL,
  schema/migrations, web, payments, CAPTCHA, recovery, Tracksolid or proximity work.
- Run work inline; no branch/worktree/commit changes. The requested progress file
  is the implementation plan/ledger, avoiding an extra unrelated plan document.

## Review focus

1. Combined ledger + receipt + booking save at exact expiry boundaries: no late
   submission/renewal, no duplicate payment reference, no released submitted lock.
2. Fresh repository/app reconstruction restores the same local owner/reference,
   private receipt and original deadline; expired history remains terminal.
3. Cross-owner operations, including late asynchronous results, never expose or
   modify another customer's booking or receipt.
4. Notifications remain owner-scoped and deduplicated across state changes and
   restart; display references never replace internal associations.
5. Foreground/background and debug lifecycle changes keep payment and rental
   countdowns separate; customer screens expose no staff mutation actions.

## Execution checklist

- [x] 1. Inspect source/reports and run complete unmodified baseline suite.
- [x] 2. Map all 16 scenarios to existing evidence; add focused integration tests
      where existing tests exercise only separated components. Planned file:
      test/booking_workflow_integration_test.dart. Use actual local profile,
      booking preferences, reference registry, private receipts and notification
      persistence; controlled UTC clocks and synthetic PNG input only.
- [x] 3. Reproduce any defects in tests before targeted source changes. Record
      root cause, exact changed files and red/green results. Preserve unrelated
      behavior; no refactor/features solely for test convenience.
- [x] 4. Run pub get, analyzer, full suite, modified-Dart formatting, diff check
      and debug APK on final code. Use only documented process-local Windows
      JAVA_HOME/GRADLE_OPTS workaround if needed. Fresh final review.
- [x] 5. Write TASK_024_2_5_REPORT.md with scenario-by-scenario evidence, exact
      totals, warnings/failures/skips, numbered physical-device checklist,
      limitations and all future backend checklist items. Classify local result;
      explicitly keep device/native and live RLS/backend verification pending.

Baseline complete-suite run completed successfully; logs/exit markers under ignored
.dart_tool/task02425_*. No physical-device test or live backend claim is permitted.


## Completed evidence ledger

- Baseline: all 514 tests passed, exit 0, 7m52s.
- Added test/booking_workflow_integration_test.dart: real local profiles,
  preferences, reference ledger, notification persistence, real private receipt
  copy/read, exact expiry boundaries, ownership and app/widget restoration.
- Initial focused widget failed for invalid lifecycle simulation and a wrong
  existing button label. Corrected test-only sequence/selector; all 11 passed.
- No reproducible production defect found; application source/configuration and
  all previously tracked files remain unchanged.
- Independent final reviewer audited the scenarios/source/tests and found no
  additional concrete production integration defect or important coverage gap.
- flutter pub get: exit 0; 19 newer-package notices, no dependency changes.
- flutter analyze: exit 0; no issues, 22.0s.
- Full final flutter test --reporter expanded: exit 0; all 525 tests passed
  (514 existing + 11 new), 2m44s; no skipped automated tests reported.
- Modified-Dart format check: exit 0; zero changes.
- git diff --check: exit 0; no tracked modifications; only the task test and
  requested report/progress files are new. Branch FLUTTER-FRESH-START preserved.
- flutter build apk --debug: exit 0; Gradle 46.6s; app-debug.apk 189,371,067 bytes.
  Only documented process-local JBR/GRADLE_OPTS workaround used.
- Existing map-service policy notices and Java/Gradle native-access warnings
  recorded in report. No final errors or analyzer findings.
- SUPABASE_AUTH_APPROVED=false rechecked; no live backend/database/auth/payment/
  web/CAPTCHA/recovery/Tracksolid/proximity or Git write operations.
- Numbered Android checklist includes starting conditions, exact actions,
  expected/failure outcomes, observation record and evidence screens. Physical
  testing is NOT PERFORMED; stock APK lacks a normal multi-owner switch, so
  manual multi-owner proof needs the controlled harness rather than two phones.
- All 14 requested future backend checklist areas documented, not implemented.
- Final classification: PASS for local prototype automated integration and
  checklist/documentation scope. Actual device/release and live RLS/backend
  verification remain pending. No subsequent task started.
