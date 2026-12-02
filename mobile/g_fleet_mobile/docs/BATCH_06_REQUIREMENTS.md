# BATCH 06 — SUPABASE CUSTOMER REGISTRATION INTEGRATION

## 1. Project context

Project: G-FLEET
Repository: CAPSTONE-CAR-RENTAL
Branch: FLUTTER-FRESH-START
Working scope: mobile/g_fleet_mobile/

Task 022.3 has been completed successfully.

Previous verification:
- 317/317 automated tests passed.
- Flutter analyzer reported no issues.
- Android debug build succeeded.
- Owner physical Android testing passed all eight checks.
- Existing registration, navigation, booking, messaging, notification, SOS and OpenStreetMap functionality must be preserved.

The project is now transitioning from local mock customer profiles toward actual Supabase-backed customer registration.

## 2. General instructions

Before making changes:

1. Inspect AGENTS.md if present.
2. Verify the current branch and working tree.
3. Review TASK_022_3_REPORT.md and existing architecture documents.
4. Inspect the existing authentication controller, customer profile controller, repository interfaces and Supabase configuration.
5. Preserve all existing uncommitted work.
6. Establish a fresh automated test baseline.
7. Create BATCH_06_PROGRESS.md and maintain persistent checkpoints throughout implementation.

Do not restart completed tasks or perform unrelated refactoring.

## 3. Database environment

The team maintains two separate Supabase projects:

- G-Fleet: Production.
- gfleet-staging: Development and integration testing.

Only staging is intended for future mobile integration.

The owner has already created:

`config/staging.local.json`

The file contains the existing configuration variables:

- SUPABASE_URL
- SUPABASE_PUBLIC_KEY
- SUPABASE_AUTH_APPROVED

The approval variable currently remains false.

Verify that the local configuration file is ignored by Git without printing its contents.

Do not modify the configuration file, enable live authentication, access production, or expose credentials.

## 4. TASK 023 — Document the staging database audit

The owner completed 13 read-only SQL inspection queries and reviewed the Supabase dashboard settings.

Document the following confirmed findings.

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

CAPTCHA integration and live authentication authorization remain pending.

### Documentation deliverables

Create or update:

- docs/SUPABASE_SECURITY_AUDIT.md
- docs/SUPABASE_BACKEND_HANDOFF.md
- docs/SUPABASE_CONFIGURATION.md
- TASK_023_REPORT.md

Distinguish owner-supplied audit evidence, source-code verification, proposed changes and untested runtime behavior.

Do not claim that the database has passed live penetration or integration testing.

## 5. TASK 024.1 — Secure customer registration backend preparation

Prepare a reviewable SQL migration for a dedicated customer registration RPC.

Proposed function:

`public.gfleet_customer_register`

Accept only these customer inputs:

- p_name
- p_email
- p_phone_number

The mobile application must never supply:

- user_id
- auth_user_id
- role
- is_active
- created_at
- updated_at

### Required server behavior

1. Require a valid authenticated identity using auth.uid().
2. Require the signed anonymous authentication claim for initial mobile registration.
3. Reject unauthenticated requests.
4. Validate and trim all three required customer inputs.
5. Validate email syntax without claiming email ownership verification.
6. Validate and normalize Philippine mobile numbers to +639xxxxxxxxx.
7. Enforce appropriate input length limits after verifying existing column definitions.
8. Automatically assign the customer role.
9. Automatically generate user_id using the existing database default.
10. Derive auth_user_id exclusively from auth.uid().
11. Set is_active to true for new registrations.
12. Generate timestamps on the server using the established database conventions.
13. Insert into the existing public."USERS" table.
14. Use the existing unique auth_user_id index to enforce concurrency-safe, idempotent registration.
15. Return an existing valid customer profile on retry without overwriting its information.
16. Reject existing inactive, staff or administrator profiles.
17. Never reactivate disabled profiles or change existing application roles.
18. Return only the required current-customer profile fields.
19. Use sanitized application error codes.

Treat the anonymous identity requirement as an authentication policy, not proof that a request originated from the official Flutter application.

Do not rely on user-editable metadata for authorization.

Do not search for or merge accounts using unverified email addresses or phone numbers.

### SQL security requirements

If SECURITY DEFINER is needed:

- Use a fixed empty search_path.
- Schema-qualify application objects.
- Validate all inputs and caller identity.
- Explicitly revoke function execution from PUBLIC and anon.
- Grant execution only to the intended authenticated role.
- Preserve all existing grants, RLS policies and backend functions.
- Review ownership and effective function privileges.
- Do not introduce dynamic SQL or broad table write permissions.

Inspect existing migration conventions before selecting a migration format.

Because this batch is restricted to the mobile workspace, prepare the proposed migration and verification SQL under:

`docs/backend_proposals/`

Clearly label all SQL files as pending backend-team review.

Do not execute the migration against staging or production.

Prepare rollback SQL that removes only the newly introduced function and its permissions. It must not delete registered users or existing records.

## 6. Flutter repository integration

Implement a production-capable Supabase customer profile repository using the existing repository interface and approved architecture.

