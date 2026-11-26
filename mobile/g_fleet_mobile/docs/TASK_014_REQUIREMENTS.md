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

