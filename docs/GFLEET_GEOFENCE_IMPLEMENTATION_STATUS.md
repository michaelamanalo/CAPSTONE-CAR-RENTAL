# G-FLEET geofencing implementation status

Updated December 2, 2026. This note records local implementation state. No Supabase flag was changed and no database write or physical-device operation was performed.

## Existing work inventory

- Phase A already contains the server-side polygon/circle evaluator, crossing confirmation and return resolution, in-memory incident acknowledgement, mock notification dispatcher, and an explicitly labeled simulator.
- The working tree already contained uncommitted Phase B1 editor safeguards and B2.1 protected CRUD routes/tests before this pass. They were reviewed and preserved.
- The staging feature switch is reported as disabled. The Node persistence switch is also disabled unless `GFLEET_GEOFENCE_API_ENABLED=true` and `GFLEET_ENV=staging` are both set.
- No Flutter customer source, Tracksolid credentials, provider API contract, or verified incident/outbox schema is present in this checkout.

## Local architecture and API contract

The production editor path (`REACT_APP_DEMO_MODE=false`) reads saved assignments over Node and never consults browser demo storage. Its demo path retains the session-only assignments and synthetic simulator. In both paths coordinates are kept as GeoJSON order `[longitude, latitude]`; circles use `{type:"circle", kind, center:{latitude,longitude}, radiusMeters}`.

The server verifies the caller's Supabase bearer token and linked active `USERS` staff/admin profile, applies request validation, and invokes the existing RPC using the caller JWT and public anon/publishable key. It does not use a service-role key. API failures are sanitized and do not switch to demo data.

| Request | RPC | Body / response |
|---|---|---|
| `GET /api/geofences?vehicle_id=<uuid>` | `gfleet_geofence_list` | `200 {success:true,data:[...]}` |
| `POST /api/geofences` | `gfleet_geofence_create` | `{vehicle_id,name,geometry,description?,active?}`; `201 {success:true,data:...}` |
| `PUT /api/geofences/:id` | `gfleet_geofence_update` | `{name,geometry,description?,active?}`; `200 {success:true,data:...}` |
| `POST /api/geofences/:id/archive` | `gfleet_geofence_archive` | Empty JSON object; `200 {success:true,data:...}` |

Create has no caller-controlled actor or association field on update. Create/archive atomicity, exactly one vehicle assignment, database authorization, and audit actor identity depend on the installed RPC definitions described in the supplied staging baseline; the local repo does not contain their SQL definitions to independently inspect.

## GPS and incident flow

`server/geofence/telemetryContract.cjs` defines a provider-neutral normalized observation and source selector. Trusted vehicle UUID, source/provider, device identifier, receipt time, and simulation status come from server-side adapter context. The selector prefers fresh tracker points, permits mobile fallback only when assignment, active booking, and trip-location consent have already been verified, marks phone locations provisional, and requires repeated tracker observations before switching back.

The existing `GeofenceEngine` remains provider-neutral and now rejects poor reported accuracy and implausible tracker/mobile jumps. Confirmed phone-origin incidents are marked provisional. The Phase A dispatcher remains mock-only, in-memory, and explicitly DEMO. It is not wired to database events or real notifications.

`DurableGeofenceProcessor` maps only confirmed boundary entry/exit transitions and incident create/confirm/resolve actions to one atomic RPC payload. Its idempotency key includes trusted source, source-device ID, vehicle, geofence, event type, and source event ID; a retry after an RPC error reuses the pending payload. A separate server-only service-role transport refuses non-staging targets and is not reachable through an HTTP route. No real telemetry provider currently calls this processor, so there is no live or customer-supplied ingestion route.

`docs/GFLEET_PHASE_B3_STAGING_MIGRATION.sql` extends `GEOFENCE_EVENTS`, `FLEET_ALERTS`, and `NOTIFICATIONS` with nullable legacy-compatible idempotency/source fields, geofence association and provisional classification, partial unique indexes, transaction-scoped incident serialization, staff-only acknowledgement/list RPCs, a worker-only transaction RPC, and an RLS-protected FCM outbox. It does not change `BOOKINGS` or turn on either feature switch. The SQL remains review-only; no database command was run.

