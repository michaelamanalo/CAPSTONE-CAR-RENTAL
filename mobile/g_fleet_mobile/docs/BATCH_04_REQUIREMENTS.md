# G-FLEET — BATCH 04: EMERGENCY ASSISTANCE, NAVIGATION AND PHONE GPS

## Project Information

- Project: G-FLEET Car Rental and Fleet Management System
- Repository: CAPSTONE-CAR-RENTAL
- Required branch: FLUTTER-FRESH-START
- Scope: mobile/g_fleet_mobile/
- Framework: Flutter and Dart
- Target platform: Android
- Backend: Supabase, currently paused

## Batch Objective

Complete three tasks sequentially:

- Task 017 — SOS and Emergency Response UI
- Task 018 — Google Maps Navigation UI Preparation
- Task 019 — Phone GPS and Location Permission Integration

Proceed autonomously through all three tasks without requiring owner confirmation between ordinary implementation milestones.

All three tasks must be implementable without accessing Supabase, configuring a database, obtaining tracker credentials or configuring Google Maps API credentials.

Actual foreground phone GPS functionality is authorized.

Actual emergency alert transmission, continuous background location tracking and live fleet tracking are not authorized.

---

# PHASE 0 — INITIAL INSPECTION

Before implementation:

1. Read AGENTS.md and applicable nested repository instructions.
2. Verify the branch is FLUTTER-FRESH-START.
3. Stop if the branch is incorrect. Do not switch branches.
4. Inspect git status and preserve existing uncommitted work.
5. Read README.md and available task reports.
6. Read BATCH_02_REPORT.md, BATCH_03_REPORT.md and BATCH_03_PROGRESS.md.
7. Verify that Tasks 015 and 016 are complete.
8. If Task 016 remains incomplete, stop and report the remaining work rather than silently absorbing it into Batch 04.
9. Inspect the current application architecture, navigation and theme.
10. Review the authentication controller and identity isolation mechanisms.
11. Inspect the development seed controller, messaging repository and BookingStore.
12. Inspect existing tracking domain models and documentation.
13. Inspect existing Flutter dependencies and Android configuration.
14. Run baseline Flutter analysis and automated tests.

Record actual baseline results.

Create:

- BATCH_04_PROGRESS.md
- docs/BATCH_04_REQUIREMENTS.md
- docs/TASK_017_REQUIREMENTS.md
- docs/TASK_018_REQUIREMENTS.md
- docs/TASK_019_REQUIREMENTS.md

Maintain persistent progress checkpoints throughout the batch.

---

# PROJECT REQUIREMENTS

Preserve the following confirmed project requirements:

- Frictionless customer authentication.
- Single physical rental shop.
- No online payment.
- Customer booking and reservation access.
- Customer-to-rental-shop messaging.
- Customer mobile navigation.
- User-triggered emergency assistance.
- Web-based fleet monitoring for staff and administrators.
- Existing vehicle trackers are the source of fleet tracking data.
- Phone GPS is used for customer navigation and user-triggered emergency assistance.

The optional hybrid tracker-and-phone location-sharing feature has been cancelled.

Do not implement it.

The manuscript identifies Flutter, Google Maps, Geolocator, Supabase Realtime and PostgreSQL as technologies supporting the mobile application.

Backend-dependent functionality must remain deferred while Supabase is unavailable.

---

# TASK 017 — SOS AND EMERGENCY RESPONSE UI

## 17.1 — Objective

Create a dedicated emergency assistance interface that customers can access when encountering vehicle problems or roadside emergencies.

The eventual production workflow is:

Customer initiates assistance request → phone GPS coordinates are captured → emergency alert is submitted to the backend → staff receives the alert on the web dashboard.

During this task, all emergency request submission remains local and simulated.

Do not claim that emergency services or rental shop staff have been contacted.

## 17.2 — Feature Architecture

Create or extend the existing emergency/SOS feature directory.

Follow the existing feature-first project architecture.

Separate:

- Emergency domain models.
- Emergency repository contract.
- Local mock implementation.
- Emergency state management.
- Emergency presentation.
- Reusable emergency widgets.

Prepare the feature to consume a shared phone location service from Task 019.

If the service does not exist yet, define a minimal injectable contract with a fake implementation.

Avoid unnecessary architectural complexity.

## 17.3 — Emergency Assistance Entry Points

Provide an easily discoverable emergency assistance shortcut.

Recommended placement:

