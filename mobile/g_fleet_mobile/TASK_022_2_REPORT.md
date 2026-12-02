# Task022.2 - customer navigation and rounded presentation

Started November 29; finalized December 2, 2026 (Asia/Manila). Scope: mobile/g_fleet_mobile only.
Branch: FLUTTER-FRESH-START. Prior uncommitted automotive redesign preserved.
Status: COMPLETE — all300 tests, analysis, formatting, diff checks and Android debug compilation passed. Physical review pending.

## Customer shell
- Main Home/Bookings/Messages/Profile share Profile on the left, centered G-FLEET, compact DEMO when applicable, and Notifications on the right with the same visit-owned unread badge.
- Bottom destinations, in order: Home, Bookings, Messages, Map, SOS. No bottom Profile, top Map/SOS, or dashboard bell.
- Profile reuses the mounted IndexedStack child at internal index3. Its top icon toggles back to the previously selected main tab; choosing Home/Bookings/Messages also leaves Profile. Profile Bookings shortcut selects existing Bookings.
- Map/SOS push the existing NavigationScreen/EmergencyScreen and preserve the underlying main/Profile state and previous bottom selection. Existing route Back returns there. Merely opening either screen requests no GPS and submits nothing.
- Queued same/cross Map/SOS callbacks cannot stack secondary routes. Notifications reuse the existing center/controller and preserve main state on return.
- Main app-bar leading Back was replaced by the requested Profile control. Android/system Back still leaves the main visit and clears identity/records as before, including from Profile. Secondary screens retain visible Back. Existing Exit Demo handler/cleanup is unchanged.

## Visual refinement
Central role tokens: cards16px, inputs14px, buttons12px, dialogs/date pickers/bottom sheets20px; chips and selected navigation indicators use StadiumBorder. Compatibility controlRadius aliases buttonRadius. Existing auth-local inputs, panel, map, chat bubbles and shared vehicle placeholders now use their corresponding roles. Navy/red/white light/dark palette retained.

Five navigation slots remain at least48px wide/high. At320px and2x text, labels render at24px rather than Flutter NavigationBar's built-in1.3x cap. Label heights are measured using actual font metrics; padding reserves equal label rows to align icons. Long labels have2px horizontal inset and wrap; font size/scaling is retained. G-FLEET/DEMO explicitly use requested text scaling with adaptive toolbar height.

## Task-specific files
Presentation changes (in addition to the preserved earlier redesign):
- lib/features/home/presentation/home_screen.dart
- lib/app/theme/app_theme.dart
- lib/features/home/presentation/widgets/vehicle_dashboard.dart
- lib/features/auth/presentation/widgets/auth_layout.dart
- lib/features/messages/presentation/chat_screen.dart
- lib/features/navigation/presentation/widgets/illustrative_map.dart
- lib/features/vehicles/presentation/vehicle_details_screen.dart
- lib/features/vehicles/presentation/widgets/vehicle_summary.dart

Added test/customer_shell_test.dart (6 tests). Updated shared chooseTab/Profile entry points, obsolete four-destination counts and main-shell Back gestures in home_screen_test, demo_customer_test, customer_profile_test, notification_center_test, notification_integration_test, booking_details_test, booking_review_test, development_seed_test, my_bookings_test and widget_test. Original functional assertions remain. Secondary Back tests remain. Existing ui_redesign_test.dart still has6 tests; its optional font loader is reusable and captures now include Profile.

## Verification and evidence
- Fresh baseline: flutter analyze clean; all294 tests passed.
- TDD: new shell tests failed against the old four destinations/missing top Profile before implementation.
- Focused final real-font run:23/23 passed (new shell6 + earlier redesign6 + demo7 + offline4).
- Final flutter analyze: no issues found, exit0.
- December2 final full suite: all300 passed,exit0,1m27s (288 original functional +6 prior UI +6 new shell).
- git diff --check: passed, exit0.

The new tests cover ordered destinations, left/center/right shell geometry, all-main notification access and unread/read state, Profile previous-tab toggle, Map/SOS Back and no automatic GPS/submission, queued cross-route callbacks, theme role shapes, and320px/2x light/dark keyboard layouts. RenderParagraph glyph boxes must stay inside their destination, avoid every other label/icon, retain24px rendered text, and align icon centers. This is stronger than checking only Flutter overflow exceptions.

Diagnostic PNGs refreshed with installed SDK Roboto/MaterialIcons, without adding fonts/assets/dependencies:
.dart_tool/ui_redesign/{light,dark}_{390,320_2x}_{home,profile}.png
The harness also refreshes the existing entry/auth/details/keyboard artifacts, now32 captures total. Captures are ignored review artifacts. Actual-font command:
flutter test test/customer_shell_test.dart test/ui_redesign_test.dart test/demo_customer_test.dart test/offline_integration_test.dart --dart-define=UI_CAPTURES=true --dart-define=UI_CAPTURE_FONT_DIR=D:/Codestuuf/flutter/bin/cache/artifacts/material_fonts

Intermediate checks caught and corrected default-theme null label styling, inherited font metric mismatch, clipped enlarged labels, inconsistent icon alignment, and obsolete Profile/Back test entry points. December2 resumed verification passed all300 tests; final results below supersede intermediate failures.

No authentication, store, repository, service, business logic, backend, web, dependency, native configuration or branch change; no commit/push/merge. Optional debug APK build result is recorded below. Device/TalkBack review remains outside these automated checks.


## December2 resumed verification
Current frozen files: dart format lib test passed113 files/0changed; flutter analyze passed with no issues; flutter test --no-pub passed all300 tests in1m27s; git diff --check passed. Fresh default-font shell6/6 also passed. Existing functional assertions remain; main-shell exit gestures now simulate Android Back because the requested Profile control replaces main leading Back. Secondary visible Back tests remain.

Owner check (pending): inspect all five destinations at normal/2x text, toggle Profile and return to the prior tab, read/clear notifications from each main view, open Map/SOS then Back without submitting, and verify Exit Demo/system Back clear the visit. Confirm rounded fields/cards/dialogs and both themes on the phone. No physical/TalkBack/GPS/profile/release or live-service validation was performed for this task.


Android debug assembleDebug passed December2,exit0,1m6s, using process-local Android Studio JBR and the documented quoted Kotlin incremental=false/compiler.execution.strategy=in-process properties. No global or project build settings changed. Artifact: build/app/outputs/flutter-apk/app-debug.apk; not installed/launched by the agent. Existing Gradle/Kotlin deprecation warnings remain. To run this built artifact from the Flutter directory: flutter run -d 35a01127 --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk.

Final source/visual review found no remaining issues after enlarged-label measurements and theme fallback correction. Fresh required checks pass; previous298/300 logs are superseded. Uncommitted prior redesign remains preserved; no backend, database, dependency, authentication, pricing, repository, GPS/service, branch or commit changes. The mounted Profile/navigation presentation wiring is the only state-selection adaptation.