Required behavior:

- Retrieve the current authenticated customer's own profile through the existing USERS read policy.
- Invoke the proposed registration RPC using the three required inputs only.
- Parse and validate returned database fields.
- Keep user_id and auth_user_id distinct.
- Confirm returned ownership matches the active authenticated identity.
- Reject inactive or non-customer profiles.
- Preserve existing single-flight submission protections.
- Preserve existing session restoration and identity-loss safeguards.
- Preserve existing timeout and stale-response protections.
- Handle network, authorization, validation, missing-function and server errors safely.
- Never report registration success before receiving and validating the server response.
- Never fall back to local customer profiles when backend registration fails.
- Never automatically upload previously stored local prototype profiles.

Use injected mock clients or mocked transport responses for automated verification.

The existing local preview and debug demo must continue working when SUPABASE_AUTH_APPROVED is false.

Do not enable live SDK authentication or create actual Supabase users.

## 7. CAPTCHA preparation

Inspect the current anonymous authentication adapter and installed Supabase Flutter SDK.

Determine how a valid CAPTCHA token can be supplied to anonymous sign-in.

Document suitable CAPTCHA integration approaches and their impact on Flutter, authentication restoration and customer experience.

Prefer a supported provider-compatible implementation with minimal customer friction.

Do not invent CAPTCHA tokens, bypass verification, expose provider secrets, disable existing protections or configure external services.

Actual provider setup is reserved for Task 024.2.

## 8. Registration flow

The final integration must support:

First-time customer:

- Open application.
- Establish anonymous Supabase identity.
- Enter full name, email address and phone number.
- Submit registration.
- Backend generates profile ID and assigns customer role.
- Customer information is saved in USERS.
- Validated customer profile opens Home.

Returning customer:

- Restore existing authenticated session.
- Retrieve existing profile.
- Enter Home without repeated registration.

There must be no password, OTP, username or role selection in the customer registration flow.

Contact information remains unverified unless a separate verification feature is approved later.

## 9. Automated verification

Add tests covering:

- Successful backend profile retrieval.
- Missing profile requiring registration.
- Successful RPC registration.
- Exact three-input RPC payload.
- Correct database response parsing.
- Auth identity and business ID separation.
- Rejection of mismatched identities.
- Rejection of inactive and non-customer profiles.
- Duplicate submission and retry behavior.
- Malformed backend responses.
- Authentication expiry and network failures.
- Missing RPC and permission errors.
- No local fallback for backend failures.
- Session restoration and returning customer entry.
- Local preview and debug demo regression.
- Preservation of existing booking, messaging, notification, SOS and navigation functionality.

Prepare separate SQL security test scripts or test specifications covering:

- Unauthenticated execution rejection.
- Valid anonymous customer registration.
- Duplicate and concurrent registration.
- Staff and administrator rejection.
- Inactive account rejection.
- Role escalation prevention.
- Cross-customer access rejection.
- Invalid input rejection.
- Existing backend compatibility.

Execute database tests only against an explicitly authorized disposable local database if available. Do not execute them against the shared staging or production projects.

Clearly report any SQL tests that could not be executed.

Run:

- flutter pub get
- dart format lib test
- flutter analyze
- flutter test --reporter expanded
- git diff --check
- Android debug build verification

Use the existing documented cross-drive Kotlin workaround if necessary. Do not modify global machine settings.

## 10. Restrictions

Do not:

- Modify staging or production database records.
- Apply SQL migrations.
- Enable anonymous sign-ins.
- Change CAPTCHA or authentication dashboard settings.
- Create actual customer accounts.
- Access production.
- Modify existing booking or geofence functions.
- Modify the web application.
- Create another USERS or customer profile table.
- Disable RLS.
- Grant unrestricted table access.
- Expose secrets or personal customer information.
- Clear application data.
- Upgrade unrelated dependencies.
- Commit, push, merge or switch branches.

If a requirement depends on unavailable backend information, document the blocker rather than guessing.

## 11. Deliverables

Create or update:

- BATCH_06_PROGRESS.md
- BATCH_06_REPORT.md
- TASK_023_REPORT.md
- TASK_024_1_PROGRESS.md
- TASK_024_1_REPORT.md
- docs/SUPABASE_SECURITY_AUDIT.md
- docs/SUPABASE_BACKEND_HANDOFF.md
- docs/SUPABASE_CONFIGURATION.md
- docs/CUSTOMER_REGISTRATION_DESIGN.md
- Proposed registration SQL migration.
- Scoped rollback SQL.
- SQL verification tests or test specifications.
- Flutter integration tests.

The final report must include:

- Implementation summary.
- Modified and created files.
- Proposed RPC signature and response contract.
- Complete proposed SQL file paths.
- Security decisions.
- Automated test results.
- Android build result.
- Known limitations.
- Pending backend-team approvals.
- Exact owner actions needed for the next integration phase.

Maintain checkpoints so the task can resume if Codex usage is interrupted.

Complete Tasks 023 and 024.1 only.

Stop after producing the reports. Do not proceed to Task 024.2 or activate live authentication.