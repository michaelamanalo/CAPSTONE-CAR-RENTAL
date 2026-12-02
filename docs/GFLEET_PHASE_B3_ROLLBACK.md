# Phase B3 staging rollback

This is a review runbook. The migration has not been run. Do not use it against production.

1. Stop the staging telemetry worker and set `GFLEET_GEOFENCE_API_ENABLED` to false/unset. Keep `private.gfleet_geofence_settings.enabled=false`. Both switches remain off until a separately approved verification window.
2. Keep the original migration and capture the staging database identifier plus a backup/export of `GEOFENCE_EVENTS`, geofence rows in `FLEET_ALERTS`, geofence rows in `NOTIFICATIONS`, and `GEOFENCE_NOTIFICATION_OUTBOX`. Never delete incident history as part of a routine rollback.
3. The safe operational rollback is feature switch-off only. Existing geofence event and incident history remains queryable and no new worker writes are accepted while the database switch is false.
4. If the schema itself must be removed, use a separately reviewed inverse migration after exporting data. In one transaction, revoke and drop `public.gfleet_geofence_process_observation(jsonb)`, `public.gfleet_geofence_worker_active_incidents()`, `public.gfleet_geofence_incident_list(text)`, `public.gfleet_geofence_incident_acknowledge(uuid)`, and `private.gfleet_geofence_b3_staff_actor()`; then drop the B3 indexes, B3 check constraints, and `GEOFENCE_NOTIFICATION_OUTBOX` only after its rows have been retained elsewhere; finally drop only the B3-added nullable fields from `GEOFENCE_EVENTS`, `FLEET_ALERTS`, and `NOTIFICATIONS`. Do not drop or alter pre-existing columns, rows, policies, booking constraints, or feature settings.
5. Verify the settings still report disabled, the original booking exclusion remains installed, and application/API tests pass before resuming any unrelated staging work.

The inverse DDL is intentionally not bundled as executable SQL: dropping the added columns would permanently remove durable source and incident metadata. A schema rollback therefore needs an explicit data-retention decision and a fresh review of the then-current staging catalog.
