# Emergency response integration design

Task017 provides an in-memory local prototype. No staff, emergency services,
Supabase endpoint or notification service receives a request. Categories are
provisional presentation choices. The app does not replace direct emergency calls.

Future authorized workflow: Flutter -> authorized backend -> Supabase PostgreSQL
-> Supabase Realtime -> staff web dashboard. Database schemas and executable SQL
are deliberately deferred until the existing schema and client workflow are known.

The server must verify the customer authentication identity independently of any
client reference. Optional rental association requires server-side ownership and
actual rental eligibility checks; a scheduled local mock booking proves neither.
Use server-authoritative request timestamps plus the separately captured phone
location timestamp, source and accuracy. Coordinate and timestamp validation must
also occur at the server boundary. Phone GPS must remain distinct from fleet
tracker telemetry; the cancelled hybrid tracking feature is outside scope.

Use a stable client request/idempotency reference for retry deduplication and
server authorization for every create/read/update. Realtime subscriptions and staff
views need appropriate customer/shop access control, reconnect behavior and record
refresh. A local save is never delivery, notification, acceptance or acknowledgment.
Actual delivery, staff notification, acknowledgment and response states must be
server-authoritative and separately represented. The fictional acknowledgment
fixture in this prototype is debug-only and conveys no real receipt.

Handle timeout, offline submission, retry and uncertain delivery without silently
creating duplicate alerts. Define whether durable offline storage is appropriate
before introducing it. Current requests and coordinates exist only within a Home
visit in memory, with private state detached on identity changes and disposal.
Future retention, access auditing, deletion, encryption and consent policies require
client approval. Avoid coordinate logging and unnecessary history collection.

Client-approved procedures are still required for staff coverage, escalation,
response expectations, supported assistance categories, genuine emergency guidance,
notifications and incident retention. No phone numbers, shop addresses or response
guarantees have been invented.

Shared location contract: core/location/phone_location_service.dart. Task017 uses
UnavailablePhoneLocationService normally and explicit development or test fixtures.
No permission is requested at startup. User-triggered Review prepares location, then
one confirmation allows Cancel or Save locally. No GPS remains a valid local draft.
Fixes expose source, optional accuracy, capture timestamp and approximate indicator.
A provisional two-minute freshness rule flags older or future readings; this is an
engineering display decision, not an agreed emergency policy. Task019 will provide
one bounded foreground adapter shared with navigation, with cancellation and
obsolete-result suppression. No dependency or Android permission was added in017.

## Task019 integration now supplied
Home now defaults to GeolocatorPhoneLocationService, shared with Navigation;
the unavailable implementation remains a test/preparation option. See
PHONE_LOCATION_SERVICE.md for foreground permission timing, 12-second acquisition
and 15-second outer bounds, cancellation, freshness and device verification.
Review still confirms the exact local snapshot and can continue without GPS.
No backend or actual emergency delivery was enabled by this adapter.
