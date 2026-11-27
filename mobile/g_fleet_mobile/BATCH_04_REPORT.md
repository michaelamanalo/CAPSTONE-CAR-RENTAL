# Batch 04 — Emergency assistance, navigation and phone GPS
Date: November 27, 2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/
Status: COMPLETE — implementation, automated checks and Android debug build passed;
physical Android/GPS verification pending.

## Recovery and baseline
Batch03 was completed under the owner's resume instruction. Final176 tests,
clean analysis, pubget/format/diff and scoped review passed. Android debug APK
compilation passed with process-local JBR/non-incremental Gradle workaround.
A separate fresh Batch04 baseline then passed all176 with clean analysis.
The earlier prerequisite stop is historical.

## Sequential task status
- Task017 COMPLETE, full193 and clean analysis.
- Task018 COMPLETE, full207 and clean analysis.
- Task019 COMPLETE, full233, clean analysis and Android debug build.

Task017 established one shared location contract for SOS/navigation. Actual
foreground GPS is supplied by019. No actual emergency transmission, maps API,
backend access or vehicle tracking is authorized. Final results and inventory
are recorded below and in the individual task reports.

## External and device verification
Supabase remains paused. Google Maps API configuration and routes are unavailable.
Physical Android/GPS and profile/release verification remain owner testing steps.
No commits, pushes, merges or branch switches.

## Combined Android owner checklist — pending
Use flutter devices, then flutter run -d <device-id> from mobile/g_fleet_mobile.
Record the device/build, Android version, theme/text scale and failed steps.
Use default local authentication configuration while Supabase remains paused.

### Existing workflows
1. Startup must show honest preview/auth availability without requesting location.
2. Continue without email/password and browse/search/filter sample vehicles.
3. Complete the single-shop form, validation, Review/Edit and duplicate-safe save.
4. Check My Bookings, Details, stored quote, countdown and physical-shop notices.
5. Send local Messages, test unread fictional samples and failure/retry.
6. Profile seed Load/Reset/Clear must preserve manual records and show debug state.

### Emergency assistance
7. Open SOS from Home and Booking Details. General assistance needs no booking.
8. Choose each provisional category and edit an optional description.
9. Review the confirmation summary, Cancel, reopen and Save locally.
10. Verify local/prototype labels and that staff/emergency services were not contacted.
11. Rapid Save and Retry must produce one local request reference.
12. Debug failed-save scenario retains incident details and can retry safely.
13. Test available, unavailable, inaccurate and fictional acknowledgment fixtures
    only after explicit activation. Clear removes seeded records/previews while
    preserving manually saved local examples.

### Navigation
14. Open navigation from Home and Booking Details, preserving the four main tabs.
15. Check the map is clearly illustrative and makes no geographic accuracy claim.
16. Enter and clear destination text. Empty input validates; arbitrary real
    addresses must report unavailable search rather than inventing coordinates.
17. Explicit debug scenarios may display fictional destination/route examples only.
18. Real maps/routes/turn-by-turn remain visibly unconfigured.
19. Open shared SOS from navigation without submitting automatically.
20. Back must retain destination and route preview state.

### Actual foreground phone location
21. Ordinary startup, browsing and bookings must not request location permission.
22. Use the explicit location action and read its rationale before permission.
23. Allow precise location and check coordinates, capture time and accuracy.
24. Choose Android approximate permission and check the UI handles reduced accuracy.
25. Deny permission and confirm the app remains usable without repeated auto-prompts.
26. Permanently deny permission, open app settings via the provided action,
    grant permission and explicitly retry.
27. Disable device location services and use the settings guidance to re-enable.
28. Test timeout/unavailable acquisition and confirm loading ends within its bound.
29. Preparing an emergency request may capture a fresh foreground location when
    permitted and attaches only the displayed local snapshot.
30. Emergency confirmation must remain possible without a location.
31. Background during acquisition and confirm it stops without continuous tracking.
32. Resume or return from Settings. No automatic acquisition should restart;
    next explicit action should recheck permission/services.

### Final regressions
33. Repeat in both system themes.
34. Enlarge Android text and verify wrapping and reachable actions.
35. Repeat on a small display with keyboard open.
36. Use Android Back and app-bar Back through SOS/navigation/chat.
37. In injected mock identity tests, changing owner must detach private location,
    incident data, messages and routes. Same-owner refresh preserves owned state.
38. Profile/release must hide debug fixtures and simulation controls.
39. Verify no live database operation or actual booking/payment occurs.
40. Verify no emergency alert, staff message, tracker or phone-location upload
    occurs. This batch authorizes local data and foreground device acquisition only.

Automated fake-location tests, Android compilation, physical GPS retrieval and
live-service verification are separate results. Device/GPS and profile/release
checks remain pending unless explicitly recorded below.



