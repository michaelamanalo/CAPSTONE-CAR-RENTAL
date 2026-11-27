# Task020 report - Customer Notification Center (COMPLETE)

Implemented within mobile/g_fleet_mobile on FLUTTER-FRESH-START. Baseline before
implementation: flutter analyze --no-pub clean; flutter test --no-pub all233 pass.

## Result

Home's dashboard welcome row has a notification bell and unread badge. The
existing four tabs, app bar SOS/Navigation/DEMO controls and Back stack remain.
The dedicated scrollable center offers All/Unread, category and timestamps,
read distinction, per-item and bulk mark-read, empty/loading/history retry and
honest backend-unavailable states. Notices explicitly distinguish local visit
actions from fictional development examples; no staff confirmations are invented.

Feature-first notifications domain, repository/memory implementation, fixtures,
controller and presentation are separate. One Home visit owns the controller,
uses existing auth/visit gates and disposes private data with the visit. Same-owner
auth refresh retains state; owner changes use the existing app navigation epoch.
History loads are single-flight, bounded to15seconds and ignore late inactive-owner,
foreign-owner and seeded replay results. No new auth controller or dependency.

Successful manual mock bookings, saved local assistance examples and explicitly
simulated fictional incoming messages create stable-ID notices once. No notice is
created for failed saves, normal outgoing chat, staff approvals or payments.

Links revalidate the owned current notification, active visit and associated
record existence. Bookings reuse Booking Details and messages reuse shop Chat.
SOS notices resolve the exact saved request into a scrollable read-only snapshot;
a later draft is preserved. Missing/cleared references show an explanation.
Single-flight open guards and a one-shot/current-dialog Close guard preserve the
stack under repeated callbacks.

DevelopmentSeedController now has an independent notification revision and debug
scenario selector. Explicit load is required. Empty, multiple unread, mixed,
long text, booking, message, fictional acknowledgment and missing record scenarios
are deterministic and fictional. Loading twice deduplicates; Reset/Clear replace
only seeded notifications and preserve manual action notices. Existing booking,
message, navigation and emergency fixture behavior remains intact. Emergency
acknowledgment links require the matching existing emergency fixture to be loaded;
otherwise the missing-record state is honest.

## Verification

- 22 new focused tests passed: controller8, center4, integration10 (exit0).
- Final flutter analyze --no-pub: no issues found (exit0).
- Final frozen-source flutter test --no-pub: all255 passed in1m43s, exit0; log .dart_tool/task020_final_tests.log. Root prior full gate also255 passed before the final DEMO correction.
- Format:13 touched Dart files formatted; no diagnostic suppression.

Coverage includes owner isolation, real backend unavailable even after network
failure, same-owner refresh/new owner/new visit, timeout/retry, stale/foreign/seeded
history, actual mock booking and SOS events, opted message simulation, duplicate
opens and Close, exact saved SOS A while draft B remains untouched, missing/cleared
links, fixture reset/clear/dedup, filtering/read actions, Android Back, four tabs,
320px/2x long text and both Material themes. Home and Notification Center retain the debug-only DEMO indicator; guests do not. Home DEMO/SOS/Navigation/bell and exact
SOS snapshot Close remain reachable at320px/2x in light/dark.

Review findings were reproduced with failing regression tests and corrected:
generic SOS navigation displayed a newer draft instead of saved request A;
repeated queued Close callbacks could also pop the center. The final focused run
passed without hit-test warnings. A final DEMO forwarding regression was also reproduced in both themes and corrected with the existing debug-only display pattern. Root final scoped source review approved with no remaining findings. Initial style-only analyzer findings were fixed.

## Limits and handoff

Physical Android/accessibility-service testing remains pending. No Supabase,
backend/web changes, SQL, live messages, push notification delivery, background
services, Android permission changes or online payment were introduced. No commit,
branch switch or global configuration changes. No Task021/022 implementation here.
Future server/history/Realtime/read synchronization/push/privacy/deep-link design
is recorded in docs/NOTIFICATION_INTEGRATION_DESIGN.md.



Final Batch05 handoff: combined full288 tests passed; final pub get/format110/0,
analysis and diff checks passed. Android debug APK compilation passed1m30s with
the documented process-local workaround. Merged manifest/privacy checks passed;
no physical device, GPS, TalkBack, profile/release or live service result is claimed.
See BATCH_05_REPORT.md for artifact, full owner checklist and remaining dependencies.
