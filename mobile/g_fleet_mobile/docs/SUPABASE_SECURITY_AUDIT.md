# Supabase security audit — Task 013
Date: November 27, 2026. Repository-only audit on FLUTTER-FRESH-START.

## Evidence and classification
git ls-files contains only mobile/g_fleet_mobile paths. No React dashboard,
Supabase configuration, migrations, SQL, functions, triggers, storage policies,
API contracts or deployed read-only access were available. The mobile app has
local sample vehicles, in-memory booking records, visit-local preview identity,
debug-only demo identity and no Supabase dependency before Batch 02.
Tasks 011/012 have local regression coverage. They grant no backend permissions.

Audit/handoff deliverables are complete. Production integration is blocked by
missing backend information. No deployed vulnerabilities or schema compatibility
can be verified. Task 014 may proceed with safe Flutter implementation and mocks.

## Findings and unresolved risk
| Finding | Severity if deployed without correction | Required evidence/action |
| --- | --- | --- |
| Existing authenticated-role policies unknown | Critical | Audit each table/function/storage operation before anonymous rollout |
| Role assignment/default triggers unknown | Critical | Verify anonymous users cannot gain staff/admin privileges |
| Customer/profile email constraints unknown | High | Supply DDL and signup triggers, check nullable email compatibility |
| Booking ownership and price/status permissions unknown | Critical | Supply FK, grants, RLS and API contracts |
| GPS secret/location permissions unknown | Critical | Audit server secret storage and location access |
| Anonymous configuration and abuse controls unknown | High | Backend owner checks dashboard and deployment settings |

These are unverified exposure risks, not assertions that vulnerable policies exist.
No table names, columns, FK relationships or executable SQL are proposed.

## Required access matrix
For every customer-private table, audit SELECT owner-only predicates. For INSERT,
validate ownership against verified auth.uid() and reject client-assigned role,
price, approval and payment fields. For UPDATE inspect both USING and WITH CHECK,
immutable ownership, allowed fields and approved transitions. For DELETE verify
the business permission independently. Audit all permissive policies together,
grants, views, SECURITY DEFINER functions, search_path and trigger privileges.
Clients must never write privilege-bearing role metadata. Staff/admin checks must
derive from trusted server-managed authorization and remain effective separately.

