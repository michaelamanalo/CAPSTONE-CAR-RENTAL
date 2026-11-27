# Batch05 — Notifications, offline handling and refinement
Date: November27–28,2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START. Scope: mobile/g_fleet_mobile/ only.
Status: COMPLETE — Tasks020–022 implementation, automated checks and Android debug compilation passed. Physical/device/live checks remain pending.

## Task checkpoints
| Task | Implemented functionality | Verified gate |
| --- | --- | --- |
|020|Visit-owned Notification Center, unread bell, read filters/actions, deterministic fixtures, validated booking/chat links and exact saved SOS snapshots|22 focused,255 full; analysis clean; scoped review approved|
|021|Foreground interface detection, honest availability/retry, local message/SOS timeouts, keyboard-safe indicator|19 focused and51 affected passed;274 full; analysis clean; review approved|
|022|Verified-problem refinement and integration matrix|24 focused passed;288 full; analysis clean; review approved|

Phase0 independently passed all233 tests and analysis. Prior completed work was
preserved. No AGENTS.md found. Task021 resumed after a usage-limit interruption;
BATCH_05_PROGRESS.md records the exact recovery history. Counts above describe
sequential task checkpoints, not separate test sets to add together.

## Architecture and compatibility
Notifications use feature-local domain/repository/controller/presentation owned
by the existing Home visit. Local-action IDs deduplicate examples; seeded read
state/provenance is separate. Reset/Clear preserves unrelated manual examples.
Backend identities have an honest unavailable state. Links recheck owner and
record existence; SOS snapshots preserve newer drafts and guard repeated Close.
The debug-gated DEMO indicator is retained on Notification Center.

Connectivity is an app-owned injectable interface observer with a foreground-only
subscription, bounded deduplicated checks and stale-result guards. It does not
probe websites. Interface availability does not establish internet, Supabase or
Maps availability. An indicator yields space while editing with the keyboard;
its observation and state remain active until normal lifecycle cancellation.
No reconnect handler starts auth, GPS, message sending, booking/SOS submission
or synchronization. Local browsing/pricing/records and drafts remain available.
Existing anonymous identity recovery/history-marker rules are preserved.

connectivity_plus7.3.1 is the compatible pinned addition.7.3.2 required a dbus
version incompatible with existing Geolocator; no location stack upgrade was made.
Generated platform registrants/lockfile changes follow that dependency.

## Important files and detailed evidence
Task020: features/notifications/, Home/dashboard/development fixture integration,
three notification test files, TASK_020_REPORT.md and notification design.
Task021: core/connectivity/, service_availability_notice.dart, app integration,
message/SOS bounds and service presentation, three offline/connectivity test files.
See TASK_021_REPORT.md and docs/OFFLINE_AND_CONNECTIVITY_DESIGN.md for its actual
final gate. Task022 file inventory and verified corrections are recorded below and in TASK_022_REPORT.md.

Required designs: docs/NOTIFICATION_INTEGRATION_DESIGN.md,
docs/OFFLINE_AND_CONNECTIVITY_DESIGN.md, docs/MOBILE_INTEGRATION_READINESS.md.
Final verification/build/review results are recorded below from actual checks.

## Remaining production requirements and limitations
No Supabase connection, SQL/schema/configuration or live record operation was
performed. Production needs approved schema/API/RLS, anonymous-customer ownership,
server-authoritative availability/pricing/status/IDs/timestamps, idempotency,
Realtime authorization/history/read reconciliation, retention and staff response
procedures. No existing notification table or staff availability is assumed.
Maps still needs approved SDK/provider selection, restricted package/signing keys,
cloud/billing authorization, attribution/quotas, search/routing APIs and a separate
turn-by-turn approach. GPS alone does not provide maps or driving navigation.
No push, outbound queue, persistent booking/location history, background tracking,
customer fleet monitoring, hybrid tracking or online payments were introduced.
Physical Android, TalkBack, actual GPS, profile/release and live services remain
unverified. Automated tests and APK compilation cannot establish those results.

## Combined Android owner checklist — pending
Use flutter devices then flutter run -d <device-id> from this Flutter directory.
Keep default local configuration; do not resume Supabase or enable live services.
1. Startup and Continue without mandatory email/password; no startup GPS prompt.
2. Browse vehicles, search/clear and combine category filters.
3. Complete form, Review/Edit and duplicate-safe local confirmation.
4. Check My Bookings/Details, stored estimates and schedule-only countdown.
5. Chat local saving, failure/retry, original text and unsent draft retention.
6. Debug Load/Reset/Clear: seeded data changes, unrelated manual data remains.
7. SOS category/description, Review/Cancel, local save and exact saved snapshot.
8. Explicit GPS: precise/approximate/deny/permanent deny/settings/timeout.
9. Navigation illustration/input/route limitation and SOS return state.
10. Notification bell opens Center; Back retains Home/tabs.
11. Unread counts, All/Unread, per-record and bulk mark-read.
12. Follow notification links to the correct local booking/chat/SOS snapshot.
13. Clear associated records; links must explain missing/unavailable safely.
14. Check offline/unknown indicator and honest local/service distinctions.
15. Disconnect Wi-Fi and mobile data: local flows remain usable.
16. Restore interfaces; do not infer backend availability.
17. Preserve same-owner auth/records/drafts; new owners must be isolated.
18. Verify restoration causes no automatic outbound/auth/GPS operation.
19. Repeat in system light and dark modes.
20. Repeat with enlarged text; statuses and actions remain readable.
21. Repeat on a narrow Android viewport; scroll to every action.
22. Open keyboard in forms/chat/SOS/navigation; banner yields space and returns.
23. Test app-bar/Android Back and rapid repeated navigation actions.
24. Background/resume/settings: foreground observers stop/recheck safely; GPS
    never automatically restarts and stale private results must not appear.