- Customer Home screen.
- Booking Details screen.
- Navigation screen when implemented in Task 018.

Use the existing visual hierarchy and design conventions.

Do not introduce another bottom navigation tab unless necessary.

Do not redesign unrelated screens.

Do not treat a scheduled mock booking as proof that a real rental is active.

Preserve access to general assistance without requiring an active mock booking.

Any future rental-specific emergency association must be validated by the backend.

## 17.4 — Emergency Assistance Screen

Create a dedicated emergency assistance screen containing:

- Clear emergency assistance heading.
- Prominent SOS or Request Assistance action.
- Current location availability.
- Optional description of the incident.
- Relevant booking reference, when legitimately available.
- Clear local prototype notice.
- Instructions explaining that the prototype does not contact real staff.

Prepare illustrative assistance categories:

- Vehicle breakdown.
- Accident.
- General roadside assistance.
- Other emergency.

These categories are provisional UI choices, not confirmed business classifications.

Do not invent client-specific emergency response procedures.

Do not invent staff phone numbers, shop addresses or emergency contact information.

Make clear that the app is not a replacement for contacting emergency services in a real emergency.

## 17.5 — Confirmation Flow

Prevent accidental SOS activation using an accessible confirmation step.

The confirmation interface should summarize:

- Selected assistance category.
- Optional incident description.
- Available location information.
- Associated booking reference, if applicable.

Allow the customer to cancel before submission.

Avoid complicated confirmation sequences.

The eventual production design should minimize unnecessary delays during a genuine emergency.

## 17.6 — Emergency Domain Model

Prepare a minimal domain model supporting:

- Stable local emergency request identifier.
- Customer identity reference.
- Optional booking reference.
- Assistance category.
- Optional incident description.
- Request timestamp.
- Optional location coordinates.
- Optional location accuracy.
- Location capture timestamp.
- Local request state.

Do not invent a production database schema.

Do not include authentication tokens or tracker API credentials.

Use explicit local prototype states such as:

- Draft.
- Preparing location.
- Saving locally.
- Saved locally.
- Local save failed.

Do not represent a locally saved request as successfully delivered to staff.

Any acknowledgment fixture must be clearly fictional and debug-only.

## 17.7 — Emergency Location Preview

Prepare the emergency interface to display:

- Latitude and longitude when available.
- Location accuracy estimate when available.
- Time of location capture.
- Location unavailable state.
- Stale location warning when relevant.

Never invent coordinates when the location is unavailable.

Do not require GPS availability to prepare a local assistance request.

In Task 017, use injected location fixtures for automated tests.

Connect real phone location access in Task 019.

## 17.8 — Local Emergency Request Behavior

Implement a local emergency repository.

Requirements:

- Stable local request identifiers.
- Duplicate submission prevention.
- Meaningful loading and error states.
- Safe retry behavior.
- Preservation of incident details after failure.
- Correct customer identity isolation.
- No real network transmission.

For authenticated backend identities, clearly indicate that emergency transmission is not configured.

Do not allow a real customer to mistake a simulated request for actual emergency assistance.

Do not automatically send any location or emergency information.

## 17.9 — Emergency Development Fixtures

Extend the existing Batch 03 development fixture system where appropriate.

Prepare deterministic examples for:

- Location available.
- Location unavailable.
- Inaccurate location.
- Local request saved.
- Local request failure.
- Fictional staff acknowledgment.

All seeded emergency examples must:

- Remain debug-only.
- Require explicit fixture activation.
- Respect the existing identity isolation rules.
- Never contact real staff.
- Never appear as authoritative emergency records.

Ensure fixture reset and clear operations do not remove unrelated manually created mock data.

## 17.10 — Future Emergency Integration Documentation

Create:

docs/EMERGENCY_RESPONSE_INTEGRATION_DESIGN.md

Document the future architecture:

Flutter emergency request → authorized backend submission → Supabase PostgreSQL → Supabase Realtime → staff web dashboard.

Include:

- Customer identity verification.
- Optional rental association.
- Server-authoritative timestamps.
- Location capture and accuracy.
- Request deduplication.
- Staff notification and acknowledgment.
- Access control.
- Failure and retry handling.
- Privacy and retention.
- Emergency response procedures requiring client approval.

Do not prepare executable SQL against an unknown database schema.

## 17.11 — Task 017 Verification

Add meaningful automated tests covering:

