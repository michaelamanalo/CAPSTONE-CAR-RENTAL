# G-FLEET — BATCH 02: SUPABASE SECURITY AND ANONYMOUS AUTHENTICATION

## Project Information

- Project: G-FLEET Car Rental Management System
- Repository: CAPSTONE-CAR-RENTAL
- Required branch: FLUTTER-FRESH-START
- Flutter directory: mobile/g_fleet_mobile/
- Development platform: Windows
- Target platform: Android
- Backend: Supabase
- Admin/staff application: Existing React web dashboard

## Batch Objective

Complete the following tasks sequentially:

- Task 013 — Supabase Architecture and Security Audit
- Task 014 — Anonymous Customer Authentication Integration

Work autonomously through both tasks without waiting for owner confirmation between ordinary implementation milestones.

Continue until both tasks are completed, or until a genuine blocker prevents safe implementation.

Do not bypass security restrictions or fabricate successful integration results to complete the batch.

---

# PHASE 0 — INITIAL INSPECTION AND RECOVERY PREPARATION

Before modifying any files:

1. Read AGENTS.md and all applicable nested repository instructions.
2. Verify the current branch is FLUTTER-FRESH-START.
3. Stop if the branch is incorrect. Do not switch branches automatically.
4. Inspect git status and preserve all existing uncommitted work.
5. Review the existing Flutter architecture.
6. Read README.md and available task reports.
7. Review TASK_011_REPORT.md and TASK_012_REPORT.md.
8. Verify that Tasks 011 and 012 are implemented and sufficiently stable.
9. Inspect available Supabase configuration, schema definitions, migrations, backend contracts and web authentication implementations in read-only mode.
10. Identify the current customer session implementation.
11. Run baseline Flutter analysis and tests.
12. Record the actual baseline results.

If previous tasks are incomplete, identify whether that prevents this batch from proceeding.

Do not silently implement unfinished unrelated tasks.

Create:

- BATCH_02_PROGRESS.md
- docs/BATCH_02_REQUIREMENTS.md
- docs/TASK_013_REQUIREMENTS.md
- docs/TASK_014_REQUIREMENTS.md

Maintain persistent checkpoints throughout the entire batch.

---

# CONFIRMED CLIENT REQUIREMENTS

The following requirements govern implementation:

1. Customers should be able to access the mobile application and book quickly.
2. Conventional email/password login should not be mandatory for customers.
3. Customer identification should be assigned automatically.
4. Security must be maintained.
5. The business has only one physical rental branch.
6. Customers must physically visit the rental shop.
7. Online payment is not supported.
8. Staff and administrators use the separate web dashboard.
9. Individual GPS trackers have their own API credentials.
10. GPS credentials must never be exposed to mobile customers.

The selected technical approach is Supabase Anonymous Authentication.

Do not use permanent hardware identifiers as customer authentication credentials.

---

# TASK 013 — SUPABASE ARCHITECTURE AND SECURITY AUDIT

## 13.1 — Existing Backend Inspection

Inspect available repository files to determine:

- Existing Supabase configuration.
- Existing authentication implementation.
- Existing database tables.
- Existing migrations.
- Existing customer-related records.
- Existing staff and administrator records.
- Existing vehicle records.
- Existing booking records.
- Existing foreign key relationships.
- Existing RLS policies.
- Existing database functions and triggers.
- Existing storage policies, if relevant.
- Existing API or Edge Function contracts.

Do not assume that repository schema files exactly match the deployed database.

Distinguish between:

- Verified repository definitions.
- Verified deployed configuration, if explicitly available through authorized read-only access.
- Assumptions.
- Unknown or missing information.

Do not fabricate table names, columns or relationships.

Do not connect to a live database without explicit authorization.

## 13.2 — Authentication Compatibility Audit

Determine whether the existing Supabase architecture can support anonymous customer authentication.

Investigate:

- Whether anonymous sign-in is already enabled, if verifiable.
- Whether existing application logic requires email addresses.
- Whether existing profile creation triggers assume email/password registration.
- Whether existing user records require non-null email addresses.
- Whether customer records can reference auth.users IDs.
- Whether anonymous users could accidentally receive staff or administrator privileges.
- Whether existing policies grant broad access to the authenticated role.
- Whether account creation triggers assign inappropriate default roles.

Pay particular attention to the fact that Supabase anonymous users belong to the authenticated database role.

An authenticated user must not automatically be considered a staff member or administrator.

## 13.3 — Database Compatibility Assessment

Determine whether anonymous authentication requires:

- No schema changes.
- Modifications to existing customer records.
- Modifications to existing booking relationships.
- A dedicated customer profile table.
- Changes to existing database triggers.
- Changes to RLS policies.
- Changes to role authorization logic.

