# UI redesign — automotive visual consistency
Date: November29,2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START. Scope: mobile/g_fleet_mobile/ only.
Status: COMPLETE — visual redesign,294 tests, analysis and Android debug compilation passed. Owner physical visual review remains pending.

## Implemented visual direction
Used the corrected automotive collage as primary reference. The earlier course-list
image was explicitly superseded. White light-mode canvases, dark navy surfaces,
racing-red primary actions, thin borders,6px corners, restrained shadows and
compact sans-serif typography replace the temporary blue Material styling.
The existing four mobile bottom destinations remain; no desktop sidebar, admin
controls or fleet map were copied. Selected navigation uses a light icon indicator,
red icon and accessible lighter-red label; inactive icons/labels are white on navy.

Entry/auth share SGT CAR RENTALS bold italic text with a smaller G-FLEET caption
and subtle curved-road corners. Decorative painting receives neither pointer
input nor semantics. The navy auth panel has charcoal fields, white text/labels,
clear focus and pale validation. Other forms retain clean light inputs in light
mode. System dark mode remains supported with neutral navy/charcoal surfaces.
Vehicle placeholders remain the existing Material illustration, with consistent
neutral presentation; vehicle names, categories, sample rates and actions remain.

## Palette and accessible variants
| Role | Color |
| --- | --- |
|Primary navy / secondary navy|#0D1720 / #111827|
|Primary action red / red on dark|#E51C0D / #FF786B|
|Light canvas / secondary surface|#FFFFFF / #F5F6F7|
|Light text / supporting slate|#111827 / #526174|
|Decorative border / stronger light input outline|#D1D5DB / #64748B|
|Auth field / supporting dark text|#25313D / #CBD5E1|
|Dark validation|#FFB4AB|

The reference red on white is4.66:1; on navy it is only3.88:1, so dark labels,
card links and calendar-today text use the lighter red. Supporting slate is deeper
on pale surfaces for readability. Auth white/charcoal contrast13.25:1, supporting
text8.92:1 and error text7.80:1 were checked. New tests cover key enabled text and
icon pairs, input outlines and minimum48px button targets; buttons retain52px
minimum height. Text scaling is not disabled. This is not formal accessibility
certification or a physical TalkBack test.

## Important files
Modified:
- lib/app/theme/app_theme.dart — centralized theme/components/tokens.
- lib/features/home/presentation/landing_screen.dart — entry composition only.
- lib/features/auth/presentation/widgets/auth_layout.dart — shared brand/panel/fields.
- lib/features/home/presentation/widgets/vehicle_dashboard.dart and vehicle_card.dart.
- lib/features/vehicles/presentation/vehicle_details_screen.dart and widgets/vehicle_summary.dart.
- lib/features/bookings/presentation/widgets/booking_card.dart.
- lib/features/messages/presentation/chat_screen.dart — bubble radius/readable dark link.
- lib/features/navigation/presentation/widgets/illustrative_map.dart — visual border/radius only.
Created:
- lib/core/widgets/automotive_entry.dart — text brand/decorative road painting.
- test/ui_redesign_test.dart —6 contrast, touch-target and rendered layout proofs.
- UI_REDESIGN_PROGRESS.md, this report and docs/superpowers/plans/2026-11-29-ui-redesign.md.

Global theme coverage includes app bars, cards, buttons, input controls, dialogs,
lists, chips/menus, progress and status/empty/error states across booking/review/
success/details, messaging, Profile/tools, SOS, Navigation and Notification Center.
Representative PNGs were visually inspected; this is not a claim that every device
or every transient screen was manually exercised.

## Verification
| Check | Actual result |
| --- | --- |
|Fresh baseline|Analysis clean; all288 existing tests passed|
|Focused startup/auth/Home/Details and theme checks|51/51 passed|
|Final auth/capture checks|28/28 passed|
|New UI proof, real-font and default-font runs|6/6 passed each|
|Final flutter pub get|Passed; dependencies unchanged;11 newer versions outside constraints|
|Final dart format lib test|112 files,0 changed|
|Final flutter analyze|No issues found,exit0|
|Complete regression|All294 passed,exit0,1m46s (288original+6new)|
|Android debug build|BUILD SUCCESSFUL,exit0,1m17s|
|Independent visual/semantic diff review|Approved; no remaining findings|

