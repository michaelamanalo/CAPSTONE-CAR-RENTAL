# G-FLEET Geofencing Notifications — Phase A

## Scope implemented

Phase A is an isolated, in-memory demo. It adds a reusable boundary engine, a notification dispatcher with mock web and mobile providers, and a DEMO screen for admin/staff and customer notification previews. It does not write to Supabase, load production geofence data, invoke Firebase, or modify booking behavior. The simulator API is available only when `GFLEET_GEOFENCE_SIMULATION_ENABLED=true`, `GFLEET_ENV` is `development` or `staging`, and `NODE_ENV` is not `production`.

The demo uses synthetic `demo-*` identities, a synthetic vehicle, a synthetic active booking association, and a sample service polygon around Malbaybalay. Nothing in the demo represents a verified customer or live GPS reading. Restarting the API or resetting the simulator clears all records.

## Architecture and event flow

```text
Future GPS source (Tracksolid adapter or simulator)
        ↓ normalized GPS point + source + update ID
GeofenceEngine (server authoritative)
        ↓ confirmed transition after consecutive samples
Incident event model (active until confirmed return / authorized resolution)
        ↓
NotificationDispatcher
  ├─ WebNotificationProvider → eligible admin/staff
  └─ MobilePushProvider → only customer on matching Active booking
        ↓
Phase A mock providers and in-memory delivery/event records
```

The simulator walks the same engine and dispatcher as the future ingestion boundary. A permitted-area exit and restricted-area entry have separate violation types. A repeated point, stale/far-future point, invalid coordinate, missing point, older timestamp, or point within the 15-meter sample boundary jitter buffer is ignored. Crossing confirmation currently requires two consecutive samples in the changed state; returning inside requires the same confirmation. These sample settings are for the demo and must be tuned against verified GPS accuracy/cadence before live use.

The event log distinguishes `incident.created`, `notification.queued`, `notification.sent` or `notification.failed`, `incident.acknowledged`, `vehicle.returned`, and `incident.resolved`. Acknowledgement leaves an incident active. Repeated outside GPS does not create another incident or initial notification. Notification idempotency uses incident, event type, channel, and recipient. Mock delivery retries are configurable and in-memory; reminder/escalation configuration is represented but no reminder scheduler runs in Phase A.

## Notification contracts

### Normalized GPS input

`{ vehicleId, geofence, point: { latitude, longitude, timestamp, source, demo }, updateId }`

`source` is expected to become `tracksolid` or another trusted adapter identifier later. Latitude/longitude are range-checked. GeoJSON polygon positions use `[longitude, latitude]`. The Phase A engine accepts polygon rings (including holes) and circles with a center and radius in meters.

### Incident

`{ id, vehicleId, geofenceId, violationType, status, createdAt, coordinates, source, demo, acknowledgedAt }`

Phase A IDs and coordinates are synthetic and memory-only. Event IDs are distinct from notification IDs and incident IDs.

### Dispatcher input and delivery

Input: `{ id, type, incident }` plus candidate `staffRecipients`, an Active booking/customer pair, and vehicle display fields. The dispatcher rechecks roles and active status. Web recipients must be `admin` or `staff`; a mobile recipient must be a `customer` whose ID exactly matches the supplied Active booking's `customerId`. The dispatcher does not query users or bookings in Phase A.

Notification records include `id`, `eventId`, `incidentId`, `eventType`, `channel`, `recipientId`, `title`, `message`, `label: "DEMO"`, `status`, attempts, and mock delivery result. The customer message matches the requested wording. Real app copy can be reviewed with the Flutter team before Phase B.

## Database compatibility report and proposed Phase B integration

The repository references `GEOFENCE`, `GEOFENCE_VEHICLES`, `GEOFENCE_EVENTS`, `FLEET_ALERTS`, `TELEMETRY_LOGS`, `VEHICLE`, `BOOKINGS`, and `USERS`. Repository docs describe a staging baseline, but the checked-in source does not include complete verified column definitions and effective RLS/grants for the geofence/event/alert relationships. The active booking-to-customer relationship and device-token ownership contract also need a staging catalog and policy review. Therefore Phase A intentionally does not issue writes or claim a database schema.

Phase B should inspect `information_schema`, constraints, indexes, triggers, grants, and effective RLS in staging; verify how `BOOKINGS.booking_status='Active'` associates the renter and vehicle; verify the actual geofence geometry representation; and verify the alert foreign-key relationship. Then map the incident model onto existing columns and propose any missing fields as a reviewed migration. Likely data needs (not verified column names) are a unique incident ID, vehicle/geofence references, violation kind, source, event timestamp and coordinates, lifecycle status, acknowledgement actor/time, and return/resolution time. Notification queue/delivery rows need a stable idempotency key, channel, authorized recipient, state, attempt count, provider result, and next retry time. Do not deploy a migration or change RLS until the staging review is approved.

The backend must continue to use the signed-in identity's existing authorization and Supabase RLS. It must not trust a customer ID or vehicle-to-booking association supplied by a client. Staff web events should contain only information authorized for staff; customer messages should not expose detailed coordinates. No production policy, production data, booking RPC, or authentication code was changed for Phase A.

## Frontend changes

The Geofences route now shows an OSM polygon, a synthetic vehicle marker, boundary-step controls, active/acknowledged/resolved incident state, admin/staff web notification previews, and a synthetic customer mobile warning. The page clearly marks all content as DEMO. Its active incident count updates the existing sidebar Alerts indicator. Satellite tiles are not loaded. If the simulator API is disabled, the page reports that and leaves its controls disabled.

## Flutter handoff for Phase B

- Add a notification route carrying an opaque incident ID; after opening, fetch incident details through an authenticated customer endpoint that verifies the current user owns the Active booking.
- Register Firebase Cloud Messaging device tokens through a trusted backend flow and bind them to the authenticated user. Never ship service-account credentials in Flutter or React.
- Handle foreground notifications with a visible in-app warning; request sound/vibration only through platform-supported permission and user settings. FCM delivery and alarm playback are not guaranteed.
- Provide an incident screen with the permitted area, status, “view area” and “contact SGT Car Rentals” actions. Do not put detailed coordinates or private customer data in the push payload.
- Treat push as an alert cue. Fetch the current authorized incident state on open so acknowledged, returned, resolved, and stale incidents are represented accurately.
- Use a server-side idempotency key and delivery tracking. Do not send from the GPS simulator.

## Phase B/C boundaries

Phase B: staging schema/RLS verification; reviewed persistence and delivery queue; secure staff/customer authorization; FCM backend integration; Flutter implementation and staging-device tests. Phase C: a Tracksolid adapter feeds normalized points to the unchanged geofence engine. The engine should remain independent of any specific vendor.

## Tests

`server/geofence/geofencePhaseA.test.cjs` covers polygon coordinates, permitted exits, restricted entries, jitter/crossing confirmation, repeated points, invalid/missing/stale/out-of-order GPS, acknowledgement versus return, recipient role and Active-booking authorization, duplicate notification prevention, mock retries, the complete DEMO flow, disabled/production API lockout, and confirmation that the simulator does not call Supabase.
