# SOS and OpenStreetMap implementation report

Date: December 2, 2026 (Asia/Manila). Branch: FLUTTER-FRESH-START.
Status: COMPLETE — implementation,310 tests, analysis and Android debug compilation passed; physical/live verification pending.
Scope: mobile/g_fleet_mobile only. No commits, pushes, branch switches, backend,
web, paid Google Maps, tracker hardware or dispatch integration.

## Completed changes

SOS now begins with an emergency-assistance heading, prototype warning and a
large red SOS button. Its action captures location before showing the plain
incident picker. Optional description is secondary; review shows selected type,
location/accuracy/original capture time or unavailable fallback, and local-only
behavior. Save uses the existing visit-owned LocalEmergencyRepository. Backend
customer identities retain the existing submission-unavailable restriction.

The same Home-owned emergency/navigation graph, booking validation, identity
checks, local notification integration, themes, Back behavior and development
fixtures remain. Duplicate callbacks cannot open repeated confirmations or save
repeated records. An uncertain timed-out save freezes its payload and ID through
later ordinary retry failures; success or explicit New request resolves it.
Background during capture/confirmation invalidates that pending flow.

Navigation now displays real interactive OpenStreetMap tiles, automatically
attempts foreground location on open, centers on a fresh phone fix and displays
a marker. Recenter restores the snapshot view. A labeled default world view is
used for absent/stale/fixture locations. There is no invented current coordinate.
Destination/search/route controls still explain their unavailability. Explicit
fictional developer examples remain textual and never overlay a fabricated
geographic route. The SOS shortcut preserves the same controller and context.

## Files created or modified

Production:
- lib/features/emergency/domain/emergency_request.dart: friendly choices and
  immutable structured log export.
- lib/features/emergency/presentation/emergency_screen.dart: staged SOS UX,
  confirmation and lifecycle guards.
- lib/features/emergency/presentation/emergency_controller.dart: uncertain-save
  snapshot stability and mutation/recapture guards.
- lib/features/navigation/presentation/navigation_screen.dart: automatic entry
  capture, geographic map, recenter, privacy and SOS suspension.
- lib/features/navigation/presentation/widgets/current_phone_map.dart (new):
  FlutterMap camera/marker, OSM tiles/legal attribution, provider ownership,
  cancellation, exactly-once disposal, stale-error generation guards.
- lib/core/location/geolocator_phone_location_service.dart: recent snapshot reuse
  after service/grant/precision checks; clear on revoked grant or disabled service.
- lib/core/location/location_actions.dart: accurate map/location privacy wording.
- pubspec.yaml/pubspec.lock: pinned map dependencies and declared legal-link API.

Tests:
- New emergency_payload_test.dart, sos_osm_flow_test.dart,
  osm_map_lifecycle_test.dart and map_test_support.dart.
- Updated emergency_test.dart, emergency_controller_test.dart,
  navigation_test.dart, phone_location_service_test.dart,
  phone_location_integration_test.dart, home_screen_test.dart,
  customer_shell_test.dart and offline_integration_test.dart.
- Existing unrelated assertions remain; only obsolete form/illustration/manual
  entry expectations and explicit fake-tile wrappers changed where necessary.

Documentation: README.md, docs/PHONE_LOCATION_SERVICE.md,
docs/MOBILE_NAVIGATION_INTEGRATION_DESIGN.md, TASK_SOS_OSM_PROGRESS.md,
this report and the supplied docs/TASK_SOS_OSM_REQUIREMENTS.md.

## SOS before and after

Before: category/description/manual-location form first, then review triggered
capture. After: SOS -> one location attempt -> plain incident choice -> optional
description -> short confirmation -> Save locally. Choices are Vehicle breakdown,
Flat tire, Battery issue, Accident, Out of fuel, Medical emergency and Other.
Technical request types are not displayed as the main customer wording.
Missing/denied GPS never blocks local preparation or local save.

## OSM integration and policy

Pinned flutter_map 8.4.0 and latlong2 0.9.1 are compatible with installed Flutter
3.47.2/Dart 3.13.2. url_launcher 6.3.3 was already resolved transitively and is now
a direct dependency for the attribution/legal link; no new version was selected.
The new transitive packages are required by the map SDK/default HTTP cache;
unrelated preexisting versions were retained.

