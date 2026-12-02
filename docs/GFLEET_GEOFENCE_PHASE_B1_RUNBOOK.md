# G-FLEET Geofence Phase B1 — Manual Implementation Handoff

Source baseline: user-supplied `CAPSTONE-CAR-RENTAL.zip`, December 2, 2026.

## Scope delivered

This is an incremental patch against the *existing* Geofences page and Phase A demo. It does not replace the existing geofence engine, alter the Node API, or add any database write.

- Make simulator initialization sequential: verify availability before configuring it. Failed availability checks leave the DEMO controls disabled.
- Ignore out-of-date simulator responses when the selected vehicle changes or a newer configuration request starts.
- Do not reinitialize an in-progress demo on coordinate-only updates to the same vehicle.
- Reject strict self-crossing polygons and >199 vertices at edit time, consistent with the current backend's geometry contract. (Full geometry validation still belongs on the backend.)
- Add explicit confirmation before deleting a browser-session geofence assignment.
- Preserve the correct radius when editing an existing circular geofence.
- Extend the existing React tests for these behaviors.

## Verified in isolated ZIP copy

- `node node_modules/react-scripts/bin/react-scripts.js test --watchAll=false --silent`: 5 suites, 20 tests passed.
- `node --test server/geofence/geofencePhaseA.test.cjs`: 12 tests passed.
- `CI=true node node_modules/react-scripts/bin/react-scripts.js build`: compiled successfully.

Windows commands from project root:

```powershell
npm test -- --watchAll=false
node --test server/geofence/geofencePhaseA.test.cjs
$env:CI = "true"
npm run build
Remove-Item Env:CI
```

## Patch installation

1. Back up the existing `src/pages/Geofences.jsx`, `src/pages/Geofences.css`, and `src/pages/Geofences.test.jsx`. Their local versions may have changed since this ZIP was uploaded.
2. From the project root, inspect with `git diff -- src/pages/Geofences.jsx src/pages/Geofences.css src/pages/Geofences.test.jsx`.
3. Run `git apply --check "C:\\path\\to\\GFLEET_geofence_phase_B1.patch"`. The check must pass before applying.
4. Run `git apply "C:\\path\\to\\GFLEET_geofence_phase_B1.patch"`; it applies only the three changed frontend files and two new documentation files.
5. Run the tests above. Review `git diff` before committing. Do not commit `.env*` or private identifiers.
6. If the check fails, do not force patch application or replace your current files. Compare the supplied patch with newer local edits and merge intentionally.

## Security and functional boundary

All assigned areas are still browser-session DEMO data (`src/services/geofenceDemoStore.js`). DEMO incidents, GPS points, customer IDs, and dispatches remain isolated and synthetic. The existing simulator API stays disabled by default and in production. Nothing here is connected to Tracksolid, GV25, Traccar, live booking ownership, Supabase geofence persistence, or Firebase push notifications.

## Phase B2 — reviewed Supabase persistence (not implemented here)

1. Run `docs/GFLEET_GEOFENCE_STAGING_CATALOG.sql` **read-only in staging** and collect the output without actual rows, keys, customer details, or credentials.
2. Verify exact structures and RLS/grants for `GEOFENCE`, `GEOFENCE_VEHICLES`, `GEOFENCE_EVENTS`, `FLEET_ALERTS`, `NOTIFICATIONS`, `VEHICLE`, `BOOKINGS`, `TELEMETRY_LOGS`.
3. Design secure API reads/writes with auth verified on the server; only admin/staff can assign and edit geofences. Do not have the client directly write an arbitrary vehicle/geofence association.
4. Agree on how geometry is persisted and serialized (GeoJSON `[longitude, latitude]`, circle center/radius meters), transaction semantics, validation, assignment limits, soft delete/active status and audit records.
5. Implement approved **staging-only** migrations, then test RLS and cross-role isolation before changing the UI's assignment store to API calls.
6. After the trusted GPS ingestion and tracker/mobile selector exist, feed the authoritative server geofence engine only selected, validated positions. Mark phone-derived locations and incidents provisional as specified in the dual-source design. Do not send live push notifications from the simulator.

The phase-B2 system must continue working with zero provider-specific assumptions inside the geofence engine.
