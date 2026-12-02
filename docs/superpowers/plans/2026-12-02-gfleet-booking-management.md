# G-FLEET Booking Management Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver a five-tab staff booking workspace using the existing transactional booking engine and a review-only proposal for missing staff-scoped reads and assisted bookings.

**Architecture:** React keeps tab/filter state locally and talks through reusable functions in `src/services/api.js`. Existing Node transition routes and PostgreSQL RPCs remain authoritative. New staff list/detail/customer-search/status/assisted-create routes forward the caller JWT to narrowly scoped proposed RPCs; the SQL stays under `docs/`, is never applied, and the UI disables those dependent capabilities until the database switches and RPC contract are available.

**Tech Stack:** React 19, React Router 6, Node built-in HTTP server, Supabase Auth JWT/PostgREST RPC, PostgreSQL PL/pgSQL, Jest/Testing Library, Node test runner.

**Spec:** `docs/superpowers/specs/2026-12-02-gfleet-booking-management-design.md`

## Global Constraints

- Preserve the existing G-FLEET shell, routes, authenticated API helper, booking RPCs, booking IDs, and status enum.
- Only use status values `Pending`, `Approved`, `Active`, `Completed`, and `Cancelled`.
- Never accept client price, status, actor, actual pickup/return timestamp, Auth ID, or arbitrary account creation data.
- Use exact Asia/Manila local timestamps `YYYY-MM-DDTHH:mm:ss`; the database calculates duration/total and actual timestamps.
- Both `BOOKING_ENGINE_ENABLED` and the database engine flag remain unchanged and disabled unless already configured; do not run SQL or staging tests.
- No customer `USERS` PII through direct staff PostgREST reads; use only minimized staff-scoped RPC responses.
- No service-role key in React or the ordinary Node API path.
- Walk-in customer account registration remains disabled; staff booking write remains unavailable until an approved RPC migration is installed.
- Preserve all existing uncommitted work.

## Review Focus

- Customer PII is unavailable or a staff RPC is missing: keep unavailable fields explicit and fail closed; cover RPC errors and customer/anonymous denial in Task 2 and Task 5.
- A mutation conflicts, is stale, or returns `BOOKING_ENGINE_DISABLED`: preserve the row, show mapped error, prevent repeat submits, and keep actions disabled; cover in Task 2 and Task 5.
- A request times out after creation: retain the same idempotency key for retry; cover in Task 3 and Task 5.
- More than 100 rows and mixed terminal statuses: status/date/search filters and pagination must not silently imply a full result; cover in Task 4.
- Browser timezone conversion, narrow screens, and keyboard-only tab navigation: preserve local Manila time and usable layout; cover in Task 4 and Task 5.

---

### Task 1: Staff RPC proposal and migration contract tests

**Files:**
- Create: `docs/BOOKING_MANAGEMENT_STAFF_RPC_PROPOSAL.sql`
- Create: `server.booking-management.test.cjs`
- Modify: `package.json`

**Interfaces:**
- The proposal defines `gfleet_booking_engine_status()`, `gfleet_booking_staff_list(...)`, `gfleet_booking_staff_detail(uuid)`, `gfleet_booking_customer_search(text)`, and `gfleet_booking_create_staff(uuid,uuid,timestamp,timestamp,text)`.
- RPC responses use `{enabled,staff_rpcs_ready}` for status; `{bookings,total_count}` for list; `{booking,customer,vehicle,status_history}` for details; `{customers}` for search; and `{replayed,booking}` for create.

- [ ] Write static tests requiring fixed search paths, authenticated staff actor derivation, narrow output projections, no direct-write grants, database-derived rate/actor/status, idempotency, existing overlap helper/constraint preservation, and no setting update.
- [ ] Run `node --test server.booking-management.test.cjs`; verify expected failure because the proposal is absent.
- [ ] Write the review-only additive SQL proposal in `docs/`, including preflight guards and explicit revokes/grants. Keep existing migration files unchanged; do not run the proposal.
- [ ] Re-run the static test and verify it passes.

### Task 2: Protected staff API contracts

**Files:**
- Modify: `server.js`
- Modify: `server.booking-management.test.cjs`
- Modify: `server.booking.test.cjs` only if shared booking error assertions need updating

**Interfaces:**
- `GET /api/booking-engine/status`
- `GET /api/staff/bookings?limit=&offset=&status=&search=&date_from=&date_to=&customer_id=&vehicle_id=`
- `GET /api/staff/bookings/:bookingId`
- `GET /api/staff/customers?search=`
- `POST /api/staff/bookings` with only `customer_id,vehicle_id,start_date,end_date` and an `Idempotency-Key` header.
- Existing `POST /api/bookings/:id/{approve,reject,cancel,pickup,return}` and availability routes remain in place and continue using their current RPCs.

- [ ] Add failing route tests for authentication/role checks, status-to-RPC mapping, bounded pagination, allowed filters, safe projections, blocked arbitrary body fields, idempotency header, Node/DB disabled errors, and conflict wording.
- [ ] Run `node --test server.booking-management.test.cjs` and verify the new routes fail before implementation.
- [ ] Add explicit staff actor checks and a narrow `bookingRpc` call for each proposed RPC. Never query customer `USERS` rows directly from a staff bearer token.
- [ ] Map `GFLEET_VEHICLE_UNAVAILABLE` to “This vehicle is no longer available for the selected rental period.” Keep other database errors sanitized.
- [ ] Re-run focused route tests, then `node --test server.booking.test.cjs server.booking-management.test.cjs`.

### Task 3: Reusable API and booking normalization

**Files:**
- Modify: `src/services/api.js`
- Modify: `src/services/normalize.js`
- Create: `src/services/bookingApi.test.js`