Prefer reusing existing tables where they are appropriate.

Do not create redundant customer or authentication tables merely because anonymous authentication is being introduced.

Supabase auth.users is the authoritative authentication identity source.

Application-specific customer records may reference auth.users when required by the existing architecture.

Do not store passwords, access tokens or refresh tokens in application database tables.

## 13.4 — Row Level Security Audit

Review existing security policies for relevant tables.

Determine whether:

- Customers can read only their own private records.
- Customers can read only their own bookings.
- Customers cannot modify another customer's records.
- Customers cannot assign themselves staff or administrator roles.
- Customers cannot approve their own bookings.
- Customers cannot modify authoritative rental prices.
- Customers cannot manipulate payment verification.
- Customers cannot access GPS credentials.
- Customers cannot access unauthorized vehicle locations.
- Staff and administrators retain their legitimate permissions.

Review INSERT, SELECT, UPDATE and DELETE permissions separately.

Review both USING and WITH CHECK conditions where applicable.

Check whether permissive policies could combine to grant unintended access.

Check for privilege escalation through writable role fields, metadata, database functions or triggers.

Do not rely on frontend visibility restrictions as authorization.

## 13.5 — Booking Security Design

Document how future booking submissions must be secured.

The production backend must eventually validate:

- Authenticated customer identity.
- Vehicle existence.
- Vehicle availability.
- Pickup and return schedule.
- Rental duration.
- Authoritative rental pricing.
- Overlapping booking conflicts.
- Allowed booking status transitions.
- Duplicate booking requests.

Do not implement actual booking database integration during this batch.

Do not trust customer-supplied prices, customer IDs or booking statuses.

Preserve the existing local booking prototype.

## 13.6 — Anonymous Authentication Abuse Prevention

Design reasonable protection against:

- Automated anonymous account creation.
- Repeated fraudulent booking requests.
- Booking spam.
- Unauthorized access.
- Account enumeration.
- Session theft.
- Excessive API requests.

Evaluate Supabase-supported CAPTCHA and rate-limiting options against the existing project architecture.

Do not invent an ineffective client-only security mechanism.

Document which protections require backend configuration before production deployment.

Do not introduce unnecessary customer-facing friction without approval.

## 13.7 — GPS Security Compatibility

Review the GPS integration design prepared during Task 012.

Confirm that:

- Tracker credentials are intended for server-side storage.
- The Flutter application never receives tracker API keys.
- Anonymous customers cannot access unrestricted fleet telemetry.
- Future tracker endpoints will enforce server-side authorization.
- Vehicle-to-tracker associations are compatible with the existing vehicle identity structure.

Do not implement live GPS requests.

Do not create tracker database tables during this batch.

## 13.8 — Backend Handoff Package

Create:

docs/SUPABASE_SECURITY_AUDIT.md

Include:

- Existing architecture findings.
- Verified schema and configuration information.
- Anonymous authentication compatibility.
- Identified vulnerabilities.
- Severity and impact.
- Recommended security corrections.
- Required database changes, if any.
- Unknown information.
- Production readiness assessment.

Create:

docs/SUPABASE_BACKEND_HANDOFF.md

This document is intended for the groupmate responsible for Supabase.

Include:

- Required dashboard configuration changes.
- Anonymous authentication configuration.
- Required schema changes, if any.
- Required RLS changes.
- Required trigger changes.
- Existing staff/admin compatibility concerns.
- Recommended abuse-prevention configuration.
- Verification procedures.
- Rollback considerations.

If SQL changes are necessary, prepare reviewable proposed SQL files under:

docs/supabase/proposed/

Clearly mark all SQL files as NOT APPLIED.

Generate SQL only when supported by verified schema information.

If schema information is insufficient, document the missing information rather than inventing executable migrations.

Do not execute proposed SQL.

Do not modify existing backend migration files.

## 13.9 — Task 013 Completion Gate

Before proceeding to Task 014:

- Complete the architecture audit.
- Identify authentication compatibility issues.
- Document required backend changes.
- Identify unresolved security risks.
- Save the backend handoff package.
- Create TASK_013_REPORT.md.
- Update BATCH_02_PROGRESS.md.

Classify the result as one of:

1. Ready for integration.
2. Integration possible with pending backend configuration.
3. Blocked by missing backend information.
4. Blocked by unresolved security risks.

If production integration is blocked, proceed only with safe Flutter-side implementation and mocked verification in Task 014.

Do not connect an anonymous customer to a backend with unresolved authorization risks.

---

