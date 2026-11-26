# GPS tracker integration design

Task 012 preparation. Provider details and customer tracking access policy
remain pending. The client has confirmed individual tracker API keys.

## Data path and ownership

Individual tracker → vendor platform/API → G-FLEET backend → authorized
database records → web/mobile clients.

The backend owns provider adapters, normalization, credentials and authorization.
Flutter requests normalized tracking through TrackingRepository. The current
MockTrackingRepository contains explicitly injected fictional fixtures and
performs no I/O. No tracking UI is connected to customer routes.

TrackerAssociation records internal tracker ID, stable vehicle ID, provider ID,
external device ID and enabled state. Replacement changes the association while
retaining the vehicle ID. Backend operations must enforce the approved active
mapping rules transactionally and retain an audit trail of reassignment periods.
Location ingestion must resolve the mapping valid for the observation time to
avoid attributing old telemetry to a newly assigned vehicle.

## Credential management

Use a server secret manager for each tracker's key. Backend-only configuration
may retain an opaque credential reference. Client metadata models contain no
credential or credential reference. Resolve secrets only in the provider adapter.
Exclude secrets from database views exposed to clients, payloads, logs and error
messages. Apply least-privilege service access and audit secret access.

Coordinate rotation and revocation with the vendor. Version references, test
replacement credentials server-side and revoke old versions after the approved
cutover. Disable polling after revocation. Never return vendor authentication
failures verbatim to clients. The future authorized admin/staff website may
manage associations through backend operations, with explicit permissions and
audit. Those operations and web features remain to be designed with the backend.

## Normalization and availability

TrackingFix uses WGS84 degrees, finite coordinates in the valid range and UTC
reported timestamps. Speed is optional metres per second. Ignition is optional.
Provider adapters must establish source units, timezone, meaning and accuracy
before converting data. Missing optional values remain null.

VehicleTracking separates retrieval availability, last-known fix and
provider-reported connectivity. States cover not configured, disabled,
unavailable, available and integration error. A valid last-known fix can remain
when retrieval fails. Freshness is computed using an explicit clock and positive
threshold. At the threshold it remains fresh. Later values are stale. Future
timestamps are separately flagged for clock/normalization investigation.
Old data alone never determines offline connectivity. The freshness threshold
must be agreed from provider cadence and product requirements before live use.

Repository requests use stable vehicle IDs. A future backend implementation must
enforce authorization on each request and propagate denied/expired sessions as
sanitized failures without disclosing location or whether another vehicle exists.
Unknown IDs in the test mock return not configured. This is fixture behavior,
not an authorization decision.

## Provider adapters and operational behavior

Obtain official documentation before selecting endpoints or auth headers.
Polling is an option when only pull APIs exist. Schedule it centrally with
per-provider/per-device quotas and jitter. Webhooks are an option when supported.
Verify signatures, timestamps and replay protection using the documented scheme.
Deduplicate observations and protect newer positions from delayed events.

Agree connection/request timeouts and bounded exponential backoff with jitter.
Honor documented retry-after responses. Retry transient failures within quotas.
Treat invalid credentials and malformed data as actionable integration errors
rather than indefinite retries. Preserve last-known timestamps during failures.
Define circuit breaking and operational alerts from provider behavior and service
requirements. No numeric retry, polling or freshness policy is approved yet.

## Access, privacy and retention

Backend authorization must separate staff/admin from customer privileges.
A local preview reference grants no tracking access. Even a real anonymous
customer identity must not receive fleet-wide locations. Whether customers
receive any vehicle location, and during which booking phases, needs explicit
client approval and server ownership checks. Deny customer access until agreed.
Review RLS, API handlers, caches, logs and subscriptions for the same restrictions.

Collect only required telemetry. Agree retention periods, deletion procedures,
staff audit access and any location-history purpose with the client. Avoid raw
location logging and secret-bearing diagnostic responses. Apply restricted
service access and appropriate transport/storage protections.

## Integration prerequisites

Coordinate backend schema/mapping history, secret manager, provider adapters,
normalized API/error contract, authorized access policy, retention and operations.
Obtain provider checklist answers in GPS_PROVIDER_REQUIREMENTS.md first. Use a
staging account and sanitized fixtures for adapter and authorization tests before
any production rollout. This task implements local contracts and mocks only.