## Implementation inventory
Task017 creates features/emergency domain, local repository, controller and
scrollable confirmation screen, plus core/location contract/preview and emergency
integration design. Home, named routes, booking details/cards/list, Profile
seed tools and DevelopmentSeedController connect the visit-owned feature.
Task018 creates features/navigation models, repository contract/local provider,
controller, screen and replaceable symbolic map, navigation tests and integration
design. It extends the same entry graph and independent development scenarios.
Task019 adds the Geolocator adapter, shared permission/settings actions, fake
platform and Home-integration tests, PHONE_LOCATION_SERVICE.md and its report.
It updates Home injection, both screens' lifecycle handling, location preview,
Android coarse/fine permissions, pubspec/lock and generated desktop registrants.
No Google Maps SDK/key, background permission, foreground tracking notification,
backend/auth schema or web change was introduced. Geolocator14.1.2 resolves Android
5.2.1; other additions are its federated/transitive dependencies. No separate
location package or direct platform-interface test dependency remains.

## Existing-feature impact and limits
The original four tabs, BookingStore ownership, sample pricing, stored booking
quotes, frictionless local preview and debug demo gates remain. New Home/Booking
Details shortcuts are added without replacing navigation/session owners.
Messages and incident/route fixtures have independent revision counters, while
global Reset/Clear still replace only seeded data and preserve manual examples.
No real staff messaging, emergency response, maps, geocoding, route calculation,
turn-by-turn guidance, vehicle tracker acquisition or payment was enabled.
Local SOS snapshots and message/route state last only for the Home visit.
The two-minute freshness threshold and assistance categories are provisional.
Android provider behavior, accuracy, only-this-time grants, service cancellation
and settings behavior still require physical device checks. No GPS accuracy or
staff response guarantee is made. No Task020 implementation was started.
Next recommended step: owner Android12 combined verification using the checklist
above, then review separately authorized live integration prerequisites.


## Final automated and compilation results
| Milestone/check | Actual result |
| --- | --- |
| Batch03 completion / fresh Batch04 baseline | All176 tests; analysis clean |
| Task017 gate | All193 full tests; focused17; analysis clean |
| Task018 gate | All207 full tests; focused14; analysis clean |
| Task019 / final complete regression | All233 tests passed, exit0 |
| Final focused adapter / Navigation+UI |18 /22 passed |
| flutter pub get | Passed; Geolocator14.1.2 and required transitive additions |
| dart format lib test | Passed; final93 files,0 changed |
| flutter analyze, final --no-pub rerun | Passed: No issues found |
| Android debug assembleDebug | BUILD SUCCESSFUL, exit0,2m34s |
| Merged manifest | No background or foreground-service permission |
| Independent source review | No remaining actionable findings |

Final test breakdown:176 Batch03 +17 emergency +14 navigation +26 location =233.
The first final regression was232pass/1fail on an old off-screen lazy Navigation
finder after new permission guidance. It now scrolls to controls with real bounded
gestures, retaining behavior assertions; focused22 and complete233 passed afterward.
Initial two test-only analyzer info lints were fixed; no diagnostics were suppressed.
The synchronous native stream test reproduced absent cleanup before its correction.
All verification used fakes for location and no real GPS hardware or live service.

Build command from android/, with process-local Android Studio JBR:
`gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'`.
This reuses the documented Batch02 cross-drive Kotlin-cache workaround. No global
system or Gradle setting changed. APK: build/app/outputs/flutter-apk/app-debug.apk.
Gradle/Kotlin plugin and Java8/deprecated API warnings remain build-tool debt;
the build passed and no unrelated toolchain migration was attempted. Ten newer
Dart packages are outside constraints; no unrelated upgrades were made.

Merged debug manifest includes INTERNET, coarse/fine location and AndroidX's
signature-protected dynamic-receiver permission. Geolocator's nonexported bound
service has location type metadata; no foreground service mode/notification is
configured and no foreground-service/background permission is present.

Detailed reports: TASK_017_REPORT.md, TASK_018_REPORT.md, TASK_019_REPORT.md.
Integration designs: docs/EMERGENCY_RESPONSE_INTEGRATION_DESIGN.md,
docs/MOBILE_NAVIGATION_INTEGRATION_DESIGN.md, docs/PHONE_LOCATION_SERVICE.md.
All code/task documents stay under mobile/g_fleet_mobile/. Existing uncommitted
work is preserved. No actual message/emergency transmission, Supabase access,
Google Cloud configuration, live tracker request, online payment, web/backend
edit, commit, push, merge, branch switch or Task020 development occurred.

Final git diff --check passed (exit0; LF-to-CRLF notices only). Root branch/status
verification confirmed FLUTTER-FRESH-START and no changes outside the Flutter
scope. Final narrow review also approved the lazy-control test correction with
all behavior assertions retained and no hit-test/diagnostic suppressions.
The FINAL VERIFIED CHECKPOINT in BATCH_04_PROGRESS.md is the resume authority.
