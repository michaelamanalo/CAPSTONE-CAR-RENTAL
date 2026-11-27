# Task 019 — Phone GPS and permission integration

Date: November 27, 2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/ only

Status: COMPLETE — implementation, automated verification and Android debug
compilation passed. Physical Android GPS and live verification remain pending.

Implemented the shared Geolocator adapter with user-initiated, one-fix foreground
acquisition, 12-second acquisition bound, retained subscription cancellation,
permission/settings handling, approximate accuracy and timestamp preservation.
Home's injectable shared instance supports navigation and local SOS preparation.
No background collection, real map routes, location transmission or actual alert
submission is implemented. Fixture results remain explicitly fictional.

Added Geolocator 14.1.2 (resolved Android 5.2.1), its federated/transitive packages,
including platform interface 4.4.1 used through Geolocator's exports for tests.
Added only coarse/fine permissions. The installed plugin declares its bound
location service without background/foreground-service permissions; source was
inspected and foreground notification/background mode is not configured.
Flutter-generated desktop registrants changed as expected from package addition.

Initial `pub add` resolved packages but reported Windows symlink support missing.
Root restored workspace-local junction support and subsequently verified pub get.
No system Developer Mode setting was changed by this task.

Initial focused adapter proof: `flutter test --no-pub test/phone_location_service_test.dart`
passed **18 tests**. A pre-implementation services-disabled assertion was observed
failing against an unavailable stub, then passed after implementation. Tests use
fake GeolocatorPlatform; no actual platform acquisition or GPS hardware is used.
Coverage includes startup inactivity, service-disabled, permission denial and
permanent denial, once-per-visit prompting, settings/retry/grant, approximate fix
metadata, concurrency, native subscription cancellation, cancellation during
permission UI, obsolete preflight isolation, timeout, invalid/future positions,
stale capture preservation and provider errors.

A synchronous first-event regression was also reproduced (subscription cancellation
count remained zero) and fixed by cancelling the returned subscription after
listen when completion occurred synchronously. Direct background requests are
rejected before permission or acquisition; each async preflight boundary checks
the current foreground state as well as request identity.

See `docs/PHONE_LOCATION_SERVICE.md` for architecture, privacy limits, exact
permission policy, lifecycle behavior, future Maps integration and physical device
procedure. Physical Android GPS behavior remains unverified. Final UI/full-suite/
analyzer/build outcomes are recorded below.

## Shared UI and integration verification
All8 new Home/feature integration widget tests passed. The existing14 Navigation
tests also passed alongside them (22 combined). They verify no startup/browse
acquisition, explicit request and retry, reduced accuracy/coordinates, app/device
settings and settings failure, the exact SOS snapshot in confirmation/local save,
continuing without GPS, permission-dialog inactivity, real background cancellation,
no automatic resume acquisition, rejection of late route results, visit teardown
and 320x568/2x-text settings access in light/dark modes.
The first full regression passed232 and failed one legacy Navigation test whose
finder assumed a lazy off-screen Search control was already built after added
permission guidance. The test now reaches controls with bounded actual drag
motions; all state assertions remain. The focused22 then passed without ignoring
hit-test warnings. The corrected full suite passed all233 tests; final results follow below.

## Important files
Created:
- lib/core/location/geolocator_phone_location_service.dart
- lib/core/location/location_actions.dart
- test/phone_location_service_test.dart
- test/phone_location_integration_test.dart
- docs/PHONE_LOCATION_SERVICE.md
- TASK_019_REPORT.md
Modified:
- lib/core/location/location_preview.dart
- lib/features/home/presentation/home_screen.dart
- lib/features/navigation/presentation/navigation_screen.dart
- lib/features/emergency/presentation/emergency_screen.dart
- test/navigation_test.dart (scrolling to existing controls)
- android/app/src/main/AndroidManifest.xml
- pubspec.yaml and pubspec.lock
- macos/Flutter/GeneratedPluginRegistrant.swift
- windows/flutter/generated_plugin_registrant.cc and generated_plugins.cmake
- README.md, BATCH_04_PROGRESS.md, BATCH_04_REPORT.md and integration docs.

