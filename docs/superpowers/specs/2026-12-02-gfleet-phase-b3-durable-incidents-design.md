# G-FLEET Phase B3: durable geofence incidents and alerts

## Intent

Persist confirmed vehicle/geofence transitions, incidents, acknowledgements, resolution, and in-app notifications using the existing `GEOFENCE_EVENTS`, `FLEET_ALERTS`, and `NOTIFICATIONS` tables. Reuse the existing engine, protected Node API, and Alerts page. Keep staging changes review-only and both existing geofence feature switches disabled.

## Goals

- Persist one `entry` or `exit` event per confirmed geofence crossing and make retries safe.
- Reuse `FLEET_ALERTS` for active/history, staff acknowledgement, and confirmed return resolution.
- Deduplicate active incidents under concurrent processing while permitting later crossings after resolution.
- Show live and historical geofence incidents in Alerts, with persistent acknowledgement and accurate status/source details.
- Persist staff/customer in-app notifications for eligible recipients; queue mobile delivery without claiming FCM delivery.
- Keep simulated samples out of persistent APIs and tables.

## Non-goals

- Executing staging SQL, enabling either switch, or creating test database records.
- Implementing Tracksolid/Traccar adapters, Flutter consent UI, or FCM delivery.
- Changing booking constraints or unrelated alert behavior.

## Constraints and existing behavior

- Existing staging schema is supplied by the user: `GEOFENCE_EVENTS.event_type` permits `entry|exit`; `FLEET_ALERTS.status` permits `open|acknowledged|resolved`; `NOTIFICATIONS` is an in-app user notification table. Authenticated clients have no direct write privileges and all three tables have RLS.
- `FLEET_ALERTS` currently lacks geofence/source/provisional fields. `GEOFENCE_EVENTS` and `NOTIFICATIONS` lack stable idempotency fields. A review-only SQL proposal must add only these fields, indexes, outbox, and narrowly scoped RPCs.
- The existing Alerts API reads `EMERGENCY_ALERTS`; ordinary acknowledgements remain session-local. The geofence additions must keep existing emergency rows and the booking engine intact.
- The engine must preserve permitted-area union behavior. Phone observations remain provisional and cannot confirm a physical return. Simulator records never enter persistent operations.

## Approaches considered

1. Add parallel incident/event/notification tables. Rejected because the supplied schema already designates `FLEET_ALERTS`, `GEOFENCE_EVENTS`, and `NOTIFICATIONS` for these records, and a second lifecycle would split Alerts history.
2. Write each table from Node with REST calls. Rejected because event, incident, and notification inserts could partially commit and concurrent workers could create duplicates.
3. Extend the existing tables minimally and use a transaction-scoped database RPC for one normalized observation. Selected because it reuses the current data model, centralizes assignment checks and recipient selection, and gives Postgres atomicity plus unique-index concurrency protection.

## Selected design

The engine emits confirmed per-geofence entry/exit transitions separately from the vehicle-level violation result. A reusable backend processor accepts only a normalized observation whose vehicle/source/device context was established server-side. It rejects simulation input, verifies selected active geofence assignments through the RPC, and sends the observation plus all confirmed transitions in one call.

The review migration adds nullable idempotency/source fields for existing rows, a `geofence_id` and source/provisional metadata to `FLEET_ALERTS`, partial unique indexes for non-null observation transition keys and active incidents, notification idempotency, and a small push outbox. Stable transition keys hash source, device, vehicle, geofence, boundary event type, and the confirming source event ID. A later crossing has a different source event ID and remains valid. Active incident uniqueness applies only while status is `open` or `acknowledged`; resolved rows remain historical.

A `service_role`-only processing RPC checks the database geofence switch, active vehicle/geofence ownership, and validated input, then atomically inserts event rows, creates/updates/resolves alerts, stores notifications, and queues eligible push work. Phone-derived alerts are provisional, produce staff notifications only, and cannot resolve an incident. Customer notices require exactly one `Active` booking for the same vehicle with `actual_return_at IS NULL`; ambiguity fails closed for the customer recipient. Authenticated staff/admin RPCs list alerts and acknowledge only open alerts. Resolution is automatic and cannot be set by the acknowledgement route.

The Node server accepts a separate worker JWT from server-only staging configuration; the public anon/publishable key remains used for caller-authenticated staff RPCs. The service key is never bundled for React/Flutter and only the dedicated process RPC is executable by `service_role`. The migration and pre/postflight SQL remain review artifacts in `docs/`, not deployable migration-directory files.

## Alerts behavior

The existing Alerts list merges emergency alerts with durable geofence alerts. Geofence alerts remain in the active list in both `open` and `acknowledged` states until resolved. Details show vehicle, geofence, violation, severity, coordinates, observation time, source, provisional/confirmed state, and acknowledgement/resolution metadata. Acknowledgement calls the protected endpoint and refreshes persisted state. Emergency alert UI behavior is preserved.

## Open verification boundary

Local tests exercise RPC contracts with fakes and static SQL assertions; no live staging transaction can be claimed without executing the separately approved migration and staging verification. The database RPC must be checked against the real installed catalog and function owners before a migration is approved. Tracksolid, Flutter, and FCM remain external integrations.
