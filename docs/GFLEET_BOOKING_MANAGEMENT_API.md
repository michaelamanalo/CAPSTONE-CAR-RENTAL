# G-FLEET Booking Management API

This describes the protected Node routes used by the Booking Management page. Every authenticated request forwards the caller's Supabase JWT; the ordinary Node API does not use a service-role key.

## Existing transaction routes

These routes call the existing booking transaction RPCs and remain protected by the Node booking-engine switch and database switch:

| Method and route | Purpose | Request fields |
| --- | --- | --- |
| `POST /api/bookings/:id/approve` | Approve a Pending request | none |
| `POST /api/bookings/:id/reject` | Reject a Pending request | `{ "reason": "..." }` |
| `POST /api/bookings/:id/cancel` | Cancel an eligible request | optional `{ "reason": "..." }` |
| `POST /api/bookings/:id/pickup` | Record pickup and activate | none |
| `POST /api/bookings/:id/return` | Record return and complete | none |
| `GET /api/vehicles/:id/availability` | Advisory date availability | `start_date`, `end_date` query values |

The database owns status transitions, actual pickup and return timestamps, final total, status history, audit records, and exclusion checks. Vehicle availability is advisory only.

## Staff routes

These routes call RPCs defined in the review proposal at [`20261206000100_staff_booking_management_REVIEW_ONLY.sql`](migration-preparation/20261206000100_staff_booking_management_REVIEW_ONLY.sql). The current project handoff reports these RPCs installed in operational staging, but this checkout has not independently verified the live catalog or migration ledger. Treat the SQL as a compatibility reference, not an instruction to replay it. The API continues to return a safe unavailable response when the deployed status RPC reports the staff RPC set is incomplete.

| Method and route | Purpose |
| --- | --- |
| `GET /api/booking-engine/status` | Reports Node switch, database switch, and staff RPC readiness |
| `GET /api/staff/bookings` | Staff booking list with `limit` (1–100), `offset`, `status`, `search`, date, customer, and vehicle filters |
| `GET /api/staff/bookings/:id` | Minimized booking, customer, vehicle, and status history detail |
| `GET /api/staff/customers?search=` | Bounded active customer lookup |
| `POST /api/staff/customers` | Staff-created walk-in profile, only when `customer_create_ready` is reported |
| `POST /api/staff/bookings` | Staff assisted booking for a selected existing customer |
| `GET /api/bookings/:id/route-history` | Staff route history limited to assigned vehicle and actual rental interval |

Staff creation accepts only `customer_id`, `vehicle_id`, `start_date`, and `end_date`, plus an `Idempotency-Key` header (8–128 safe ASCII characters). The database resolves the active customer, staff actor, price, eligibility, and Pending status in one transaction. New Auth accounts and default credentials are not supported.

## Pagination and errors

All booking list requests are limited to 100 rows. The UI pages by 50, shows a total only when the staff list RPC provides it, and clearly indicates when it is showing a bounded fallback page. `VEHICLE_UNAVAILABLE` maps to: “This vehicle is no longer available for the selected rental period.” Other database errors use sanitized messages.

The staff RPC SQL is a proposal only. Do not apply it or enable either engine switch without schema, security, and owner review. No staging or production data was changed for this implementation.

## Walk-in customer profiles and route history

Walk-in customer creation accepts `name`, `phone_number`, and optional `email`. It calls the separate `gfleet_booking_customer_create` review-proposal RPC. The RPC creates a customer profile with `auth_user_id = NULL`, attributes it to the authenticated staff member in `AUDIT_LOGS`, and does not create or claim an Auth identity. The UI and API remain disabled until the RPC is approved and the status endpoint reports `customer_create_ready: true`. A later Auth account link needs a separate identity-verification operation; matching email or phone is not sufficient.

Route history uses the verified `TELEMETRY_LOGS` projection (`vehicle_id`, `latitude`, `longitude`, `speed`, `timestamp`) and current staff read policy. The endpoint resolves the assigned vehicle and actual pickup/return timestamps through the staff detail RPC. It reads only that vehicle's points from actual pickup through actual return, or through now for an Active booking. Results preserve original timestamps, sort chronologically, validate coordinates, and page at 500 points. No verified GPS source column exists in the repository's projection, so the UI reports `Not recorded`. A booking without pickup has no route. Demo data never supplies GPS route points.

No staging deployment or authenticated browser workflow was available to verify the live project. No staging or production data was changed for this implementation.