Supabase anonymous identities use the authenticated role. Audit broad policies
and signup triggers before enabling the provider. Email may be absent. Reuse
existing application tables if compatible, with auth.users as identity authority.
Schema changes cannot be determined without DDL and trigger definitions.
[Supabase anonymous sign-ins](https://supabase.com/docs/guides/auth/auth-anonymous)

## Booking and GPS boundary
Future submissions need server validation of identity, vehicle existence and
availability, schedule, duration, authoritative rates, overlaps, transitions and
idempotency. A client price, status or customer reference cannot authorize them.
This batch retains mock bookings only. Task 012 places tracker credentials in
server secret management and denies unrestricted customer telemetry. Stable
vehicle-ID mapping remains a backend dependency, since the sample catalog lacks
production IDs. No tracker tables or endpoints are proposed.

## Abuse and readiness
Evaluate provider CAPTCHA support with the mobile UX and backend owner. Configure
provider signup rate limits and server booking quotas, idempotency and monitoring.
Avoid account enumeration, raw auth errors, token logs and uncontrolled retries.
SDK-managed credential persistence still requires device security review.
Production readiness cannot be claimed until the backend owner supplies the
evidence and verifies customer A/B, staff, anonymous and unauthenticated access.

## Task 023 staging audit — owner-supplied evidence, December 2, 2026
This section supersedes earlier unknown-schema statements only where findings are
explicitly supplied. Source: owner summary of 13 read-only SQL inspections and
Dashboard review in docs/BATCH_06_REQUIREMENTS.md. Agent did not connect to either
project or reproduce the queries. This is not penetration/integration testing.
G-Fleet is production; gfleet-staging is the only future integration target.
No credentials/configuration values were inspected or changed.
### Database tables

All 14 public application tables have RLS enabled:

- USERS
- VEHICLE
- BOOKINGS
- BOOKING_STATUS_HISTORY
- MESSAGES
- NOTIFICATIONS
- EMERGENCY_ALERTS
- TELEMETRY_LOGS
- FLEET_ALERTS
- GEOFENCE
- GEOFENCE_EVENTS
- GEOFENCE_VEHICLES
- VEHICLE_ACTIVITY_LOGS
- AUDIT_LOGS

### Existing USERS schema

The relevant columns are:

- user_id: UUID primary key, automatically generated using gen_random_uuid().
- auth_user_id: Nullable UUID referencing auth.users(id).
- name: Required varchar.
- email: Nullable varchar.
- phone_number: Required varchar.
- role: Required public.role enum.
- created_at: Required timestamp without time zone.
- updated_at: Timestamp with time zone, default now().
- is_active: Boolean, default true.

The role enum contains admin, staff and customer.

The existing unique partial index users_auth_user_id_unique guarantees uniqueness for non-null auth_user_id values.

Do not create another uniqueness index or another customer table.

### Existing authorization

The existing private.gfleet_core_role() function derives application roles from the authenticated identity and active USERS profile.

Existing RLS policies:

- Customers can read their own active USERS profile.
- Customers can read their own bookings.
- Staff and administrators can read bookings, vehicles, telemetry and emergency alerts.
- Staff and administrator profile access is separately restricted.

The anon database role has no direct table permissions on the inspected application tables.

The authenticated database role has SELECT privileges on USERS, BOOKINGS, VEHICLE, TELEMETRY_LOGS and EMERGENCY_ALERTS, subject to RLS.

Neither role has direct INSERT, UPDATE or DELETE privileges on the inspected application tables.

Preserve these restrictions.

### Existing booking engine

The following public RPC functions already exist:

- gfleet_booking_availability
- gfleet_booking_create
- gfleet_booking_cancel
- gfleet_booking_approve
- gfleet_booking_reject
- gfleet_booking_pickup
- gfleet_booking_return

The booking engine is enabled in staging.

Existing implementations include authenticated actor validation, customer ownership checks, staff authorization, server-side pricing, idempotency, vehicle locking, booking history and audit logging.

Database constraints already prevent overlapping Approved and Active reservations for the same vehicle.

Existing booking rules:

- Minimum rental duration: 24 hours.
- Daily pricing: Ceiling of elapsed rental days multiplied by daily rate.
- Booking dates use Asia/Manila local timestamp semantics.
- Initial status: Pending.
- Customers may cancel only their own Pending bookings.
- Staff may cancel Pending or Approved bookings.
- Rejections are represented as Cancelled with rejection_reason.
- Pickup transitions Approved to Active.
- Return transitions Active to Completed.

Booking status enum:
Pending, Approved, Active, Completed, Cancelled.

Vehicle status enum:
Available, Rented, Maintainance.

Vehicle category enum:
Sedan, SUV, Van, Pickup, Truck, bus.

Emergency type enum:
Collision, Manual Distress, Geofence Breach.

Emergency status enum:
triggered, Under Review, Resolve.

Preserve exact database values. UI labels may differ.

Record the following unresolved booking concerns without modifying the booking engine:

- Booking creation does not explicitly reject past pickup dates.
- Booking creation permits potentially competing Pending requests.
- Availability and approval functions check Approved and Active overlaps.
- Confirm these business rules with the backend team before booking integration.

### Realtime and Storage

Existing Realtime publication includes:

- BOOKINGS
- EMERGENCY_ALERTS
- TELEMETRY_LOGS
- VEHICLE

MESSAGES and NOTIFICATIONS are not currently included.

No Storage buckets exist in staging.

No custom Storage or Realtime policies were returned by the supplied inspection query.

The existing VEHICLE table contains image_url.

Do not create Storage buckets or modify Realtime publications in this batch.

### Authentication settings

- New user sign-ups: Enabled.
- Anonymous sign-ins: Disabled.
- Manual identity linking: Disabled.
- Email confirmation: Enabled.
- CAPTCHA protection: Disabled.
- Anonymous sign-in rate limit: 30 requests per hour per IP.
- Owner now has administrator dashboard access.

These settings are the last owner-reported Batch 06 snapshot, not a current
dashboard read. Task024.2 implements a fail-closed Flutter Turnstile WebView and
short-lived token supplier; it did not create a Cloudflare widget or change
Supabase settings. The owner must configure the site key/allowed hostname and
keep the secret in Supabase. Anonymous auth and CAPTCHA activation, deployment,
and live verification remain pending Task024.3/backend owner review.



## Evidence limits and registration proposal
Exact varchar lengths, complete constraints/triggers, function ownership/effective
privileges and full policy/function bodies were not supplied. These remain backend
review blockers. The proposal reads actual varchar bounds and aborts if unknown;
verify these definitions before considering deployment. No new uniqueness index,
table, write grant, Storage bucket, Realtime publication or existing booking/geofence
function change is proposed. Reviewed proposal is not installed or runtime-tested.
See backend_proposals/024_1_customer_register.proposed.sql and its verification
specification. Existing non-customer/inactive records must never be modified.

## Task024.1.1 — Owner Queries14–16 (supersedes bounded-varchar blocker)
Owner confirms USERS name/email/phone_number are unrestricted varchar with NULL
character_maximum_length; user_id PK/default gen_random_uuid(), auth_user_id FK
and unique partial index remain. Table owner/SQL Editor role postgres has BYPASSRLS
but is NOT superuser; RLS enabled and FORCE RLS disabled. These are owner-supplied
findings, not agent database access or runtime security verification.
The proposal now accepts unrestricted varchar; explicit application limits are
trimmed name1–150, emailmax254 plus basic syntax, normalized PHphone13. Future
bounded columns impose additional limits; missing/wrong column types still fail.
Previous exact-length/unbounded-schema blocker is resolved. Full trigger/function
privilege compatibility, timestamp conventions and disposable security/concurrency/
rollback validation still require backend review. No grants/policies were changed.