- Emergency screen entry points.
- Assistance category selection.
- Optional description.
- Confirmation and cancellation.
- Available and unavailable location.
- Local request submission.
- Duplicate prevention.
- Failure and retry.
- Clear prototype messaging.
- Debug fixture restrictions.
- Identity isolation.
- Android Back navigation.
- Small-screen and enlarged-text layouts.
- Light and dark themes.

Run Flutter analysis and automated tests.

Create TASK_017_REPORT.md.

Update BATCH_04_PROGRESS.md before proceeding.

---

# TASK 018 — GOOGLE MAPS NAVIGATION UI PREPARATION

## 18.1 — Objective

Prepare the customer navigation feature described in the manuscript without requiring an active Google Maps API configuration.

The production navigation feature will eventually display the customer's current location and provide route navigation during vehicle use.

During this task, implement the navigation interface, state management and integration contracts.

Do not claim that functional turn-by-turn navigation is available.

## 18.2 — Navigation Architecture

Create or extend the navigation feature directory.

Separate:

- Navigation domain models.
- Map presentation abstraction where justified.
- Destination and route preview state.
- Navigation repository contracts.
- Local/mock implementations.
- Navigation presentation widgets.

Reuse the shared location contract prepared during Task 017.

Do not create a second independent phone location system.

Keep map rendering replaceable so the local placeholder can later be replaced with Google Maps.

Do not add Google Maps SDK dependencies merely to create unused scaffolding.

## 18.3 — Navigation Entry Points

Provide appropriate navigation entry points from:

- Customer Home.
- Relevant Booking Details actions.

Use existing routes and navigation architecture.

Preserve the existing four bottom navigation tabs:

- Home.
- Bookings.
- Messages.
- Profile.

Do not add permanent navigation tabs unless required by the current design.

Do not change booking status semantics.

## 18.4 — Navigation Screen

Create a responsive navigation screen containing:

- Map presentation area.
- Current location indicator when coordinates are available.
- Destination search/input.
- Recenter action.
- Route preview controls.
- Navigation availability status.
- Emergency assistance shortcut.
- Clear indication that live map services are not configured.

Use the existing G-FLEET Material 3 theme.

The interface must be usable without an API key.

## 18.5 — Local Map Placeholder

Implement a local, deterministic map placeholder suitable for frontend development.

It may contain:

- Illustrative road lines.
- Sample current-position marker.
- Sample destination marker.
- Clearly labeled simulated route line.

Do not imitate actual geographic accuracy.

Do not download unauthorized map tiles.

Do not fabricate real road networks, actual routes, travel distances or travel times.

The placeholder must be visibly identified as illustrative.

Real phone coordinates may be displayed as text after Task 019, but the placeholder must not imply that it represents those coordinates geographically.

## 18.6 — Destination Input

Prepare destination input behavior.

Support:

- Entering destination text.
- Clearing the destination.
- Empty-input validation.
- Selecting explicitly fictional development destinations.
- Unavailable real-search state.

Do not implement fake geocoding that converts arbitrary real addresses into invented coordinates.

Do not implement undocumented Google Maps endpoints.

Do not claim that actual destination search is available without a configured provider.

## 18.7 — Route Preview

Prepare a route preview panel supporting future information such as:

- Destination.
- Route distance.
- Estimated travel duration.
- Route availability.
- Navigation readiness.

In normal prototype mode, unavailable real route data must remain unavailable.

For debug demonstrations, use clearly marked fictional route fixtures.

Do not calculate or present fictional travel instructions as suitable for real driving.

Any simulated navigation controls must be clearly labeled and must not suggest that real navigation is active.

## 18.8 — Navigation States

Support meaningful states including:

- Initializing.
- Waiting for location.
- Location permission required.
- Location unavailable.
- Location available.
- Destination not selected.
- Route service unavailable.
- Development route preview.
- Integration error.

Ensure the interface can distinguish phone GPS functionality from map-provider functionality.

A valid GPS coordinate does not imply that a valid driving route exists.

## 18.9 — Emergency Assistance Integration

Connect the navigation screen's emergency assistance action to Task 017.

Requirements:

- Reuse the existing emergency screen.
- Avoid duplicate SOS implementations.
- Preserve navigation state when returning.
- Do not automatically submit emergency requests.
- Do not automatically transmit the customer's location.

If a previously obtained location is used, validate its freshness before presenting it as current.

## 18.10 — Navigation Development Fixtures

Extend the existing development data architecture with isolated examples for:

- Location available.
- Location unavailable.
- Mock destination selection.
- Mock route preview.
- Route service unavailable.
- Navigation error.

