# G-FLEET Booking Management Design

## Intent

Build an accessible five-tab staff booking workspace inside the existing G-FLEET application. It should let staff review booking states, perform the transaction engine's supported actions, and see customer and booking history without exposing protected customer records or manufacturing unavailable data.

## Goals

- Add the existing `/bookings` route to the sidebar immediately after Vehicles.
- Replace the read-only page with tabs for Booking Requests, Add Walk-in Booking, Confirmed Bookings, Currently Renting, and Booking History.
- Reuse the current shell, brand tokens, authenticated API helper, and existing booking transaction endpoints/RPCs.
- Support pagination, search, details, action confirmations, loading/error/empty states, and accessible keyboard navigation.
- Use server-calculated totals and timestamps, preserve exact booking statuses, and display overdue as a derived label only.
- Provide a review-only, least-privilege database/API proposal for staff booking details and existing-customer walk-in bookings.
- Keep unsupported customer account creation and staff-assisted booking submission visibly disabled until the corresponding approved database path exists.

## Non-goals and anti-goals

- Do not replace the existing transaction engine or write booking rows directly from Node or React.
- Do not change the booking enum, existing exclusion constraint, customer-owned creation RPC, or existing booking IDs.
- Do not use customer-supplied/Auth-missing identities, shared credentials, an app service role, or direct RLS grants to expose customer profiles.
- Do not make a walk-in UI appear to save when no authorized RPC is installed.
- Do not apply a migration, enable either booking switch, write staging records, or change production.
- Do not invent customer contact data, vehicle details, timestamps, reasons, or audit entries.

## Repository findings

- `src/pages/Bookings.jsx` already renders a read-only booking list and detail dialog; `App.js` already maps `/bookings` to it. The sidebar currently omits the route.
- The current `getBookings()` helper fetches only the first 100 rows. The Node list endpoint supports bounded `limit`, `offset`, and one status filter, and returns only booking/customer/vehicle IDs, scheduled dates, total, status, and created time.
- Node already exposes caller-JWT protected approve, reject, cancel, pickup, return, and availability operations. `202611110001_booking_transaction_engine.sql` owns state transitions, availability exclusion, server-side pricing, history/audit writes, and create idempotency.
- Booking mutations require both the Node flag `BOOKING_ENGINE_ENABLED` and the database flag `private.gfleet_booking_engine_settings.enabled`; the database flag defaults false.
- The current reviewed RLS policy permits staff to read booking rows but intentionally limits staff reads of `USERS` to admin/staff profiles. Customer contact fields therefore cannot safely be joined through a direct staff PostgREST query.
- The booking transaction migration verifies `actual_pickup_at`, `actual_return_at`, `rejection_reason`, `cancellation_reason`, and status-history fields. Its transition RPC response does not include those detail fields.
- There is no customer lookup, Auth-user provisioning, or staff-assisted booking RPC. The detailed brief was attached as text; no screenshot image was present in the attachment folder.

## Approaches considered

1. **Build only on the existing list and mutation routes.** This is the smallest change and keeps all reads on current contracts, but cannot show customer names/contact details, actual pickup/return, reasons, or status history. Walk-in search and submit must remain unavailable.
2. **Use the existing transaction routes and add narrow staff read/assisted-booking RPC proposals.** A staff-only list/detail/search set returns only necessary fields; a separate staff create RPC rechecks a selected active customer and creates a Pending booking using database rate and availability rules. This meets the page requirements while leaving unreviewed DB work disabled. **Selected** because the existing row policies correctly prevent customer PII exposure and existing transaction RPCs must remain authoritative.
3. **Broaden direct `authenticated` reads on `USERS` and history tables.** This avoids RPC work but widens customer PII access and contradicts the current RLS policy. Rejected.

## Selected design

The page uses a local tab state and stable filter/search state. Booking Requests maps to `Pending`, Confirmed Bookings to `Approved`, Currently Renting to `Active`, and Booking History to `Completed` and `Cancelled`. Status transitions stay explicit buttons and are displayed only on eligible statuses. Mutations call the existing Node routes, disable the submitted action while pending, show mapped conflicts/errors, then reload the affected list page without resetting the current tab or filters. Failed requests retain the row and show a retryable error. Booking data stays read-only in demo mode.