Tiles: https://tile.openstreetmap.org/{z}/{x}/{y}.png.
Stable native User-Agent: G-FLEET/1.0 (com.example.g_fleet_mobile).
Visible copyright links to https://www.openstreetmap.org/copyright.
NetworkTileProvider retains its normal BuiltInMapCachingProvider and HTTP cache
semantics. No no-cache headers, bulk fetching, offline download or prefetch was
added; panBuffer/keepBuffer are zero. Requests abort/clients close on background,
route disposal and before SOS covers Map. Immediate background closure works even
when Flutter stops rendering frames. Exactly-once forwarding keeps injected
providers safe and preserves custom headers/cancellable image-loading behavior.
Obsolete provider errors cannot replace the current layer's status.

Tile requests expose IP and viewed area to OSM, including the approximate area
when centered on the phone. Tile images may remain in the SDK cache. This is
disclosed separately from visit-only GPS/SOS records. OSM has no guaranteed service
availability; production scale/distribution must continue to satisfy its policy.
No commercial route/search provider or background coordinate upload was added.

Primary references checked:
- https://pub.dev/packages/flutter_map/versions/8.4.0
- https://docs.fleaflet.dev/tile-servers/using-openstreetmap-direct
- https://operations.osmfoundation.org/policies/tiles/
- Installed flutter_map 8.4.0 TileLayer/NetworkTileProvider/cache source.

## Automatic foreground location

Map entry and the SOS button are first-feature-use triggers, not install/startup
prompts. Both use the same Home-visit Geolocator service. Permission is checked
and a denied grant prompts at most once per visit; granted permission is reused.
Permanent denial/services-off/settings failure/timeout/error remain distinct.
Resume and return from Settings do not automatically start another acquisition.
Explicit refresh or recenter without a fresh fix can retry.

A valid phone snapshot under two minutes old can be reused only after current
services/grant/precision checks. Native capturedAt and accuracy are preserved;
precise-to-approximate grant changes require a new reading. Disabled/revoked
access clears the cache. Fixtures never enter the phone cache.
The bounded one-result stream (12 seconds; controller outer bound 15 seconds)
is canceled on leave/background/dispose/owner invalidation. Permission dialogs
are owned by Android; cancellation prevents subsequent acquisition and stale
callbacks, rather than pretending the app can dismiss an OS dialog.

Existing coarse/fine and INTERNET permissions suffice. No Android manifest change
or background-location/foreground-service permission was added.

## Local incident logging and remaining backend work

EmergencyRequest.toLogPayload() exposes an unmodifiable map containing ID,
internal_request_type=local_assistance_request, stable internal category,
incident_label_customer, phone latitude/longitude, accuracy/capturedAt/source,
optional description, validated booking reference, customer identity, createdAt,
status and seeded indicator. The immutable request snapshot is authoritative.
Fixture coordinates are excluded from phone fields and source stays fictional.
No method sends this payload. Local records are memory-only and disappear when
the visit/owner is disposed. No SQL, Supabase write, staff notification, dispatch,
authoritative vehicle/rental state or web logging was implemented. Future work
needs an explicitly authorized backend contract, authenticated ownership/roles,
server validation/persistence and real delivery acknowledgement.

## Actual verification

Baseline before edits: flutter analyze clean and all 300 tests passed.
New RED checks observed missing staged SOS, automatic map entry and payload API.
Snapshot-reuse RED showed an unnecessary second acquisition/time-out. The mixed
save-timeout/retry-error regression failed before retaining write uncertainty.
New lifecycle coverage exposed hidden-frame delayed provider closure and tested
its immediate-close correction.

flutter pub get: PASS. Initial Windows symlink restriction was resolved only with
workspace windows/flutter/ephemeral/.plugin_symlinks junctions; no global Developer
Mode or settings changes. Map-only dependencies resolved without unrelated upgrades.
Broader focused 10-file suite: 77/77 PASS before final provider refinements.
Final provider/camera/SOS lifecycle focused suite: 4/4 PASS, with fake tiles only.
Final full suite: 310/310 PASS in 1m39s (flutter test --no-pub --reporter expanded).
Final flutter analyze --no-pub: PASS, no issues. dart format lib test: 118 files,
0 changes. git diff --check: PASS (exit 0; standard Windows line-ending notices).
Independent scoped source review: APPROVED, no outstanding findings.
Android debug compilation passed (exit0,51s). Physical/manual/live checks remain pending.