# TASK 014 — ANONYMOUS CUSTOMER AUTHENTICATION INTEGRATION

## 14.1 — Implementation Objective

Replace the temporary customer session mechanism with a production-capable authentication architecture using Supabase Anonymous Authentication.

The intended customer experience is:

Open application → restore existing session or establish anonymous session → browse vehicles → make booking.

Customers must not be required to enter an email address or password.

Preserve the existing customer interface and booking workflow wherever possible.

## 14.2 — Dependency and Configuration Inspection

Determine whether supabase_flutter is already installed.

If installed:

- Reuse the existing compatible dependency.
- Inspect existing initialization and configuration.
- Avoid duplicate Supabase clients.

If not installed:

- Add the appropriate compatible stable dependency.
- Document the reason for adding it.
- Avoid unrelated package upgrades.
- Preserve existing dependency compatibility.

Use the existing project configuration mechanism when suitable.

If no suitable mechanism exists, prepare a documented build-time configuration using public client configuration values.

The mobile application may use:

- Supabase project URL.
- Supabase publishable key or compatible legacy anon key.

The mobile application must never contain:

- Supabase service-role keys.
- Supabase secret keys.
- Database passwords.
- Tracker API credentials.
- Administrative access tokens.

Do not search for or expose secret values in reports.

Do not commit environment files containing sensitive configuration.

Provide safe configuration examples with placeholders only.

## 14.3 — Authentication Architecture

Use a maintainable feature-first architecture compatible with the existing project.

Separate responsibilities for:

- Authentication domain state.
- Authentication repository or service.
- Supabase authentication implementation.
- Mock authentication implementation.
- Session lifecycle management.
- Presentation and routing.

Prefer existing project conventions over unnecessary architectural rewrites.

Support meaningful authentication states such as:

- Initializing.
- Restoring session.
- Establishing anonymous session.
- Authenticated.
- Local development preview.
- Configuration unavailable.
- Network unavailable.
- Authentication error.

Distinguish real backend authentication from local prototype sessions.

Do not label mock identities as real authenticated users.

## 14.4 — Automatic Anonymous Sign-In

Implement the production-capable anonymous sign-in flow using the official Supabase Flutter SDK.

Requirements:

1. Initialize the configured Supabase client safely.
2. Check for an existing valid or restorable session.
3. Restore the existing customer identity when possible.
4. Establish an anonymous session only when necessary.
5. Use the Supabase-generated user ID as the authoritative identity.
6. Avoid creating a new anonymous user on every app launch.
7. Avoid duplicate concurrent sign-in requests.
8. Handle authentication state changes safely.
9. Handle session expiration and refresh through supported SDK mechanisms.
10. Handle authentication errors without application crashes.

Use supported SDK session persistence and refresh mechanisms.

Do not implement a separate insecure token storage system.

Do not manually construct authentication tokens.

Do not derive customer identity from IMEI, Android serial numbers, MAC addresses or advertising identifiers.

## 14.5 — Startup and Routing

Integrate authentication into the existing application startup flow.

The normal customer journey must not require conventional login or registration.

Provide appropriate startup feedback while authentication is being initialized.

Avoid:

- Infinite loading screens.
- Repeated sign-in attempts.
- Duplicate Home screens.
- Navigation loops.
- Multiple authentication listeners.
- Authentication requests triggered by ordinary widget rebuilds.

Vehicle browsing may remain available in a clearly identified local preview mode when backend authentication is unavailable.

Do not silently represent preview mode as authenticated production access.

Any future operation requiring a real backend identity must fail safely when authentication is unavailable.

## 14.6 — Network and Error Handling

Handle scenarios including:

- No internet connection.
- Invalid Supabase configuration.
- Anonymous authentication disabled.
- Authentication rate limits.
- Expired or invalid sessions.
- Temporary server errors.
- Interrupted startup.
- App backgrounding and resuming.

Provide understandable customer-facing error messages.

Provide a retry mechanism where appropriate.

Avoid uncontrolled automatic retry loops.

Do not expose raw tokens, internal credentials or sensitive backend errors to users.

Do not silently create a replacement identity after a temporary network failure.

If an existing session cannot be recovered, make the identity-loss implications explicit before any action that would create a replacement identity.

## 14.7 — Customer Profile Integration

Update the existing customer Profile to support the revised identity system.

Display appropriate information such as:

- Customer identification.
- Authentication availability.
- My Bookings shortcut.
- Relevant support information.

Do not expose access tokens or refresh tokens.

Do not invent customer names, email addresses or phone numbers.

If a customer-facing reference is displayed, distinguish it from the authentication user ID where appropriate.