Fixtures must remain deterministic and debug-only.

Do not introduce persistent customer location history.

## 18.11 — Future Google Maps Integration Documentation

Create:

docs/MOBILE_NAVIGATION_INTEGRATION_DESIGN.md

Document the future requirements for:

- Google Maps SDK for Flutter.
- Android Maps SDK configuration.
- Restricted mobile API credentials.
- Android package name and signing certificate restrictions.
- Destination search or geocoding service.
- Route calculation service.
- Route rendering.
- Actual turn-by-turn navigation approach.
- Location updates.
- Network failure handling.
- API usage quotas and billing.
- Map provider attribution.

Distinguish the following:

- Phone GPS.
- Map rendering.
- Destination search.
- Route calculation.
- Turn-by-turn navigation.

Do not assume that installing the Google Maps Flutter plugin automatically provides all these capabilities.

Do not enable paid services or configure an external cloud project.

## 18.12 — Task 018 Verification

Add automated tests covering:

- Navigation screen access.
- Destination input.
- Input clearing and validation.
- Map placeholder rendering.
- Location availability states.
- Mock route preview.
- Unavailable real route state.
- Recenter behavior.
- Emergency assistance navigation.
- State preservation.
- Theme support.
- Small-screen layouts.
- Identity and lifecycle compatibility.
- Debug-only navigation fixtures.

Run Flutter analysis and automated tests.

Create TASK_018_REPORT.md.

Update BATCH_04_PROGRESS.md before proceeding.

---

# TASK 019 — PHONE GPS AND LOCATION PERMISSION INTEGRATION

## 19.1 — Objective

Implement actual phone location retrieval using a supported Flutter location package.

The same location service must support:

- User-requested location display for navigation.
- GPS coordinate capture for emergency assistance.

This task must not depend on Supabase or Google Maps credentials.

## 19.2 — Dependency Selection

Inspect existing dependencies.

Prefer Geolocator because it is identified in the project manuscript.

If already installed, reuse the compatible dependency.

Otherwise, add a compatible stable version.

Review official package documentation and Android setup requirements.

Avoid unrelated dependency upgrades.

Do not install additional location packages unless technically justified.

Document all dependency changes.

## 19.3 — Shared Location Service

Implement a reusable phone location service using the architecture prepared during Tasks 017 and 018.

Separate:

- Location domain representation.
- Location permission status.
- Location service interface.
- Geolocator-backed implementation.
- Fake implementation for automated tests.
- Location request lifecycle.

Support location data including:

- Latitude.
- Longitude.
- Horizontal accuracy estimate.
- Capture timestamp.
- Location source, where available.
- Data freshness.

Do not expose unnecessary device identifiers.

Do not modify the Supabase authentication identity mechanism.

## 19.4 — Android Permission Configuration

Configure the minimum Android permissions required for foreground location access.

Review Android version compatibility and package requirements.

Support approximate and precise location where provided by Android.

Requirements:

- Request location permission only when the customer initiates a location-dependent feature.
- Do not request location permission during ordinary app startup.
- Provide understandable permission rationale.
- Handle denied permissions.
- Handle permanently denied permissions.
- Provide appropriate settings navigation when necessary.
- Handle disabled device location services.
- Do not repeatedly prompt after denial.

Do not add background location permission.

Do not add foreground-service tracking functionality unless it is strictly necessary for the authorized foreground-only scope; if it is required for a later continuous-navigation feature, document and defer it.

Do not bypass Android permission controls.

## 19.5 — Actual Phone Location Retrieval

Implement bounded, user-initiated foreground location requests.

Support:

- Checking whether device location services are enabled.
- Checking current permission state.
- Requesting permission when appropriate.
- Obtaining a current location reading.
- Reporting coordinate accuracy.
- Reporting capture time.
- Handling timeout.
- Handling unavailable location.
- Handling temporary platform errors.

Avoid infinite loading states.

Prevent unnecessary simultaneous location requests.

Ignore obsolete results when the requesting screen is disposed or the customer identity changes.

Validate coordinates and timestamps before exposing them to the interface.

Do not fabricate location results.

## 19.6 — Location Freshness and Accuracy

Distinguish between:

- Fresh current location.
- Previously obtained location.
- Stale location.
- Approximate location.
- Location unavailable.

Use location age and available accuracy estimates.

Do not present a cached location as a newly captured reading.

Any freshness threshold must be documented as a provisional engineering decision, not a confirmed business requirement.