25. Separately verify profile/release hides demo/seed controls if those builds
    are run; no such build-mode validation is claimed here.
26. Verify no actual messages/alerts/coordinates/records are transmitted, no
    push is enabled and no background tracking/notification appears.
Record device/Android/build/theme/text scale and any failed step. Automated fake
sources cover many logic paths; actual permission and accessibility behavior
requires this owner device work. Next step after final batch verification is
owner review/device checks, followed only by separately authorized integration.
No Task023, commits, pushes, merges or branch switches are authorized.





## Verified refinement and usability corrections
Task022 reproduced duplicate routes before adding current-route guards on eight
entry paths. Landing created two Homes; the fix prevents overlapping visits and
retains booking/demo state. Legitimate Notification→Home-delegated links remain.
Async auth/SOS/chat statuses gained relevant announcements/loading labels;
raw GPS/local SOS enum headings now use readable copy. Four Developer Tools
menus measured48px clamping against192px needed at320px/2x; variable-height items
and nondense fields fix the clipping without reducing text scale or changing theme.
Unused cupertino_icons was removed after verified absence of source/test consumers.
No performance improvement or formal accessibility compliance is claimed.
Task021's new banner caused a real30px narrow/enlarged-text chat keyboard overflow;
it now yields editing space and returns afterward without stopping observation.
Two GPS/message semantic-copy errors and mixed timeout notice placement were also
reproduced and corrected. Old test gestures were updated to reach actual visible
controls and page scrollables; behavioral/hit-test assertions were retained.

## Final verification
| Check | Actual result |
| --- | --- |
| Fresh baseline |233 tests; analysis clean|
| Task020 gate |255 tests;22 focused; clean analysis|
| Task021 corrected gate |274 tests;19 new/51 affected; clean analysis|
| Task022 and combined final regression |288 tests passed,exit0,1m52s|
| Task022 focused |24 passed (14new+10notificationintegration)|
| Final flutter pub get |Passed;11 newer versions outside constraints; no upgrades attempted|
| Final dart format lib test |110 files,0 changed|
| Final flutter analyze |No issues found,exit0|
| git diff --check |Passed,exit0; Windows LF/CRLF notices only|
| Consolidated source/dependency/security review |Approved; no actionable findings|
| Android debug assembleDebug |BUILD SUCCESSFUL,exit0,1m30s|

The288 total is233 prior +22 notification +19 offline/connectivity +14 refinement.
The frozen Task022 full suite is the combined final regression gate; final pub get
kept locked versions and final formatting made no source changes. Initial Task021
267pass/7fail is historical; corrected274 and combined288 both passed. RED evidence,
corrections and actual task results are in the individual reports/checkpoints.

Additional refinement files: landing/login/Home/vehicle-details/booking-card and
booking-details entry guards; shared availability/auth/emergency/chat semantics;
location labels/development dropdowns; frontend_refinement_test.dart; readiness
matrix and TASK_022_REPORT.md. All important file lists are in the three reports.
No auth identity-history or backend adapter mechanism was rewritten.


## Android artifact, scope and final handoff
Android debug assembleDebug passed (exit0,1m30s,273 actionable tasks) using only
process-local Android Studio JBR and the prior Batch02 Kotlin-cache workaround:
`gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'`.
Artifact exists: build/app/outputs/flutter-apk/app-debug.apk. No APK was installed
or launched. Gradle/Kotlin-plugin/Java deprecation warnings remain documented
build-tool debt; no unrelated framework/toolchain/global setting migration occurred.

Merged manifest verified: existing INTERNET, coarse/fine location, new normal
ACCESS_NETWORK_STATE and AndroidX signature receiver permission. No
POST_NOTIFICATIONS, ACCESS_BACKGROUND_LOCATION or FOREGROUND_SERVICE permission.
The existing nonexported Geolocator bound service declares location type metadata;
this does not enable foreground tracking or notifications. GPS remains explicit
one-fix foreground acquisition; connectivity subscriptions stop in background.

Final consolidated review approved identity isolation/auth recovery, booking and
message retention, SOS safety, navigation/location privacy, notification ownership,
connectivity lifecycle, accessibility fixes, dependency scope and debug gates.
No accidental credentials or unauthorized transmission were found in the scoped
new paths; this is a source review, not a deployed security audit. No remaining
automated-test, analyzer or compilation failure is unresolved within this batch.
Pending physical/TalkBack/GPS/profile/release/live checks and production integration
prerequisites above remain real limitations; frontend completion is not production
readiness. The combined owner checklist and readiness matrix are the next step.

Root branch/status check: FLUTTER-FRESH-START, no changes outside the Flutter
scope. All uncommitted work preserved. No backend/web edits, SQL, Supabase access,
real records/accounts/messages/alerts, push, cloud billing, tracker API calls,
background/hybrid tracking, online payments, automatic outbound synchronization,
commits, pushes, merges, branch changes or Task023 development occurred.
