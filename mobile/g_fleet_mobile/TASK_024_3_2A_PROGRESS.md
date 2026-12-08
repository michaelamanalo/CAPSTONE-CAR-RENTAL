# Task 024.3.2A — Debug-only logout correction progress

Date: 2026-12-08 (Asia/Manila). Branch FLUTTER-FRESH-START.
Initial tracked tree clean; preserved five untracked prior deliverables:
Task024.2.5 report/progress/integration test and Task024.3.1A report/progress.
No AGENTS.md found in repository/inspected ancestors. Approval false retained.

Verified issue: profile visibility allows verifiedId != null outside debug, and
its callback invokes unguarded CustomerAuthController.signOut directly. There is
no confirmation. Default unconfigured local logout also returns without changing
presentation state because auth identity is null.

Design/plan (execute inline; no Git writes or live services):
- [x] Add tests proving confirmation/cancel/backend warning and stale-owner safety;
      observe failure before implementation.
- [x] Add a customer-specific controller action guarded by kDebugMode and valid
      local/verified-backend context, with expected owner epoch. Keep internal
      signOut, SDK refresh/restoration and invalidation mechanisms intact.
- [x] Encapsulate confirmed debug logout in a stateful profile button: guard
      visibility/callback, block duplicate callbacks, recheck owner after dialog,
      report failure safely, navigate to entry only after success. Demo stays out.
- [x] Cover real app presentation cleanup plus persisted booking/receipt/reference
      preservation, ordinary restart and auth identity-loss protection using mocks.
- [x] Exercise actual compile-time debug/profile/release constants in focused tests
      without adding a production mode-override argument. Run analyze/full suite/
      debug APK and modified Dart formatting; independent final review.
- [x] Create report/manual Android checklist and classify actual results. No
      physical-device verification claim; stop after024.3.2A.

Final evidence:
- Confirmed original visibility/action bug; test-first no-dialog failure observed.
- Implemented guarded customer API, confirmed UI and local presentation invalidation;
  internal signOut/provider invalidation and SDK persistence/refresh remain unchanged.
- Reproduced and fixed duplicate dialog answer popping extra navigation.
- Normal focused debug checks: all14 new tests passed.
- Profile constants:5/5 passed, including full profile widget visibility.
- Release constants:5/5 passed using direct production action/control builder.
  A full forced-release widget mount hit Flutter _focusDebug instrumentation;
  this is documented, not claimed as native/AOT release-device verification.
- Full final tests:539 passed (525existing+14new), exit0,3m44s.
- Analyze: no issues, exit0,21.6s; test-only protected builder lint exception explained.
- Format:6 modified/new Dart files checked, zero changes, exit0.
- Debug APK: exit0, Gradle231.3s, documented process-only JBR/GRADLE_OPTS workaround.
- Read-only independent review: no findings. git diff --check exit0.
- SUPABASE_AUTH_APPROVED=false retained; no SDK/data/backend/registration contract,
  dependency, database, SQL, web, CAPTCHA/password/OTP/recovery or Git write changes.
- Report contains Android checklist and limitations. Physical-device/live backend/
  release-profile AOT checks NOT PERFORMED. Final classification PASS for requested
  implementation and automated scope. Stop at024.3.2A.
