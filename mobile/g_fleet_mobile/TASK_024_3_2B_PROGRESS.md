# Task 024.3.2B — Local/backend data isolation progress

Date: 2026-12-08 (Asia/Manila). Branch FLUTTER-FRESH-START, initial tree clean.
No AGENTS.md found in repository/inspected ancestors. Read readiness S1/S2 and
logout report/source. Keep approval false; no live service/SQL/Git writes.

Plan (inline, test-first):
- [x] Prove backend-authenticated Home can currently expose same-ID local data or
      use local booking/availability; record red test.
- [x] Introduce explicit localPrototype/developmentDemo/backend source modes,
      selected from existing auth/profile/demo state. Suspend access on owner/mode
      changes; no parallel authentication or backend cache/schema.
- [x] Block local store operations for backend mode before local read/expiry/
      allocation/file work. Keep demo records separate in memory from ordinary
      persisted records; local multi-owner overlap remains within local mode.
- [x] Capture/check visit around async work, reject stale source results, preserve
      already-started local durable writes for their original local owner.
- [x] Replace backend sample catalogue/booking/payment routes with explicit not-
      connected states; preserve native maps/profile/logout and existing disabled
      messaging/notification/SOS paths. No mock backend success.
- [x] Test source/owner/alias/async/data preservation and local regressions; adjust
      old backend-mock expectations without removing coverage intent.
- [x] Analyze/full tests/debug APK/format/diff checks, independent review, final
      report and unperformed physical-device checklist; stop after024.3.2B.

Evidence:
- Red original same-ID backend widget test reproduced S1/S2 exposure.
- Demo replay regression found shared reference binding; fixed with per-visit
  demo binding namespace, leaving ordinary bindings unchanged.
- Independent review found same-owner auth notification ending demo source and
  stale confirmation result after a durable local write. Fixed, added regression
  coverage (including source round trip), and re-reviewed successfully.
- First full suite: 545 passed, exit 0. Focused review regressions: 41 passed.
- Final analyzer: clean, exit 0, 5.5s. Final debug APK: built, exit 0, 78.6s;
  documented process-only JDK/Kotlin workaround, no project/global changes.
- Final full suite: all 547 passed, exit 0, 2m56s (539 prior +8 new); no skips.
- Final formatting: 21 Dart files checked, zero changes required, exit 0.
  `git diff --check`: exit 0. Only this task's mobile source/tests/docs changed.
- Report/manual Android checklist complete; no device/live-backend verification
  claimed. SUPABASE_AUTH_APPROVED remains false. No Git writes/branch changes.

**PASS — Task 024.3.2B complete.** Stop here; no subsequent task started.
