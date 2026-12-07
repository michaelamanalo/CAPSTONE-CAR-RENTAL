# Task 024.2.4 progress / implementation plan

Initial branch: FLUTTER-FRESH-START. The working tree contains all uncommitted
024.2.3 lifecycle/notification changes/reports/tests plus debug logout; preserve
all of them. No AGENTS.md found. Identifier models, serializers, fixture sources
and visible ID labels inspected. Baseline: analyze clean, 492 tests passed.

Internal architecture: profile/auth UUIDs; sample vehicles keyed by existing
make/model; bookings MOCK-* plus stable owner/request keys; payments attached to
booking/receipt; SOS LOCAL-SOS-* within a visit. None will be replaced or used
as human-readable IDs/authentication proof.

Plan:
1. Test-first reference formatting, then add strict case/width formats and a
   durable local assignment/high-water ledger (one app-owned serialized writer).
   User-role and vehicle-category changes retain existing assignments. Never
   derive next from record count or expose a ledger reset/delete operation.
2. Add optional reference fields to existing models/serializers. Preserve old
   records and all copies/transitions/relationships. Static sample vehicle refs
   use existing Sedan/SUV/MPV categories. Register them in the ledger to avoid
   conflicts. Document supplied Van/Pickup/Hatchback examples as future approved
   formats without adding categories to the existing catalogue.
3. Assign/persist local customer/booking/payment references at repository save/
   restoration boundaries; no widget-build allocation and no missing-backend
   fallback. SOS remains visit-owned; reserve a fresh local SOS reference for
   each repository record and retain its value through retry/state copies.
4. Replace customer-facing internal UUID displays with optional display refs,
   provide graceful missing values and operational copy-to-clipboard controls.
5. Test formats, width overflow, duplicates, no reuse, restart, role/category
   stability, legacy loading, internal associations, UI/clipboard and regressions.
   Run pub get/analyze/full tests/debug APK; independent review; finish report.

Local references are explicitly demonstration identifiers, not globally unique
production IDs. Future backend must supply authoritative values and sequences.
No admin registration, auth changes, live Supabase, SQL/schema/migrations/triggers/
sequences, web changes or Git history/branch operations are authorized.

Implementation checkpoint:
- Completed optional model fields/codecs and repository-boundary local allocation.
- Added the durable assignment/high-water ledger and fixed demo reservations.
- Updated profile/vehicle/booking/payment/SOS display and clipboard controls.
- Preserved internal association/authorization identifiers and debug logout.
- Added three focused reference test files and updated visible-label regressions.
- Independent review found two issues: backend SOS cache/provenance collision and
  backend-first legacy restoration skipping later local enrichment. Both fixed
  with targeted tests; follow-up review found no remaining concrete blockers.
- Fixed an SOS save completion callback that returned its own pending future.
- flutter pub get: PASS, exit 0; dependency files unchanged.
- flutter analyze: PASS, exit 0; no issues (27.0s), after correcting a new test's
  transition call and style findings.
- git diff --check: PASS; branch remains FLUTTER-FRESH-START.
- config/staging.local.json inspected: SUPABASE_AUTH_APPROVED=false preserved.
- Full tests/debug APK running; final results will be appended after completion.
- Physical-device/Android clipboard/force-stop checklist remains unexecuted.

Final regression correction:
The first complete run exposed two existing SOS tests requiring preservation of
the exact PhoneLocationFix object. The supplemental-key path had reconstructed
the request through its codec. It now copies the request directly, retaining the
original snapshot and association objects. The existing 10 phone-location/SOS
integration checks all pass after this correction. Full verification and APK
packaging were restarted on the corrected source. Final formatting check:
110 files checked, zero changes required. Follow-up analyzer: no issues, 55.7s.

Final results / task status:
- COMPLETE: Task 024.2.4 local/mock mobile implementation and automated checks.
- flutter pub get: exit 0; no dependency file changes.
- flutter analyze on final source: exit 0, no issues (55.7s).
- flutter test --reporter expanded on final source: exit 0; all 514 tests passed
  in 3m21s (492 prior tests plus 22 new reference tests).
- Phone-location/SOS regression rerun: all 10 passed.
- Format check: 110 files checked, zero changes; exit 0.
- git diff --check: exit 0.
- flutter build apk --debug on final source: exit 0; Gradle 87.3s.
- APK: build/app/outputs/flutter-apk/app-debug.apk, 189,371,067 bytes.
- Used process-only JAVA_HOME / GRADLE_OPTS workaround documented in the report;
  no project configuration changes for the workaround.
- Independent follow-up review: no remaining concrete reference blockers.
- Device/native Android checks remain unperformed; checklist in final report.
- SUPABASE_AUTH_APPROVED=false preserved. No live Supabase, SQL/schema/migrations,
  triggers/sequences, web changes, auth changes, admin registration or CAPTCHA.
- Prior lifecycle work and debug logout preserved; no commits or branch changes.
- No subsequent task started. Full architecture, files, limitations, backend
  requirements and test/build evidence: TASK_024_2_4_REPORT.md.