Do not guarantee GPS accuracy.

Do not average phone coordinates with vehicle tracker coordinates.

## 19.7 — Navigation Integration

Connect the shared location service to the navigation interface.

Support:

- Explicit Use My Location action.
- Current coordinate retrieval.
- Location availability display.
- Accuracy display where useful.
- Recenter behavior compatible with the placeholder architecture.
- Retry after location errors.

When real map services are unavailable, continue to show that limitation.

Do not claim that a live Google map or actual route navigation has been implemented.

Do not implement background or continuous customer location monitoring.

## 19.8 — Emergency Assistance Integration

Connect the shared location service to emergency assistance.

When the customer intentionally prepares an emergency request:

- Obtain a fresh location when permission and device services permit.
- Attach available coordinates, accuracy and timestamp to the local request.
- Clearly show whether location capture succeeded.
- Permit the customer to continue preparing the request if location is unavailable.
- Do not block the interface indefinitely while waiting for GPS.
- Preserve the existing confirmation step.

The captured location must remain local.

No coordinates may be transmitted to Supabase, Tracksolid, analytics services or rental shop staff.

No actual emergency alert may be transmitted.

## 19.9 — Privacy and Security

Ensure that the application:

- Does not track customers continuously.
- Does not collect location while backgrounded.
- Does not collect location during unrelated browsing.
- Does not transmit phone location to external services.
- Does not persist location histories.
- Does not include location coordinates in unnecessary diagnostic logs.
- Does not associate phone location with vehicle tracker telemetry.
- Clears or safely detaches private location-related state on identity changes.
- Preserves authentication and booking ownership boundaries.

A development fixture must never be represented as an actual phone GPS reading.

## 19.10 — Android Lifecycle Handling

Handle:

- App backgrounding.
- App resuming.
- Permission changes in Android Settings.
- Location service changes.
- Navigation away during a location request.
- Customer identity changes.
- Rapid repeated location requests.

Ensure obsolete asynchronous callbacks cannot update disposed screens or expose a previous customer's location.

Avoid unnecessary background activity.

## 19.11 — Location Documentation

Create:

docs/PHONE_LOCATION_SERVICE.md

Document:

- Shared location architecture.
- Geolocator dependency.
- Android permission requirements.
- Permission request timing.
- Location acquisition and timeout behavior.
- Accuracy and freshness handling.
- Foreground-only scope.
- Privacy guarantees and limitations.
- Emergency integration.
- Navigation integration.
- Future Google Maps integration.
- Physical Android testing procedure.

## 19.12 — Task 019 Verification

Add meaningful tests using fake location implementations for:

- Location service enabled and disabled.
- Permission granted.
- Permission denied.
- Permission permanently denied.
- Approximate location.
- Valid coordinates.
- Invalid coordinates.
- Location timeout.
- Stale location.
- Concurrent requests.
- Retry behavior.
- Settings navigation.
- Navigation location integration.
- Emergency location integration.
- Location unavailable without blocking assistance preparation.
- Disposal and lifecycle safety.
- Identity isolation.
- No unauthorized transmission.

Automated tests must not depend on actual GPS hardware.

Do not claim that actual physical GPS retrieval has passed unless verified on a real device.

Run Flutter analysis and automated tests.

Create TASK_019_REPORT.md.

Update BATCH_04_PROGRESS.md.

---

# FINAL REGRESSION VERIFICATION

After completing all three tasks, run:

flutter pub get

dart format lib test

flutter analyze

flutter test

git diff --check

Perform a final scoped code review.

Inspect:

- Authentication compatibility.
- Customer identity isolation.
- Booking behavior.
- Messaging behavior.
- Development fixture restrictions.
- Emergency confirmation and local request behavior.
- Navigation architecture.
- Android permissions.
- GPS request lifecycle.
- Location privacy.
- Error handling.
- Accessibility.
- Dependency changes.
- Secret exposure.
- Unauthorized network activity.

Fix actionable findings within the authorized scope.

Preserve all existing meaningful regression tests.

If practical, verify Android debug compilation.

If the previous Kotlin incremental cache issue reappears, inspect BATCH_02_REPORT.md and reuse the documented process-local Android Studio JBR and Gradle workaround.

Do not permanently modify global Windows, Java or Gradle settings.

Do not claim physical Android testing, profile/release verification or real GPS verification unless actually performed.

---

# ANDROID OWNER TESTING CHECKLIST