Do not use a shortened identifier as a security credential or assume that it is globally unique.

Avoid introducing a prominent sign-out action that could cause customers to lose access to their anonymous identity without warning.

Document the implications of anonymous account loss.

## 14.8 — Session Persistence and Recovery

Document and implement the supported session lifecycle.

Expected behavior:

- Closing and reopening the application should preserve the same identity when the stored session remains recoverable.
- Ordinary navigation must not create new anonymous users.
- App backgrounding must not reset the identity.
- Temporary connectivity problems must not automatically create replacement identities.
- Clearing application data or uninstalling the app may remove access to the existing anonymous account.
- Changing phones may require an account recovery mechanism.

Do not implement unsupported account recovery.

Do not claim that anonymous authentication permanently binds an account to physical hardware.

Document optional future recovery approaches:

- Verified phone-number linking.
- Verified email linking.
- Secure staff-assisted recovery.

These are future proposals, not approved features.

## 14.9 — Existing Booking Compatibility

Preserve the current booking prototype.

Do not implement real booking persistence during this task.

Where appropriate, prepare booking interfaces to accept a verified customer identity from the authentication layer.

Maintain:

- Vehicle browsing.
- Search and category filters.
- Vehicle Details.
- Single-branch booking arrangement.
- Pickup and return scheduling.
- Rental duration and estimated pricing.
- Booking Review and Edit.
- Duplicate confirmation prevention.
- My Bookings.
- Booking Details.
- Physical-shop instructions.
- No-online-payment requirements.
- Existing countdown behavior.

Keep local mock bookings clearly distinguishable from actual server-side bookings.

Do not associate one customer's local booking state with another authenticated identity.

Do not change existing mock-booking persistence semantics without documenting the change.

Do not introduce unapproved booking statuses.

## 14.10 — Development and Demo Mode

Inspect existing demo and preview functionality.

Retain useful development-only testing capabilities without exposing insecure production bypasses.

Requirements:

- Mock authentication must be injectable for automated testing.
- Development bypasses must not grant real backend permissions.
- Production authentication must not silently fall back to fake authentication.
- Debug-only features must remain unavailable in profile and release builds.
- Existing demo behavior may be adapted where necessary, but changes must be documented.

Do not remove useful regression-testing infrastructure unnecessarily.

## 14.11 — Authentication Security

Ensure that:

- Backend-generated user IDs are authoritative.
- Client-supplied customer IDs are not trusted for authorization.
- Anonymous users cannot become staff or administrators through frontend actions.
- Customer authentication does not alter web dashboard authentication.
- No administrative secrets are embedded in Flutter.
- Tokens are not printed in logs.
- Authentication listeners are correctly disposed.
- Concurrent initialization is handled safely.
- Invalid or unavailable configuration fails safely.

Review any security findings from Task 013 before declaring production readiness.

---

# PHASE 3 — AUTOMATED TESTING

Add or update meaningful automated tests for the following.

## Authentication Tests

- Existing session restoration.
- First-time anonymous sign-in.
- Repeated startup without duplicate sign-in.
- Concurrent authentication requests.
- Authentication state changes.
- Authentication failure.
- Missing configuration.
- Network failure.
- Retry behavior.
- Session expiration handling.
- Identity isolation.
- Mock and real authentication distinction.

## Navigation Tests

- Application startup.
- Frictionless customer entry.
- No mandatory email/password screen.
- No duplicate Home routes.
- Android Back behavior.
- Profile navigation.
- Authentication error and retry screens.
- Existing bottom navigation.

## Booking Regression Tests

- Vehicle selection.
- Booking form validation.
- Single-branch workflow.
- Rental duration and pricing.
- Booking Review and Edit.
- Duplicate booking prevention.
- My Bookings.
- Booking Details.
- Physical-shop instructions.
- No-online-payment behavior.
- Customer identity isolation.

## Security Regression Tests

- Missing authentication does not grant protected access.
- Mock sessions are not treated as real authentication.
- Development bypasses do not grant backend authorization.
- Identity changes do not expose previous customer state.
- Sensitive authentication data is not exposed through presentation models.

Use mocked or fake authentication implementations for automated tests.

Automated tests must not create accounts in the live Supabase project.

Do not make live authentication requests during tests.

Do not weaken unrelated existing tests to obtain passing results.

---

# PHASE 4 — FINAL VERIFICATION

Run from the Flutter application directory:

flutter pub get

dart format lib test

flutter analyze

flutter test

git diff --check

Run additional targeted tests when appropriate.

Review all modified files.

Perform an independent final code review if supported by available tools.

Inspect:

