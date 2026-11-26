# G-FLEET — TASK 012: GPS TRACKER INTEGRATION PREPARATION

Project: G-FLEET Car Rental Management System
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/ only

## Objective

Prepare an extensible tracking integration architecture for vehicles equipped with GPS trackers.

The client has confirmed that individual trackers have API keys.

Provider-specific API documentation, authentication details, and response formats have not yet been supplied.

Prepare the integration foundation without connecting real trackers.

## 1. Initial Inspection

Read applicable repository instructions and verify the required branch.

Review existing architecture, previous reports, Task 011 implementation and available tracking requirements.

Preserve all existing work.

Create docs/TASK_012_REQUIREMENTS.md and TASK_012_PROGRESS.md.

## 2. Tracking Feature Architecture

Prepare the feature-first tracking structure under lib/features/tracking/ where justified.

Separate:

- Tracking domain models.
- Tracking repository contracts.
- Mock data implementations.
- Presentation components, only where supported by approved requirements.

Avoid unnecessary abstractions and empty scaffolding.

## 3. Tracker and Vehicle Association

Prepare domain contracts that support associating a vehicle with an individual tracker.

Support conceptual fields such as:

- Internal tracker ID.
- Associated vehicle ID.
- Provider identifier.
- External device ID.
- Enabled/disabled state.
- Tracking availability.

Do not hardcode the client's fleet size.

Do not include actual API credentials in Flutter models.

Support future tracker replacement or reassignment without changing the vehicle identity.

## 4. Tracking Data Models

Prepare normalized domain models for:

- Vehicle identifier.
- Tracker identifier.
- Latitude.
- Longitude.
- Last reported timestamp.
- Data freshness.
- Optional speed.
- Optional ignition state.
- Tracking availability and error state.

Do not assume every tracker provides every optional telemetry field.

Distinguish:

- Not configured.
- Data unavailable.
- Last known location.
- Stale location.
- Provider-reported connectivity, when supported.
- Integration error.

Do not infer that a tracker is offline solely because a location update is old.

## 5. Tracking Repository Contract

Define a small, testable interface for obtaining authorized vehicle tracking information from a future G-FLEET backend.

Use a deterministic mock implementation for automated tests where necessary.

Do not call vendor APIs directly from Flutter.

Do not implement undocumented endpoints.

Do not install unnecessary GPS, maps, or networking dependencies.

Do not add a live tracking screen or customer location access unless supported by approved requirements.

## 6. Secure Backend Integration Design

Create docs/GPS_TRACKER_INTEGRATION_DESIGN.md.

Document the proposed architecture:

Individual tracker → vendor platform/API → G-FLEET backend → authorized database records → web/mobile clients.

Include:

- Individual tracker credential references.
- Secure server-side credential storage.
- Vehicle-to-tracker mapping.
- Provider-specific adapters.
- Credential rotation and revocation.
- Location normalization.
- Provider rate limits.
- Polling/webhook alternatives.
- Timeout and retry behavior.
- Stale-location handling.
- Tracking access control.
- Privacy and retention considerations.

Recommend server-side secret management rather than storing keys in publicly accessible database records.

The admin/staff website should eventually manage tracker associations through authorized backend operations.

Do not implement those web features during this task.

## 7. Provider Information Checklist

Create docs/GPS_PROVIDER_REQUIREMENTS.md.

Document the information needed before live integration:

- Provider name.
- Tracker manufacturer and model.
- Official API documentation.
- API base URL.
- Authentication mechanism.
- External device identifier format.
- Location and telemetry endpoints.
- Example sanitized response.
- Supported telemetry fields.
- Rate limits.
- Location refresh interval.
- Error response formats.
- Webhook support.
- API subscriptions and fees.
- Credential rotation process.

Never request or record actual secret values in documentation.

## 8. Security Restrictions

Never:

- Embed tracker API keys in Flutter source.
- Store keys in assets, Android configuration or APK files.
- Commit keys to Git.
- Expose keys in logs or reports.
- Store real credentials in mock records.
- Expose fleet locations to unauthorized customers.
- Invent vendor endpoints or API response schemas.
- Perform remote tracker control operations.

No actual tracking provider communication is authorized.

## 9. Testing

Add meaningful tests for:

- Vehicle/tracker association.
- Missing tracker handling.
- Optional telemetry.
- Coordinate validation.
- Timestamp and stale-data handling.
- Mock tracking repository behavior.
- Tracking availability states.
- Existing application regression behavior.

Run:

flutter pub get
dart format lib test
flutter analyze
flutter test
git diff --check

Report actual results.

## 10. Progress and Reporting

Maintain TASK_012_PROGRESS.md throughout development.

If interrupted, record completed work, incomplete work, actual tests and exact resume instructions.

Create TASK_012_REPORT.md.

Include:

- Models and contracts created.
- Files created and modified.
- Security decisions.
- Automated verification.
- Remaining provider information.
- Backend and web dependencies.
- Known limitations.
- Recommended live integration prerequisites.

Do not report live GPS integration as complete.

## Restrictions

No real API requests.
No database operations.
No web or backend modifications.
No secret credentials.
No unnecessary dependencies.
No unrelated feature changes.
No commits, pushes, merges or branch switches.

Complete Task 012 only.