When both local staging API and database switches are enabled after approval, `GET /api/alerts` merges geofence incidents into existing staff alerts, `GET /api/geofence-incidents?status=open|acknowledged|resolved` lists durable incidents, and `POST /api/geofence-incidents/:id/acknowledge` records an authenticated staff/admin acknowledgement. Acknowledgement does not resolve an incident. Resolution is worker-driven after a tracker-confirmed return. The existing Alerts detail view displays geofence, violation, severity, coordinates, observed time, source, provisional state, status, acknowledgement, and resolution metadata. Demo records remain in browser demo storage and never call the durable acknowledgement route.

See [Phase B3 API and security contract](GFLEET_PHASE_B3_API.md) for request/response details and worker trust boundaries.

Customer in-app notifications are written only when exactly one active, unreturned booking matches the vehicle and its customer profile is active. Retry-safe keys prevent duplicate notifications. A customer notification creates a pending outbox row; no push sender is installed and no FCM delivery is claimed.

## Flutter integration contract

The future Flutter client should submit an authenticated location observation with `sourceEventId`, latitude/longitude, observed timestamp, and optional speed, heading, and accuracy. The backend must derive the customer from Auth, verify an active booking assigned to the vehicle and explicit trip-sharing consent, and bind the device identifier itself. It must ignore client-supplied vehicle, booking, provider, source-device, and simulation claims. Location sharing must stop when the booking ends or consent is withdrawn. An authenticated incident detail endpoint must re-check ownership before returning detail. FCM device tokens and service credentials must remain server-side; no simulator event may reach push delivery.

## Status by feature

| Area | State |
|---|---|
| Geometry engine, confirmed crossings, acknowledgement/return model | Complete in-memory; regression tests cover main transitions |
| Staff/admin protected geofence CRUD route contract | Implemented locally; disabled by default; staging RPC behavior not exercised |
| Real staff editor path and persisted CRUD calls | Implemented locally; awaits both feature switches and staging verification |
| Demo isolation and map/editor behavior | Complete; remains labeled synthetic and session-local |
| Provider-neutral telemetry contract and source-selection logic | Implemented and unit-tested; no real provider adapter or authenticated ingestion route |
| Persistent event/incident RPC and staging migration | Implemented locally for review; not applied or connected to a live worker |
| Durable incident Alerts integration | Implemented locally behind both switches; staff list/ack routes remain unexercised against Supabase |
| Customer notifications and outbox | In-app notification/outbox transaction prepared; external delivery worker and FCM integration remain absent |
| Tracksolid/Traccar live ingestion | Externally blocked by missing authorized provider contract/credentials |
| Flutter GPS consent and FCM integration | Externally blocked because mobile source and FCM registration/credentials are unavailable |

## Staging procedure and rollback

1. Keep production untouched. Run `docs/GFLEET_PHASE_B3_PREFLIGHT.sql` and the catalog query in `docs/GFLEET_GEOFENCE_STAGING_CATALOG.sql` only in the selected staging project; inspect installed RPCs and existing booking exclusion constraints before reviewing the migration.
2. Review `docs/GFLEET_PHASE_B3_STAGING_MIGRATION.sql` and its assumptions against the returned catalog. Do not enable switches or run the migration until its exact staging target and SQL are approved.
3. After an approved application, run `docs/GFLEET_PHASE_B3_POSTFLIGHT.sql` read-only. Keep both switches false unless a separate controlled test window is approved.
4. Operational rollback is feature-switch-off only. See `docs/GFLEET_PHASE_B3_ROLLBACK.md`; dropping added metadata requires an export and separate inverse migration review.

No staging commands or mutations have been executed in this pass. The service-role worker, database RPC behavior, active-booking recipient cases, concurrent transactions, restart recovery, and two-staff acknowledgement behavior have not been exercised against a real staging database.

## Evidence checklist for capstone defense

- Show the Demo banner and synthetic notification label, then show that demo records disappear on a new session/API reset.
- In staging, show a staff account creating a polygon and circle, changing permitted/restricted type and active status, refreshing, and seeing the same records.
- Show a second active staff session retrieving the same assignment; show customer, inactive staff, and anonymous denials.
- Show a valid polygon in OSM, coordinates in `[longitude,latitude]` storage order, and invalid self-crossing/radius feedback.
- Using synthetic test observations only, capture confirmed crossing, one event/incident, staff acknowledgement without resolution, confirmed return, and retained history.
- Show source labels and provisional classification for authorized phone fallback, then tracker resumption after the confirmation count.
- Show outbox retry/deduplication and customer recipient verification before any real FCM test. Until then, show only the labeled mock preview.
- Do not present simulator samples as live GV25/Tracksolid data.
