# Task 016 — customer messaging UI

Status: COMPLETE. Implemented November 27, 2026. Focused57 and full176 tests passed; analysis, independent review and Android debug compile passed. No backend, database, schema, credentials, dependency changes, or commits were made for this task.

## Delivered behavior

- Replaced the Messages placeholder with a single SGT Car Rentals entry: empty state, latest ordered preview/timestamp, and local sample unread indicator.
- Added a Material3 chat with customer/fictional staff bubbles, timestamps, local saving/saved/failed labels, multiline draft, retry, reverse scroll history, and a persistent no-staff-delivery notice next to the composer. Valid original text is preserved; blank input is rejected. Failed drafts retry the same message ID rather than create duplicate sends.
- Added a feature-local message model, testable repository contract, memory-only repository and Home-owned controller. The typed named chat route shares the Home controller/draft and guards duplicate navigation. Back/tab changes retain the draft. Expired controller routes show unavailable safely.
- Connected Task015 seed revision/fixture DTOs. DeveloperTools offers the existing scenarios plus explicit incoming/fail-next actions. Staff examples require active authorized debug seeds. Reset/Clear remove seeded records (including incoming samples) and preserve manual messages/drafts. Async load/retry results cannot reinstate cleared or newer seed revisions.
- Real backend identities see unavailable and have no composer, including when a recoverable outage retains that owner. Local preview visits save only in memory. Token-free app owner comparison now handles local mock identity changes as well as backend owners. Same-owner refresh/outage preserves state; true owner changes dispose visits and clear private conversations/drafts. Invalid ownership also hides controller read data defensively.
- Chat retains the debug DEMO marker and demo exit clears private state. Existing Profile-only identity controls and AuthLayout accessibility behavior are preserved.
- Added `docs/MESSAGING_INTEGRATION_DESIGN.md` covering future authorized Supabase/Realtime/dashboard flow, ownership/RLS coordination, server ordering, subscriptions/reconnection, deduplication, pagination, read receipts, abuse prevention, privacy and retention. No executable SQL or production schema was invented.

## Verification

Initial chat widget test failed on the missing shop conversation, then passed after integration. Expanded widget tests exposed an expired-controller listener assertion; the named route now rejects disposed controllers and the regression passes.

Latest combined focused command:

```text
flutter test --no-pub test/messaging_controller_test.dart test/messaging_test.dart test/home_screen_test.dart test/customer_auth_navigation_test.dart test/development_seed_test.dart test/customer_profile_test.dart test/demo_customer_test.dart
```

**All57 tests passed**, including9 controller tests and8 messaging widget tests. Coverage includes whitespace/original content, rapid Send/retry callbacks, pending load/save disposal, newer seed revision protection, stable time ties/order/preview, unread/chat reading, explicit debug fixtures, failure/retry, draft/navigation retention, demo exit, owner isolation and retained-owner outage, unavailable/expired routes, and320px/2x text with keyboard/long history in both themes. Input, save button, and persistent local-only notice are explicitly hit-tested in the keyboard layouts.

`git diff --check` passed (only existing Git LF/CRLF conversion warnings). First `flutter analyze --no-pub` reported two missing-brace info lints in the new selector/retry branches; braces were corrected without behavior changes. Final `flutter analyze --no-pub` passed with **No issues found**.

## Scope and remaining release gate

The local repository has no network client or transport and does not send to staff. Profile/release builds disable seeded scenarios and debug simulations through existing `kDebugMode` guards. No real delivery/read receipts, fabricated staff availability, live backend calls, attachments, audio, group chats or notifications were added.

The final full regression, independent review, Android debug build, batch report and README finalization passed as recorded below. Physical Android keyboard/TalkBack/manual network testing has not been performed by this implementer. Do not infer those checks from passing Flutter widget tests. Task017+ remains outside this implementation.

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

