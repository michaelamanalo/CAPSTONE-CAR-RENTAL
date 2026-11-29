# G-FLEET Phase 2.2 — Provisional Booking Rules

**Purpose:** record the proposed rules that a client/product owner must approve before booking mutations are implemented. This document is not a migration or a statement that the rules are live.

## Evidence labels

- **Verified repository fact:** directly visible in tracked code or SQL files.
- **User-supplied database/business fact:** supplied in the project instructions, but not independently confirmed against the live PostgreSQL catalog in this task.
- **Provisional:** proposed rule for approval; do not enforce as production behavior until signed off.
- **Unverified:** requires live catalog or owner confirmation.

## Verified repository facts

- `GET /api/bookings` is the only booking route in [server.js](../server.js). It projects `booking_id, customer_id, vehicle_id, start_date, end_date, total_amount, booking_status, created_at`, applies bounded pagination and optional status filtering, and returns `{success,data,meta}`.
- Authentication verifies the bearer token through Supabase Auth, looks up `USERS` by `auth_user_id`, requires exactly one active linked profile, and uses the database role. Customer reads are filtered by `customer_id = USERS.user_id`. The caller JWT is forwarded with the anon/publishable key.
- There is no booking create, approval, reject, cancel, pickup, return, availability, price calculation, transaction, or idempotency implementation. The existing React booking page is read-only.
- The booking status vocabulary used by the API and migration proposals is `Pending`, `Approved`, `Active`, `Completed`, `Cancelled`. No `Rejected` status is present.
- The repository contains three migration files, including overlapping review RLS proposals. They do not define the full DDL for the booking support tables. Their presence does not prove live application.

See [PHASE_2_1_BOOKING_AUDIT.md](./PHASE_2_1_BOOKING_AUDIT.md) for inspected file inventory and catalog-query requirements.

## Database evidence currently available

**Verified against the live database for this task: none.** No authorized catalog result or live database connection was available, and no SQL was executed. The field/value lists below are supplied schema facts and repository proposal/code evidence, not independent verification of the deployed catalog.

The supplied schema lists booking columns `booking_id`, `customer_id`, `vehicle_id`, `start_date`, `end_date`, `total_amount`, `booking_status`, `created_at`; vehicle fields include `vehicle_id`, `rental_rate_per_day`, `status`, `is_active`, and other descriptive columns; user fields include `user_id`, `auth_user_id`, `role`, `is_active`, and profile data. The supplied booking enum values are as above, and user roles are `admin`, `staff`, `customer`.

The repository's identity migration proposal preflights UUID identity fields and proposes a unique nullable `USERS.auth_user_id` FK to `auth.users(id)`. The RLS proposals include booking SELECT access and no booking INSERT/UPDATE grant or policy. These are schema/design evidence only, not live catalog verification.

Live column types, nullability, defaults, primary/foreign keys, indexes, exclusion constraints, triggers, enum type names, current policies, function definitions, and effective grants remain **unverified** for `BOOKINGS`, `VEHICLE`, `USERS`, `BOOKING_STATUS_HISTORY`, `AUDIT_LOGS`, and `NOTIFICATIONS`. Do not write executable migration SQL until owner-authorized catalog results are reviewed.

## Proposed rules for approval