List loading uses pages within the server's 100-row limit, with server-side status selection and UI-side search on the loaded page. History offers All/Completed/Cancelled plus date, customer, and vehicle filters. Search/filter results state the loaded range so staff do not mistake a single page for the full database. Search across all pages is not claimed unless the staff list RPC supports it.

The safe detail/API extension is a review-only database proposal, not executable work in this task. It defines staff-authenticated RPCs for: (a) a paginated staff booking list with a safe customer/vehicle projection, (b) one booking detail with actual pickup/return, rejection/cancellation reason, and status history, (c) a bounded active-customer search over name/phone/email, and (d) staff-assisted creation for a selected existing active customer. Every RPC derives staff identity from `auth.uid()`, checks the linked active profile and role, keeps direct table writes revoked, and returns a minimized projection. The staff create operation accepts only a selected customer profile ID, vehicle, local interval, and idempotency key; it re-resolves the customer as active `customer`, derives actor and rate in PostgreSQL, uses existing eligibility/exclusion rules, creates only `Pending`, and writes status history/audit atomically. Node routes forward caller JWTs and reject unknown body fields. No Auth account creation is provided.

Until that proposal is approved and installed, the page falls back to the existing narrow booking list and displays “Customer details unavailable” when there is no verified name/contact data. Actual times, reasons, and history show “Not available” rather than guessed values. Existing-customer search and the walk-in submit action remain disabled with an explanation that the staff RPC is pending review. A new-customer registration form may collect no live submission: without a safe Auth provisioning path, account registration stays disabled.

An engine-status endpoint/RPC reports whether both booking switches permit mutations. If either is off, transition buttons and walk-in submission are disabled and the page explains the disabled engine state. Mutations remain double-checked by the existing booking RPCs. Availability is advisory only. Date inputs are converted to the exact `YYYY-MM-DDTHH:mm:ss` Asia/Manila local form accepted by Node, with no implicit browser UTC conversion; the database computes amount and timestamps.

The established booking conflict API error is rendered as: “This vehicle is no longer available for the selected rental period.” Other errors use safe mapped API messages. Rejection requires a reason; staff cancellation has an optional reason; pickup/return timestamps come only from PostgreSQL. Completed and Cancelled rows are read-only. No rental extension or penalty behavior is introduced.

## Existing contracts and proposed API

Existing transition routes remain unchanged:

- `POST /api/bookings/:id/approve`
- `POST /api/bookings/:id/reject` with `{reason}`
- `POST /api/bookings/:id/cancel` with optional `{reason}`
- `POST /api/bookings/:id/pickup`
- `POST /api/bookings/:id/return`
- `GET /api/vehicles/:vehicleId/availability?start_date=&end_date=`

The existing `GET /api/bookings?limit=&offset=&status=` remains response-compatible for current consumers. Proposed staff routes use the verified caller JWT and expose only their defined projections:

- `GET /api/staff/bookings?limit=&offset=&status=&search=` for list pages.
- `GET /api/staff/bookings/:id` for authorized details/history.
- `GET /api/staff/customers?search=` for bounded existing-customer matching.
- `POST /api/staff/bookings` with `{customer_id,vehicle_id,start_date,end_date}` plus `Idempotency-Key`; all other fields are rejected. The database revalidates the selected profile.
- `GET /api/booking-engine/status` for a non-mutating status response containing Node/database enablement and whether staff RPCs are installed.

These new routes call proposed staff-scoped RPCs. They fail closed if the migration is absent; no service-role path is introduced.

## Visual behavior and accessibility

Use the existing dark navy sidebar, red G-FLEET accent, `PageHeader`, white/light-gray cards, and existing typography. Do not reproduce the absent screenshot's color system. Tabs use `role=tablist`, `role=tab`, `aria-selected`, roving arrow-key focus, and associated tabpanels. Buttons and form controls have visible focus and approximately 44px targets. Detail views use the existing native dialog pattern on desktop and become full-width stacked content on narrow screens. Search, filters, page controls, confirmations, disabled states, and errors have labels and live status announcements.

## Verification boundaries

Automated tests cover tab/status mapping, accessible tab keyboard behavior, mutation routing/auth/payloads, retry key stability, conflict handling, duplicate-click prevention, blocked walk-in, empty/loading/error/disabled states, and regression compatibility. Static tests inspect the review-only SQL proposal. They do not prove PostgreSQL execution or live RLS/grants. No staging migration or integration test runs until an owner reviews and approves the SQL and supplies authorized staging accounts.
