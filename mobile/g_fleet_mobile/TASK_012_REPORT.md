# Task 012 — GPS integration preparation

Date: November 27, 2026 (Asia/Manila)
Status: COMPLETE — local integration preparation verified
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/

## Delivered foundation

Added a feature-local tracking domain model, backend-facing repository contract
and deterministic mock. TrackerAssociation separates stable vehicle identity
from internal tracker ID, provider ID and external device ID. Replacement and
reassignment can use a new association without changing vehicle identity.
No fleet-size assumption or vendor schema is encoded.

TrackingFix validates finite WGS84 coordinates and optional nonnegative speed,
normalizes reported time to UTC and retains optional ignition. Freshness takes
an explicit time and positive threshold, distinguishing fresh, stale and future
timestamps. The threshold boundary is inclusive. Provider connectivity remains
an independent explicit value, defaulting to unknown.

VehicleTracking represents unconfigured, disabled, unavailable, available and
integration error states. It can retain a last-known fix during retrieval
failures. Constructor invariants prevent missing associations and inconsistent
disabled states. Integration errors carry a normalized state without raw vendor
messages or credentials. The backend's eventual error contract remains pending.

TrackingRepository requests normalized data by vehicle ID. Its future backend
implementation must authorize the caller independently. MockTrackingRepository
snapshots injected fixtures, rejects mismatched associations, and returns not
configured for unknown fixtures. It is not wired to production routes or the
sample catalog, which currently has no approved stable production vehicle IDs.

## Development entry correction

Development Login now opens a credential-free demo entry. It contains no email
or password fields or validation. Continue as Demo Customer uses the existing
debug-only route-scoped session. Exit Demo returns to the same entry, and normal
Continue still opens the local preview. The earlier email/password forms remain
preserved and their tests explicitly mount them separately. Existing named
Registration/Recovery routes remain debug-only and have no links on this entry.

## Files

Created product files:

- lib/features/tracking/domain/vehicle_tracking.dart
- lib/features/tracking/domain/tracking_repository.dart
- lib/features/tracking/data/mock_tracking_repository.dart

Created tests and documentation:

- test/tracking_test.dart
- docs/TASK_012_REQUIREMENTS.md
- docs/GPS_TRACKER_INTEGRATION_DESIGN.md
- docs/GPS_PROVIDER_REQUIREMENTS.md
- TASK_012_PROGRESS.md and TASK_012_REPORT.md

Modified lib/features/auth/presentation/login_screen.dart,
lib/app/router/app_router.dart, test/demo_customer_test.dart,
test/auth_ui_test.dart, test/customer_profile_test.dart and README.md.
Earlier Task 011 changes and the existing TASK_002_REPORT.md edit are preserved.

## Verification

| Command/check | Actual final result |
| --- | --- |
| flutter pub get | Passed, no dependencies added or upgraded |
| dart format lib test | Passed, 53 files and 0 changes in final run |
| flutter analyze | Passed, no issues found |
| flutter test --reporter expanded | Passed, all 134 tests |
| git diff --check | Passed, line-ending advisories only |
| Scoped read-only code review | Disabled-state inconsistency corrected and tested |

Six new tracking tests supplement the 128 Task 011 tests. Existing auth, demo,
catalog, booking, lifecycle and accessibility tests pass. The initial analysis
missing-braces style issue was corrected. No unresolved automated failures remain.
Pub reported five newer package versions outside existing constraints.

Tests cover replacement and identifier checks, missing tracker fixtures,
all availability states, optional fields, coordinate/speed validation, UTC time,
freshness boundaries and future timestamps, immutable mock fixtures, association
mismatch rejection and development entry without credentials. The earlier full
suite passed 133 tests. Extra fixture tests and a reviewed disabled-state
invariant were then added for final verification.

## Security and integration dependencies

Provider details remain unknown beyond per-tracker keys. The design document
covers server secret references, rotation/revocation, provider adapters, mapping
history, normalization, polling/webhooks, bounded retries/timeouts, quotas,
access control and privacy/retention. GPS_PROVIDER_REQUIREMENTS.md lists required
documentation, sanitized samples, device formats, telemetry, units, cadence,
errors, subscriptions/fees and rotation procedures.

The backend developer must supply the authorized normalized API and ownership/
tracking visibility policy. Future staff website management of associations
requires separately authorized backend operations. Customer preview identity
does not grant fleet-location access. No keys, device permissions, dependencies,
provider calls, database operations or tracking screens were introduced.

## Limitations and next step

Live GPS integration remains pending provider documentation, staging access
through backend-approved secret provisioning, backend authorization, approved
freshness/retention policies and stable vehicle ID contracts. The mock has no
network or access-control enforcement and must stay in test/prototype use.
Polling intervals, retry counts and customer visibility rules require approval.

Android device and profile/release checks were not performed for this task.
On Android, verify Continue, Development Login without fields, demo dashboard
and Profile Exit Demo, fresh-session cleanup, catalog/booking behavior and Back.
Repeat the development entry in both themes with large text. In profile/release,
verify development entry is absent. Tracking itself has no new UI to device-test.

Next step is collecting the provider checklist and agreeing the backend contract
before live integration. All task edits are inside the Flutter project. No web
or backend files, staff/admin authentication, GPS controls or database settings
were changed. No commits, pushes, merges or branch switches occurred.
