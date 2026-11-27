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