| Rule | Proposed behavior | Status / dependency |
| --- | --- | --- |
| Business timezone | Interpret user-entered rental dates/times in `Asia/Manila`; store and compare using the actual database type and a single normalized convention. | Provisional. Confirm whether requests are calendar dates or instants and what existing columns store. |
| Interval boundary | Use half-open interval `[start,end)`: start is included, end is excluded. Adjacent bookings ending/starting at the same instant/date do not overlap. | Provisional; validate against existing `start_date`/`end_date` types and business practice. |
| Minimum length | At least one rental day. | Provisional. Define day for SQL `date` versus timestamp input. |
| Price duration | Daily rate multiplied by billable days; any positive partial day rounds up. `total_amount` is computed from trusted database rate and server/database rules. | Provisional. Currency, rounding precision, rate snapshot, fees, taxes, discounts, deposits, and rate changes are unresolved. No payment processing. |
| Availability blocking | `Pending` does not block. Only `Approved` and `Active` block overlapping intervals. `Completed` and `Cancelled` do not block future availability. | Provisional, supplied by user. Must drive both conflict check and any partial exclusion constraint. |
| Reservation create | Authenticated active customer creates a Pending booking for self. Server/database derives `customer_id`; request only identifies vehicle and interval. | Provisional. Confirm vehicle eligibility fields/status vocabulary. |
| Customer cancellation | Customer may cancel own `Pending` booking only. | Provisional. Not allowed for `Approved` or `Active` under this proposal. |
| Staff/admin commands | Both roles may perform specifically permitted approve/reject/cancel/pickup/return commands. Authorization is action-specific and checked in the database transaction. | Provisional. Decide delegation, whether staff assignment scopes bookings, and admin override limits. |
| Rejection | Represent rejection as `Cancelled` with a rejection reason in a verified history/audit field. | Provisional and schema-dependent. Do not add a `Rejected` enum value. If reason cannot be persisted safely, block rejection implementation pending a reviewed additive design. |
| Terminal states | `Completed` and `Cancelled` are terminal. | Provisional. No reopen/edit transition. |
| Late return | Do not add a booking status. Once due-time/grace rules are approved, overdue is derived or raised through an existing reviewed operations mechanism. | Provisional. Due time, grace period, scheduler, and notification support are unresolved. |
| Payments and GPS | No online payment; Tracksolid is not a dependency. | Explicit project constraint. |

## Proposed transition rules

Only these transitions are in scope:

| Current | Command | Next | Who may call | Required checks |
| --- | --- | --- | --- | --- |
| `Pending` | approve | `Approved` | staff/admin | Active linked role; lock vehicle availability domain and booking; no conflicting Approved/Active interval; record actor/time and history atomically. |
| `Pending` | reject | `Cancelled` | staff/admin | Same auth/locking; required bounded reason; write reason/history/audit atomically. |
| `Pending` | customer cancel | `Cancelled` | owner customer | Auth-derived profile owns booking; reason optional only if policy permits; history atomically. |
| `Pending` | staff/admin cancel | `Cancelled` | staff/admin | Permission and optional reason; history/audit atomically. |
| `Approved` | cancel | `Cancelled` | staff/admin | Explicit permission and reason policy; history/audit atomically. Customer is denied. |
| `Approved` | pickup | `Active` | staff/admin | Booking locked and still Approved; authorized staff actor; availability/vehicle checks; history/audit and verified pickup fields atomically. |
| `Active` | return | `Completed` | staff/admin | Booking locked and still Active; authorized staff actor; verified return fields; history/audit atomically. |

Every other transition, including `Pending -> Active`, `Approved -> Completed`, `Active -> Cancelled`, any transition out of `Completed`/`Cancelled`, and repeat commands against a no-longer-eligible state, is rejected. Use a predictable conflict (`409`) for stale/competing state and do not disclose data outside the caller's allowed scope.

## Decisions still required from the client/product owner

1. Does the mobile client send calendar dates (`YYYY-MM-DD`) or timestamps? How should Asia/Manila apply when the database columns are `date`, `timestamp`, or `timestamptz`?
2. What is the maximum rental duration, minimum lead time, and behavior for past dates?
3. Which vehicle states and `is_active` values allow a reservation? The UI has labels, but live enum/type/vocabulary is not verified.
4. How are rates fixed at booking time? What currency, decimals, rounding, taxes, fees, deposits, and discounts apply?
5. Is a rejected request cancellation reason required and what retention/visibility does it have?
6. Which staff can see/act on all bookings versus assigned bookings? Can admin override cancellation rules?
7. Are pickup/return timestamps, condition, odometer, and evidence required? Which verified columns/tables store them?
8. What due-time/grace period makes a rental overdue, and which existing scheduler/notification path should report it?
9. Is a durable `Idempotency-Key` contract acceptable for mobile retries, and what retention window applies?

Until answers and catalog evidence exist, these rules are designs only. Phase 1 reads and RLS should remain unchanged.