- Authentication initialization.
- Session lifecycle.
- Routing.
- Error handling.
- State isolation.
- Security boundaries.
- Dependency changes.
- Existing feature regressions.
- Accidental secret exposure.
- Scope compliance.

Fix actionable findings within the authorized scope.

If practical, verify Android build compatibility without requiring a physical device.

Do not claim physical Android testing was completed unless actually performed.

Do not claim real Supabase integration was verified unless authorized live verification actually occurred.

---

# PHASE 5 — DOCUMENTATION

Create or update:

- TASK_013_REPORT.md
- TASK_014_REPORT.md
- BATCH_02_REPORT.md
- BATCH_02_PROGRESS.md
- README.md
- docs/SUPABASE_SECURITY_AUDIT.md
- docs/SUPABASE_BACKEND_HANDOFF.md
- docs/CUSTOMER_AUTH_DESIGN.md
- docs/SUPABASE_CONFIGURATION.md

Avoid duplicating documentation unnecessarily.

The configuration guide must explain:

- Required public Supabase configuration values.
- How to configure the Flutter application.
- How to enable anonymous authentication.
- Required backend security prerequisites.
- How to run the application after backend configuration.
- How to verify session persistence.
- How to diagnose common authentication errors.
- Which operations require backend-owner approval.

Include placeholder configuration examples only.

## Android Manual Testing Checklist

Prepare an owner-facing checklist covering:

1. First application launch.
2. Automatic anonymous authentication.
3. Customer identity persistence after app restart.
4. No mandatory email/password login.
5. Vehicle browsing.
6. Complete local booking workflow.
7. Profile information.
8. Internet disconnection and reconnection.
9. Authentication error recovery.
10. Android Back navigation.
11. App backgrounding and resuming.
12. Light and dark themes.
13. Debug, profile and release behavior.
14. Existing booking regression checks.

Separate checks requiring live Supabase configuration from checks that can be performed using local mocks.

---

# PROGRESS CHECKPOINT REQUIREMENTS

Maintain BATCH_02_PROGRESS.md throughout development.

Update the checkpoint:

- Before starting each task.
- After completing each major milestone.
- Before and after substantial refactoring.
- After running tests.
- Before intentionally stopping.
- When encountering a blocker.

Each checkpoint must record:

- Current task and phase.
- Completed work.
- Remaining work.
- Important files modified.
- Actual verification results.
- Known issues.
- Required external actions.
- Exact resume instructions.

If interrupted by usage limits, preserve the latest valid implementation and checkpoint.

Do not discard work or restart completed phases unnecessarily.

When resumed, inspect the checkpoint and continue from the latest verified milestone.

---

# COMPLETION CLASSIFICATION

Use precise completion classifications.

Task 013:

- Complete: Repository audit and backend handoff completed.
- Blocked: Essential repository information unavailable.

Task 014:

- Implementation complete: Flutter authentication implementation and automated tests pass.
- Configuration pending: Backend-owner actions remain necessary.
- Live verification pending: Real Supabase authentication has not been tested.
- Production ready: Only if all required backend security and integration checks are actually verified.

Do not mark the complete system as production ready merely because Flutter tests pass.

If backend configuration is unavailable, complete all safe implementation work and document the remaining integration blocker.

---

# FINAL REPORTING REQUIREMENTS

Return a concise final summary containing:

1. Task 013 completion status.
2. Task 014 completion status.
3. Implemented functionality.
4. Important files created or modified.
5. Actual test and analysis results.
6. Database changes required, if any.
7. Security findings and unresolved risks.
8. Exact actions required from the backend groupmate.
9. Known limitations.
10. Android testing status.
11. Recommended next development step.

Save detailed information in BATCH_02_REPORT.md.

Do not paste the entire README, source code, SQL files, implementation plans or git diffs into the final response unless requested.

---

# GLOBAL RESTRICTIONS

Do not:

- Switch branches.
- Commit changes.
- Push changes.
- Merge branches.
- Discard existing uncommitted work.
- Modify the React web application.
- Modify backend source files.
- Modify existing backend migrations.
- Execute SQL against a live database.
- Enable anonymous authentication on a live Supabase project.
- Create live anonymous accounts.
- Modify live RLS policies.
- Modify staff or administrator authentication.
- Expose credentials or tokens.
- Collect permanent hardware identifiers.
- Implement online payments.
- Implement live GPS tracking.
- Implement actual booking database persistence.
- Invent database schemas or client business policies.
- Implement Task 015 or subsequent tasks.

All backend changes requiring execution must be prepared as documented proposals for the responsible groupmate.

Complete Tasks 013 and 014 sequentially.

Begin with Phase 0 and proceed autonomously within the authorized scope.