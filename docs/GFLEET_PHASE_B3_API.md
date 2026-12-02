# G-FLEET Phase B3 API and security contract

All Phase B3 API operations are disabled unless `GFLEET_GEOFENCE_API_ENABLED=true` and `GFLEET_ENV=staging`. The database RPCs also require the existing geofence database setting to be enabled. Both switches remain off in this workspace. These routes use caller JWTs and the configured public anon/publishable key; the server-only telemetry worker uses a separate staging service-role JWT and has no HTTP endpoint.

## Staff routes

| Request | Authorization | Response / behavior |
|---|---|---|
| `GET /api/alerts?limit=100&offset=0` | Active linked admin/staff profile | Existing emergency alerts plus durable geofence incidents, newest first. Geofence fields are included in the same response rows. |
| `GET /api/geofence-incidents?status=open\|acknowledged\|resolved` | Active linked admin/staff profile | `{success:true,data:[...]}`. Omit `status` to include history. |
| `POST /api/geofence-incidents/:alert_id/acknowledge` | Active linked admin/staff profile | `{success:true,data:{alert_id,status,acknowledged_by,acknowledged_at,...}}`. Empty JSON object body. Acknowledgement never resolves the physical violation. |

The caller JWT is verified at `/auth/v1/user`, linked to exactly one active `USERS.auth_user_id`, and checked for staff/admin role before the staff RPC is called. The database derives `acknowledged_by` from `auth.uid()` and checks the linked core role again. Customers and anonymous callers cannot list or acknowledge incidents. Database grants remain revoked for direct authenticated table writes.

## Worker contract

`server/geofence/telemetryContract.cjs` accepts only server-supplied vehicle, provider, device, and simulation context. A trusted adapter calls `DurableGeofenceProcessor.process({observation,geofences})` after vehicle assignment and fallback booking/consent checks. Simulated observations are rejected. Confirmed `entry`/`exit` events and incident lifecycle changes are sent together through `gfleet_geofence_process_observation(jsonb)`, one transaction RPC. The DB rechecks active vehicle/geofence assignment, event type, worker JWT role, and both feature switches.

Idempotency identity hashes source, source-device ID, vehicle ID, geofence ID, transition type, and the source occurrence ID. Replays are ignored by partial unique event and alert indexes. A vehicle-wide partial unique active-incident index plus transaction advisory lock prevents concurrent workers from opening duplicate active geofence incidents; the alert keeps the violation type and geofence association so history distinguishes later incidents. A restarted worker loads active incidents from `gfleet_geofence_worker_active_incidents()` before processing so confirmed tracker returns can resolve an existing durable incident.

Customer in-app notification recipients are selected inside the transaction only when exactly one `Active` booking with no actual return exists for the vehicle and its customer `USERS` profile is active. Ambiguous or missing bookings fail closed. `NOTIFICATIONS.user_id` uses `USERS.user_id`. The customer notification and pending FCM outbox row are idempotent; no delivery worker, FCM credentials, or Flutter registration are present, so push delivery is not implemented or claimed.

## Staging-only files

- [Preflight SQL](GFLEET_PHASE_B3_PREFLIGHT.sql) is read-only.
- [Migration SQL](GFLEET_PHASE_B3_STAGING_MIGRATION.sql) is review-only and must not be run before staging catalog review and approval.
- [Postflight SQL](GFLEET_PHASE_B3_POSTFLIGHT.sql) is read-only.
- [Rollback instructions](GFLEET_PHASE_B3_ROLLBACK.md) preserve history by default and require separate review before dropping added fields.

No provider adapter currently feeds the worker, no database RPC has been executed locally or in staging, and the service-role transport has only unit-test coverage. Staging concurrency, RPC syntax/permissions, actual profile/booking schema compatibility, and two-staff lifecycle tests remain required before enabling the feature.