Tests use an explicitly injected in-memory TileProvider and fake location/native
platform, never test-process detection in production and never real tiles/GPS.
Coverage includes actual FlutterMap camera/marker/pan/recenter, automatic entry,
permissions/settings, exact SOS snapshot and payload, optional description,
no-GPS save, cancellation/late owner results, permanent-denial guidance,
precision downgrade, preserved timestamp, mixed failure deduplication,
provider close-count/generation errors, 320px/2x/light/dark and unrelated app flows.

## Limitations

No physical Android location/permission/network test was performed here. Maps
require network or valid HTTP-cached tiles and do not provide navigation guidance,
search, live movement, vehicle telemetry or an emergency service. Two-minute
freshness is provisional; the UI shows original capture time/accuracy and stale
status, and SOS may preserve a clearly labeled older provider snapshot. Android
may deliver approximate/inaccurate/stale fixes. Local logs have no durability or
staff visibility. GPS/SOS records are visit-only; HTTP tile caching is separate.

## Android manual checklist

1. Fresh install/startup/Home browsing: no location prompt. Open Map and allow
   foreground precise location; verify OSM tiles, copyright/legal link, actual
   phone-centered camera/marker, status/accuracy/capture time and drag/recenter.
2. Deny, permanently deny, disable GPS and fail settings launch: verify distinct
   guidance, labeled world fallback, optional GPS and no repeated permission loop.
   Return from Settings should not silently capture; explicit retry should work.
3. Grant approximate access and change precise to approximate within two minutes:
   verify the old precise fix is not reused; timestamp/accuracy reflect the new
   native reading. Wait for stale fixes and verify honest source/time labels.
4. Press SOS: verify big-button-first flow, seven friendly incident choices,
   optional description, location/fallback confirmation and local-only disclaimer.
   Cancel, rapid repeated taps, retry/new incident and no-GPS saves must be safe.
5. Open SOS from Map then Back: preserve visit/booking/destination context, stop
   tiles/capture under SOS, resume tiles without an automatic GPS request. Check
   phone background/resume, back during permission wait and owner/logout changes
   for stopped sensor/network activity and suppressed late callbacks.
6. Test online/offline/tile errors/retry and cached tiles, Android privacy indicator,
   light/dark and 320px/2x text accessibility; never infer staff dispatch or routing.
7. Inspect merged debug manifest for coarse/fine only and no added background or
   foreground-service permission; no foreground tracking notification should run.


## Final parent verification / Android artifact
Fresh flutter pub get passed; locked unrelated versions unchanged,17 newer package versions outside constraints. Final dart format118/0; flutter analyze No issues found,exit0; full310 tests passed; git diff --check passed. Independent final source/spec/security review approved all retry, cache-precision, lifecycle and map-provider corrections. No unresolved automated or compilation failure remains.

Debug build: BUILD SUCCESSFUL,exit0,51s,302 actionable tasks. Used process-local Android Studio JBR and documented command:
`gradlew.bat assembleDebug '-Pkotlin.incremental=false' '-Pkotlin.compiler.execution.strategy=in-process'`.
No global/project build settings changed. Existing Gradle/Kotlin and upstream plugin namespace deprecation warnings remain; no unrelated toolchain migration attempted. APK exists at build/app/outputs/flutter-apk/app-debug.apk. No device installation/run or live OSM/GPS test was performed.

Merged manifest checked: existing INTERNET, coarse/fine location, ACCESS_NETWORK_STATE and AndroidX signature receiver permission. No added POST_NOTIFICATIONS, background-location or foreground-service permission. Geolocator's existing bound service metadata is not background tracking.

Scope/branch verified: Flutter-only, FLUTTER-FRESH-START; no auth, booking/pricing, messaging, Profile, router, web/backend or native configuration modifications. No actual dispatch/log upload/Supabase access/tracker request/paid Maps or new unrelated task. No commits, pushes, merges or branch switches. Next step: owner Android checklist above; backend logging is prepared only, not implemented.