28 optional rendered PNGs under ignored .dart_tool/ui_redesign/ cover entry with
available/unknown connectivity, Home/search+keyboard, Details, Login/validation,
light/dark,390px and320px/2x text. Actual Roboto/MaterialIcons were loaded for
captures only, not added to app dependencies/assets. Original288 tests were not
edited. Contrast and floating-label issues found during review were corrected;
initial missing capture glyphs were a test-font harness issue, not an app bug.
Final auth inputs supersede earlier white-field/label-backing captures.

## Functionality and scope confirmation
Existing route guards/arguments, handlers, four tabs, validation/form keys,
controllers/state ownership, pricing, dataset, booking process, authentication,
demo/debug restrictions, messaging, notifications, GPS and security mechanisms
remain unchanged. Existing local/sample/unavailable warnings were retained.
No repository/domain/configuration/dependency/native/web/backend change or real
service operation was introduced. No feature was added/removed and no commit,
push, merge or branch switch occurred. The new shared code is presentation only.

## Visual limitations and manual checklist
No separate official logo, automotive font or licensed vehicle-photo assets exist
in the inspected repository. Text branding is not represented as an official logo
reproduction; icon placeholders were retained rather than attach incorrect car
photos to the sample models. Exact logo/font/photo fidelity remains dependent on
approved source assets. No external image/font fetching or invented logo was used.

Physical Android and TalkBack checks remain pending. From this directory run
flutter devices then flutter run -d <device-id>, using existing default local config.
1. Check white entry/road corners/SGT text, Login/Registration/Recovery dark panel,
   focus, typed text, password icons and validation at normal/enlarged text.
2. Browse/search/filter sample vehicles; check cards/prices/Details/Back, selected
   navy bottom navigation and keyboard dismissal. Four destinations must remain.
3. Complete the existing local booking form/Review/Edit/success/MyBookings/Details;
   inspect date/time pickers, stored estimates/countdown and all warning text.
4. Check Messages/chat/drafts/retry, Profile/Developer Tools dropdowns, Notification
   Center/read filters/links, SOS confirmation and Navigation unavailable states.
5. Verify compact DEMO and Profile-only identity/Exit Demo; verify guest preview.
6. Repeat light/dark, small Android display,2x text and keyboard-visible layouts;
   scroll to every action, inspect borders/contrast/clipping and TalkBack labels.
7. Confirm existing offline banner presentation, explicit GPS permission flow,
   app-bar/Android Back, background/resume and visit cleanup remain operational.
Do not enable live backend/Maps/transmission for this visual check. Device/profile/
release/GPS/live-service verification is not inferred from widget tests/builds.
Next step: owner visual review against the corrected reference and this checklist.


## Final build and handoff
Android debug compilation passed with the documented process-local Android Studio
JBR/Kotlin-cache workaround, without native/global configuration changes:
`gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'`.
273 actionable tasks;24 executed,249 up-to-date. APK:
build/app/outputs/flutter-apk/app-debug.apk. It was not installed/run on a device.
Existing Gradle/Kotlin deprecation warnings remain; no SDK/toolchain upgrade made.

Final full294 tests, analysis, formatting112/0 and git diff --check passed.
Focused run counts overlap; only the full294 is the complete suite count.
Independent final visual/semantic diff review approved. Root verified unchanged
existing test files, dependency/lock/native files, router/app ownership and core
service/controller files; all edits are the listed presentation code/new UI test
and task documentation inside the Flutter directory. No unresolved automated or
compilation failure remains. Physical visual/TalkBack/profile/release and live
service validation remain pending, rather than implied by these automated results.

Representative ignored review artifacts:
- .dart_tool/ui_redesign/light_390_entry.png
- .dart_tool/ui_redesign/light_390_home.png
- .dart_tool/ui_redesign/light_390_login_validation.png
- .dart_tool/ui_redesign/dark_390_home.png
- .dart_tool/ui_redesign/light_320_2x_home.png
These are rendered UI diagnostics, not new application assets. Regenerate via
ui_redesign_test.dart with UI_CAPTURES=true and UI_CAPTURE_FONT_DIR pointing to
the installed SDK font directory containing the Roboto/MaterialIcons files.
