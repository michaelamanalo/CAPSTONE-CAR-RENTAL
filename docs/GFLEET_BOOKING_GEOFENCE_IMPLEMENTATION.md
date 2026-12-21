# G-FLEET booking geofence integration

## Current architecture and changes

Booking transitions continue through the authenticated Node API and existing Supabase booking RPCs. The geofence engine remains reusable and now evaluates GeoJSON Polygon and MultiPolygon boundaries, including holes and covered boundaries. Booking Management has a staff-only assignment panel on approved bookings. The geofence feature status controls pickup UI readiness: when off, existing pickup remains available; when on, the pickup RPC requires a ready booking assignment atomically.

Search is an explicit form submission, never autocomplete. The backend adapter asks a configured Nominatim-compatible search endpoint for `polygon_geojson`, address details, and administrative tags. Search results must be administrative Polygon/MultiPolygon features with coordinate ranges, valid ring topology, a country, and a stable OSM node/way/relation identifier. The staging service registers validated canonical candidates through a staging-only service_role RPC. The browser submits only the returned candidate ID; the assignment RPC reads the saved geometry snapshot from the protected candidate record. Boundary previews and saved assignments use OpenStreetMap tiles and attribution.

The review-only SQL adds `BOOKING_GEOFENCE_ASSIGNMENTS` and `BOOKING_GEOFENCE_EVENTS`, preserving snapshots and assignment history without changing legacy vehicle-level geofence rows, `GEOFENCE_EVENTS.geofence_id`, or the booking enum. Pickup, return, and cancellation wrappers retain the existing transition RPC as the owner of authorization, status, eligibility, history, timestamps, return values, and audit behavior while updating assignment lifecycle state in the same transaction.

## Provider setup and Bukidnon

Boundary search is disabled unless all three settings are supplied: `GFLEET_BOUNDARY_SEARCH_ENABLED=true`, an HTTPS `GFLEET_BOUNDARY_SEARCH_URL`, and an identifying `GFLEET_BOUNDARY_USER_AGENT`. A public Nominatim deployment is not the production default. Use a hosted instance the fleet operator is permitted to query (or a contracted provider), with shared caching/rate limiting if the API runs on multiple instances. The current process-local cache lasts one day and the process-local request limiter allows at most one provider request per second; candidate verification uses expiring database records, so it works across API instances without sharing process memory.

OpenStreetMap Philippines mapping conventions classify provinces at administrative level 4. OpenStreetMap's Northern Mindanao page lists Bukidnon as province relation 48393. A search result is accepted as Bukidnon Province only when the provider returns the `Bukidnon` administrative feature, country `Philippines`, and level `4`; the runtime does not hard-code or fabricate that boundary. The live public Nominatim endpoint was not reachable for verification during implementation, so actual provider geometry availability must be confirmed against the configured provider before enabling assignment.

## Database state and operational limits

The staging owner confirmed that pickup, return, and cancel remain thin wrappers around the existing private transition helper. The SQL preflight now checks those exact definitions plus the reviewed constraints and grants, but this workspace did not query the live catalog or migration ledger. Therefore `docs/GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql` remains review-only and unexecuted. Its feature setting starts false and does not change the existing booking engine setting. See `docs/GFLEET_BOOKING_GEOFENCE_COMPATIBILITY.md` for the compatibility report and staging-only dry-run/test instructions.

No real Tracksolid/Traccar adapter or authenticated telemetry ingestion route exists in this checkout. A separate GPS worker heartbeat is required before the feature switch can be enabled; the returned `gps_monitoring_operational` status becomes false if the worker stops reporting ready. The active booking panel distinguishes a fresh worker heartbeat from vehicle-specific location/freshness, which remains unverified until a tracker observation arrives. The existing GPS route history remains separate and keeps its source limitations. Durable booking-specific telemetry ingestion must associate worker observations/events/alerts with the active assignment before a breach can be claimed. The existing Alerts page already distinguishes `alert_type=geofence` from emergency/SOS alerts; no SOS semantics are changed.

## Safe activation sequence

1. Run the rollback dry-run in `docs/GFLEET_BOOKING_GEOFENCE_COMPATIBILITY.md` against an isolated staging clone; it strips the migration-owned transaction delimiters and rolls back its own transaction.
2. Run the disposable-clone SQL lifecycle suite and the two-session assignment race; destroy the clone afterward.
3. Confirm the read-only staging catalog, exact booking RPC definitions/grants, and migration ledger independently before any deployment approval.
4. Review and separately deploy the SQL from `docs/GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql`; do not change the existing booking engine switch.
5. Configure an approved boundary provider and identifying User-Agent. Configure the matching staging service-role credential only in the server environment.
6. Integrate a trusted GPS worker that sends readiness heartbeat and booking events with the active assignment and matching booking vehicle.
7. Activate the geofence switch separately only after the worker is operational. Approved bookings without assignments require staff assignment before pickup after enablement.