**Interfaces:**
- `getBookings({limit,offset,status})`, `getStaffBookings(filters)`, `getStaffBookingDetails(id)`, `searchBookingCustomers(search)`, `getBookingEngineStatus()`, `createStaffBooking(payload,idempotencyKey)`, `getVehicleAvailability(vehicleId,start,end)`, and named action functions for approve/reject/cancel/pickup/return.
- `normalizeBooking(row)` retains existing fields and adds only verified optional fields: customer contact, vehicle display, actual pickup/return, reason, and status history.

- [ ] Add tests for request paths/methods, caller JWT forwarding, allowlisted request bodies, idempotency header stability, network/error response handling, demo-mode no-write behavior, and field normalization without fabricated values.
- [ ] Run the focused Jest test and confirm missing exports/behavior fail.
- [ ] Implement the named API helpers using the existing request mechanisms. Allow header overrides in the authenticated JSON helper without changing existing callers.
- [ ] Re-run the focused Jest test and existing `src/App.test.js`.

### Task 4: Sidebar, tabs, list filters, and pagination

**Files:**
- Modify: `src/components/Sidebar/Sidebar.jsx`
- Modify: `src/pages/Bookings.jsx`
- Modify: `src/pages/Bookings.css`
- Create: `src/pages/Bookings.test.jsx`
- Create: `src/components/Sidebar/Sidebar.test.jsx`

**Interfaces:**
- Tabs, in order: `requests`, `walkIn`, `confirmed`, `renting`, `history`.
- Booking status mapping: `requests → Pending`, `confirmed → Approved`, `renting → Active`, `history → Completed|Cancelled`.
- Page requests staff booking data with `limit <= 100` and `offset`; refreshing a page does not reset selected tab or filters.

- [ ] Add failing React tests for sidebar route ordering/active state, status-to-tab placement, tab keyboard navigation, search and filters, pagination, and loading/empty/error states.
- [ ] Run `npm.cmd test -- --watchAll=false --runTestsByPath src/pages/Bookings.test.jsx src/components/Sidebar/Sidebar.test.jsx`; verify the expected missing UI failures.
- [ ] Insert Bookings immediately after Vehicles. Replace the read-only single list with five semantic tabs, page controls, status badges, searchable result rows, and responsive G-FLEET styling using existing shared components.
- [ ] Preserve tab and filter state during page refresh; display explicit unavailable customer fields when the RPC proposal is not installed.
- [ ] Re-run the focused React tests.

### Task 5: Booking details and existing transaction actions

**Files:**
- Modify: `src/pages/Bookings.jsx`
- Modify: `src/pages/Bookings.css`
- Modify: `src/pages/Bookings.test.jsx`
- Modify: `src/services/bookingApi.test.js`

**Interfaces:**
- `BookingDetailsPanel` displays only server-provided customer, vehicle, dates, amount, actual pickup/return, reasons, and status history.
- Available actions are determined only by status and role: Pending approve/reject/cancel; Approved pickup/staff cancel; Active return; terminal statuses read-only.

- [ ] Add failing UI tests for confirmation dialogs, valid rejection reason, optional cancellation reason, server refresh after success, conflict/disabled/API errors, terminal read-only state, accessible detail dialog, and rapid-click suppression.
- [ ] Run the focused test and verify these behaviors fail before the UI change.
- [ ] Wire actions to existing Node routes. Keep one pending action per booking, preserve selected tab/filter on refresh, show a truthful result only after success, and never set local status before the server response.
- [ ] Render pickup/return from DB fields only and compute overdue only when status is Active and scheduled return is past Manila time.
- [ ] Re-run focused React tests and the existing booking backend suite.

### Task 6: Three-step walk-in UI with blocked submission

**Files:**
- Modify: `src/pages/Bookings.jsx`
- Modify: `src/pages/Bookings.css`
- Modify: `src/pages/Bookings.test.jsx`

**Interfaces:**
- Three steps: Customer Information, Booking Details, Review & Create.
- Existing-customer search uses `searchBookingCustomers`; only an active engine plus installed approved staff RPC enables create. New Auth customer registration is always unavailable in this implementation.
- One stable idempotency key is associated with an unchanged booking attempt and reused after network failure.

- [ ] Add failing tests for step navigation, existing/new customer selection, required-field validation, date/rate/estimate behavior, final Pending review, disabled customer registration, blocked RPC/switch state, no total/status/customer-role injection, and retry key reuse.
- [ ] Run the focused test and verify missing workflow behavior fails.
- [ ] Implement the accessible three-step form. Vehicle data and advisory availability use existing APIs; daily rate comes from vehicle API; submit body excludes amount/status/actor; exact local timestamp format preserves Manila wall time.
- [ ] Keep create disabled and explain the pending staff RPC when the migration is absent or the booking engine is off. Never show a fake success.
- [ ] Re-run the focused React tests.

### Task 7: Documentation and full verification

**Files:**
- Create: `docs/BOOKING_MANAGEMENT_API.md`
- Modify: `docs/GFLEET_GEOFENCE_IMPLEMENTATION_STATUS.md` only if cross-feature status has become stale
- Modify: `package.json` if new test files need inclusion

- [ ] Document existing RPC reuse, proposed staff RPC signatures, route authorization, disabled walk-in/account provisioning, status/price/idempotency behavior, and staging-only review requirements.
- [ ] Run `npm.cmd run test:server` and record complete output/count.
- [ ] Run `npm.cmd test -- --watchAll=false --silent` and record complete output/count.
- [ ] Run `npm.cmd run build` and record exit code/output.
- [ ] Run `git diff --check`; inspect final diff and verify neither booking switch nor SQL database state changed.
- [ ] Report any behavior that remains unverified because the proposed migration is not installed or staging credentials are unavailable.