## Limits and existing-feature impact
Home still owns the original booking/demo/visit lifecycle. Only an optional
location-service constructor injection and its default real adapter were added;
no auth mechanism was rewritten. The four tabs, local-only booking/message/SOS
semantics, independent debug scenarios and ownership boundaries remain.
The Geolocator stream stops after one reading; this is not continuous navigation.
Twelve seconds bounds acquisition; controllers bound the complete interaction
at15seconds. Android's permission dialog may remain until the user responds,
but its late result cannot restart cancelled acquisition. Denial prompts at most
once per service/Home visit, with explicit Settings/retry thereafter.
The two-minute freshness threshold is provisional. Capture timestamps are never
restamped; previously obtained/stale snapshots are labeled. Precise permission
and an accuracy estimate do not guarantee GPS accuracy. Provider internals may
use fused/GPS/network inputs per Android settings; the app has no coordinate
upload or external emergency/message/map/tracker request.
Physical Android GPS, profile/release and live services have not been verified.
Real map/geocoding/routing and staff response remain unavailable. No database,
backend or web files were modified, and no Task020 work was started.

## Android12 manual verification (pending)
Run flutter devices, then flutter run -d <device-id> from this directory using
default local auth configuration. The full combined checklist is in
BATCH_04_REPORT.md, and adapter-specific steps are in PHONE_LOCATION_SERVICE.md.
1. Startup/browse/bookings must not prompt. Open Navigation, read the rationale,
   request location explicitly, and test precise/approximate grants and timestamp.
2. Deny, permanently deny, revoke and only-this-time grant; verify no prompt loop,
   settings navigation/failure guidance and explicit retry after returning.
3. Disable device services; test settings/retry. Test indoors/poor signal timeout.
4. During acquisition use Back, background/resume and Home exit/identity change.
   Verify sensor/privacy indicator stops and late results do not reappear.
5. Review SOS with/without a fix; confirm exact accuracy/time, Cancel and local
   Save/retry. No staff/emergency delivery may be claimed or performed.
6. Repeat enlarged text, small display, light/dark and existing messaging/booking/
   demo/fixture regressions. No persistent notification/tracking should appear.
Next recommended development step: owner physical Android verification and review
of these reports before any separately authorized service integration.


## Final verification results
| Check | Actual result |
| --- | --- |
| flutter pub get | Passed; ten newer packages outside constraints, no upgrades attempted |
| dart format lib test | Passed; final93 files,0 changed |
| flutter analyze | Passed: No issues found |
| Final flutter analyze --no-pub | Passed after test-scrolling correction: No issues found |
| Adapter fake-platform focused suite | All18 passed |
| Navigation + new UI focused suite | All22 passed (14 existing +8 new) |
| Complete flutter test --no-pub --reporter expanded | All233 passed |
| Android Gradle assembleDebug | BUILD SUCCESSFUL, exit0,2m34s |
| Merged debug manifest inspection | Coarse/fine; no background or foreground-service permissions |
| Independent source review | Approved; no remaining actionable findings |

The233 total is176 Batch03 regressions +17 emergency +14 navigation +26 location.
The complete suite includes all existing authentication/booking/demo/Profile
regressions. No unresolved Task019 analysis, automated-test or compilation failure
remains. Final git diff --check and scope checks are recorded in BATCH_04_REPORT.md.

Android build used process-local JAVA_HOME pointing at Android Studio's JBR and:
`gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'`.
These are the documented Batch02 workaround properties, with no global Gradle/JDK
setting changes. Artifact: build/app/outputs/flutter-apk/app-debug.apk. No APK was
installed or launched on a device. Gradle/Kotlin-plugin and Java8/deprecated API
warnings were emitted; no unrelated build migration was attempted.

Merged permissions are INTERNET (pre-existing), ACCESS_COARSE_LOCATION,
ACCESS_FINE_LOCATION and AndroidX's signature-protected dynamic-receiver permission.
The nonexported Geolocator bound service declares foregroundServiceType=location,
but no foreground notification config/mode or foreground-service permission is
used. This declaration alone is not a running foreground service or tracking.
No physical GPS, background privacy-indicator observation, profile/release or live
service test is claimed. Next step is the owner checklist above, then review.
No commits, pushes, merges, branch switches, backend/web edits or Task020 work.