Prepare a combined checklist covering:

## Existing Features

1. Frictionless startup and local preview.
2. Vehicle browsing, search and filtering.
3. Complete booking workflow.
4. My Bookings and Booking Details.
5. Messaging interface and local sending.
6. Profile and development seed controls.

## Emergency Assistance

7. Emergency shortcuts open the correct screen.
8. Assistance category and description work.
9. Confirmation and cancellation work.
10. Local requests are clearly identified.
11. Rapid submissions do not create duplicate requests.
12. Failed requests retain recoverable information.
13. No actual staff notification occurs.

## Navigation

14. Navigation screen opens correctly.
15. Map placeholder is clearly illustrative.
16. Destination input and clearing work.
17. Mock routes are available only in appropriate development scenarios.
18. Unconfigured map services are clearly identified.
19. Emergency shortcut opens the shared SOS interface.
20. Back navigation preserves appropriate state.

## Actual Phone GPS

21. Ordinary startup does not request location permission.
22. Explicit location action requests the required permission.
23. Precise location retrieval works when available.
24. Approximate location is handled appropriately.
25. Denied permission does not crash the application.
26. Permanently denied permission provides settings guidance.
27. Disabled location services show the correct state.
28. Location timeout remains bounded.
29. Emergency request preparation obtains available coordinates.
30. Emergency preparation remains possible without GPS.
31. No location is collected continuously or in the background.
32. App background/resume and navigation remain stable.

## Final Regression

33. Light and dark themes.
34. Enlarged text.
35. Small-screen layouts.
36. Android Back behavior.
37. Identity isolation.
38. Debug-only fixtures unavailable in profile/release.
39. No real database operations.
40. No actual emergency or tracking transmission.

Clearly distinguish automated verification, Android compilation and physical device testing.

---

# PROGRESS AND INTERRUPTION RECOVERY

Maintain BATCH_04_PROGRESS.md throughout development.

Save checkpoints:

- Before starting each task.
- After each major implementation milestone.
- Before and after significant refactoring.
- After automated testing.
- When encountering a blocker.
- Before intentionally stopping.

Record:

- Current task and milestone.
- Completed work.
- Remaining work.
- Important modified files.
- Actual verification results.
- Known issues.
- External dependencies.
- Exact resume instructions.

If usage limits or execution interruptions occur, preserve the latest valid implementation and checkpoint.

Resume from the latest verified milestone instead of restarting completed tasks.

Do not mark unfinished tasks as complete.

---

# DOCUMENTATION AND FINAL REPORTING

Create or update:

- TASK_017_REPORT.md
- TASK_018_REPORT.md
- TASK_019_REPORT.md
- BATCH_04_REPORT.md
- BATCH_04_PROGRESS.md
- README.md
- docs/EMERGENCY_RESPONSE_INTEGRATION_DESIGN.md
- docs/MOBILE_NAVIGATION_INTEGRATION_DESIGN.md
- docs/PHONE_LOCATION_SERVICE.md

Include:

- Task completion classifications.
- Implemented functionality.
- Important files created or modified.
- Dependency and permission changes.
- Emergency assistance behavior.
- Navigation behavior.
- Actual phone GPS architecture.
- Security and privacy decisions.
- Development fixture behavior.
- Actual automated test results.
- Android build results.
- Known limitations.
- Remaining backend requirements.
- Remaining Google Maps requirements.
- Physical Android testing checklist.
- Recommended next development step.

Return a concise final summary.

Do not paste complete source files, README contents, implementation plans or git diffs unless requested.

---

# GLOBAL RESTRICTIONS

Do not:

- Connect to Supabase.
- Resume the paused Supabase project.
- Configure the database.
- Execute SQL.
- Create real accounts.
- Create real bookings.
- Send actual messages.
- Transmit emergency alerts.
- Modify backend or React web files.
- Modify staff/admin authentication.
- Configure Google Cloud services.
- Enable billing.
- Create or expose API credentials.
- Call live tracker APIs.
- Implement customer fleet monitoring.
- Implement hybrid tracker and phone location tracking.
- Implement background location tracking.
- Persist customer location histories.
- Transmit customer location externally.
- Claim simulated routes are actual driving routes.
- Implement online payments.
- Implement Task 020 or subsequent tasks.
- Discard existing uncommitted changes.
- Commit, push, merge or switch branches.

Complete Tasks 017, 018 and 019 sequentially.

Begin with Phase 0 and continue autonomously within the authorized scope.