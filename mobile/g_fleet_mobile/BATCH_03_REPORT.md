# Batch 03 — development fixtures and local messaging
Date: November 27, 2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/

Status: Tasks 015 and 016 COMPLETE — implementation and automated verification passed.

## Verified baseline and Task 015 checkpoint
Baseline analysis passed and all 153 pre-existing tests passed.
Task015 focused seed/store/Profile/auth-navigation suite passed 28 tests.
Final seed-only suite passed six and analysis remained clean.
Independent review found no additional defect.

## Development fixtures
Debug Profile contains Developer Tools for explicit Load, Reset and Clear.
Load is idempotent. Reset replaces only seeded booking/message examples and
Clear removes seeded examples. Manually created mock bookings are preserved.
Home visit termination retains the existing behavior of clearing all visit data.
Backend-authenticated identities remain seed-ineligible during network errors.
Guards exist in both presentation and mutation APIs.

The public sample catalog remains available independently. Seeded bookings reuse
its sample vehicles, categories and rates, with DEV references separate from
manual MOCK references. Three schedules represent upcoming, within-schedule and
passed-return time conditions, all retaining Local mock status.
Tracker examples remain isolated data with no fleet-monitoring UI. Emergency
fixtures await an approved Task017 domain model and are deferred.

## Messaging
Home owns a MessagingController and in-memory repository for each visit. The
named /chat route shares its draft/history. Stable local IDs, local save/retry,
ordered previews and fictional sample unread states are implemented. Seeded
messages require active debug fixtures. Backend identities see unavailable.
Identity changes dispose private history and drafts, while same-owner refresh
retains them. The chat shows a persistent no-staff-delivery notice.

## Important files
Task015 adds lib/core/development/development_fixtures.dart,
development_seed_controller.dart and development_tools.dart. BookingStore now
separates fixture provenance and guards install/clear by active visit and
development permission. Home/Profile own and expose the gated controls.
test/development_seed_test.dart covers deterministic data, lifecycle,
manual preservation, store/UI gating and backend transient failures.
See TASK_015_REPORT.md for its complete contract and results.
Task016 adds lib/features/messages domain/local_message.dart,
data/messaging_repository.dart and presentation/messaging_controller.dart,
messages_screen.dart, chat_screen.dart. Home/app/router/development tools and
Profile integrate the feature. test/messaging_controller_test.dart and
test/messaging_test.dart add 17 tests. Existing Home and Vehicle Details copy
expectations now assert the actual conversation entry. Integration design is
saved at docs/MESSAGING_INTEGRATION_DESIGN.md.

## Scope and outstanding work
Live Supabase remains paused. No database, account creation, actual staff
messaging, web/backend edits, hardware location sharing or tracking requests.
No dependency change is planned for this batch. Existing auth markers,
restoration protections, pricing and local booking semantics are retained.
All required automated checks and Android debug compilation passed.
Physical Android and profile/release verification remain pending. No commits, pushes, merges or branch switches.

## Android owner checklist — pending execution

From mobile/g_fleet_mobile, run flutter devices and flutter run -d <device-id>.
Use the connected Android device ID. Start with default local configuration.

1. Confirm startup shows explicit local preview, Continue needs no credentials,
   and Development Login offers the existing credential-free demo path.
2. Browse/search/filter vehicles. Complete the single-shop booking form, validate
   dates/times, Review/Edit, estimate and duplicate-safe confirmation. Check the
   physical shop visit and no-online-payment notice.
3. Create one manual mock booking. In debug Profile, open Developer Tools and
   explicitly Load development sample data. Check the active indicator and three
   DEV booking references alongside the manual MOCK reference.
4. Load again and confirm no duplicates. View each seeded booking's Details,
   stored estimate and upcoming/current/passed schedule indicator. Status must
   remain Local mock without actual approval or return claims.
5. Reset then Clear. Only seeded examples should change/disappear. The manual
   mock booking remains. Leaving Home still clears all visit bookings.
6. Before seeding, open Messages and check its honest empty state and local-only
   notice. Open SGT Car Rentals, enter whitespace (send disabled), then save a
   multiline question. Confirm Saved locally and updated conversation preview.
7. Return with Android Back. Check Messages remains selected. Reopen, edit an
   unsent draft, switch tabs and reopen to check same-visit draft retention.
8. Load fictional message scenarios in Developer Tools. Exercise conversation,
   unread, empty, long conversation, long text and failed-save scenarios.
9. Simulate an incoming shop sample while chat is closed. Verify unread count and
   preview. Open chat and check sample sender labeling and unread clearing.
10. Trigger Fail next local message save, then try saving customer text. Confirm
    failure retains recoverable content and Retry saves one message/reference.
    Rapid Send/Retry taps must not duplicate the submitted record.
11. Create a manual local message, Reset/Clear fixtures and confirm it and any
    unsent draft remain while only fictional seeded examples change.
12. Scroll long history and long text. Check timestamp ordering, readable sender
    styles, reachable input and send control with keyboard open.
13. Repeat on small screens and enlarged text, in both themes. Check navigation,
    controls and the visible local-only/no-staff-delivery notice.
14. Enter debug demo, use Messages and Back, and Exit Demo from Profile. DEMO
    should follow the customer screen conventions, and re-entry should be empty.
15. Automated mocked identity tests cover owner transitions without contacting
    Supabase. If using an injected fake build, change local identity A to B
    during a draft and verify previous messages/draft/routes disappear.
    Same-owner refresh/network errors should preserve same-owner local data.
16. In an injected backend-identity test build, Developer Tools must be absent and
    messaging unavailable, including during a temporary auth network failure.
17. Background/resume the app and use Android Back. No duplicate Home/chat routes
    or disposed-controller errors should occur.
18. In profile/release, verify Developer Tools, seeded conversations and debug
    simulations are unavailable. These build modes require owner verification.
19. Verify that no message reaches real staff and no live booking/tracking action
    occurs. This prototype has no new messaging backend transport.
20. Record device, build mode, theme/text scale and any failed step. Test artifacts
    remain local; the paused Supabase project must not be resumed for this batch.

## Future integration dependencies

Coordinate verified messaging schema/API and RLS with the backend groupmate.
Production messaging requires server-authoritative conversation membership,
customer ownership, staff authorization, timestamps, idempotency, rate limits,
history pagination, Realtime subscription authorization/cleanup/reconnection,
privacy and retention. Anonymous users belong to the authenticated role and must
not inherit staff permissions. Read receipts require later approval and actual
backend evidence. No schema or SQL is assumed by this local implementation.

## Final verification
- flutter pub get passed, dependencies unchanged.
- dart format lib test passed, 75 files, 0 changed in final run.
- flutter analyze --no-pub passed with no issues.
- Focused Task016/regression suite passed all57.
- Full flutter test --no-pub passed all176 (153 baseline + 6 seed + 17 messaging).
- git diff --check passed, line-ending conversion advisories only.
- Final independent scoped review found no remaining actionable issues.
- Android debug assembleDebug passed with process-local Android Studio JBR and
  quoted -Pkotlin.incremental=false and -Pkotlin.compiler.execution.strategy=in-process.
  APK at build/app/outputs/flutter-apk/app-debug.apk. Device execution not performed.

The first full run passed175/failed1 on an obsolete Messages preview assertion.
It now asserts the actual shop entry and preserves the tab-state check. The
final176 suite passed. Initial analyzer brace lints were corrected.
No unresolved automated failures remain.
