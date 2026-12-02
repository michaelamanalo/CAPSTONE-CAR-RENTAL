# Customer authentication design

Task 011 prototype and proposed production architecture. Production rollout
requires backend and client approval.
Task 022.3 supersedes the visit-only entry and Profile descriptions below; see
CUSTOMER_REGISTRATION_DESIGN.md for the current passwordless registration gate.

## Local preview

Landing → Continue creates a Home visit automatically. Home exposes a
`CustomerSession` to Profile. The `LocalPreviewSession` implementation supplies
a display-only `PREVIEW-<visit>` reference and a null authenticated user ID. The
counter is app-memory only, changes on each Home visit, and can repeat after
app restart. It is neither an installation identifier nor an access credential.
No device identifiers, storage, network permissions or backend calls are used.
The debug demo remains route scoped and grants no authenticated identity.

## Proposed production flow

At app start, a future adapter should restore the Supabase SDK session before
considering anonymous sign-in. Observe the SDK's auth changes and let it
coordinate refresh. If no restorable session exists, one in-flight anonymous
sign-in should obtain a provider-generated user ID and tokens. For offline or
transient failures, show a recoverable state and retry with backoff. Avoid issuing
new identities on refresh errors, app resume or tab changes. Do not replay mock
bookings as real submissions. [Supabase sessions](https://supabase.com/docs/guides/auth/sessions)

Use platform-backed protection for persisted session credentials. Keep tokens
out of logs, booking data, display fields and backups that could clone a session.
Profile should read the adapter's resolved signed-in state and provider identity
without fabricating a name or email. Clear production customer state and caches
on loss of session or identity changes. The app's UI state and user ID text
are insufficient to authorize any operation. [Supabase anonymous sign-ins](https://supabase.com/docs/guides/auth/auth-anonymous)

## Booking ownership and privilege separation

Derive booking ownership from the authenticated request on the server. Use
RLS on exposed customer data to enforce owner-only reads and ownership checks
on any permitted writes. Require a non-null provider identity and bind the
owner to `auth.uid()`. Prevent owner changes and access to staff-only approval,
pricing or handover fields. Recompute prices and validate schedules and any
future availability rules on trusted infrastructure. Review grants, views and
RPCs as well as direct table access. [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security)

Supabase anonymous users have the `authenticated` database role, distinct
from unauthenticated access. Audit existing policies that grant that role and
use the verified `is_anonymous` claim where policies need to distinguish
anonymous users. Staff/admin privileges must require separately verified
server-controlled authorization. Exclude the service role key and all privileged
credentials from the app. Test anonymous customer A vs B, unauthenticated access,
ownership modification, and customer denial on every staff-only path.
[Supabase anonymous sign-ins](https://supabase.com/docs/guides/auth/auth-anonymous)

## Abuse prevention and in-person workflow

Coordinate sign-up rate limits, provider-supported bot checks and staging
tests before activation. Apply server-side limits to booking creation and
idempotent retries independently of signup limits. Set retention and cleanup
rules for abandoned anonymous identities and related records. Monitor abuse
without storing tokens or unnecessary personal information.

Customers visit the single shop to complete payment and vehicle handover.
Staff verify a production booking reference through the authorized staff
workflow and use the client's approved in-person verification procedure.
A display reference by itself grants no access and proves neither identity
nor approval. Required verification evidence and staff procedure are pending.

## Recovery and backend coordination

Without a linked identity, loss of the device or locally stored session,
sign-out, and reinstallation can make the prior account inaccessible.
A new anonymous session must not claim its predecessor's bookings by entering
a reference. A future opt-in verified recovery method could link an approved
credential to the same provider user while the session is available. Any
staff-assisted transfer needs client policy, proof of ownership and audit.
[Supabase anonymous sign-ins](https://supabase.com/docs/guides/auth/auth-anonymous)

Before integration, coordinate provider configuration and environment rollout,
mobile session storage and restoration, API/schema ownership and lifecycle,
customer/staff policy review and tests, backend validation and idempotency,
abuse thresholds and monitoring, and data retention/deletion. Confirm shop
name/address/hours, staff verification, and lost-phone support with the client.
Task 011 changed no provider settings, database policies or backend services.

## Batch 02 implementation update
CustomerAuthController and CustomerAuthRepository now implement the planned
boundary. The configured official Supabase SDK supplies provider identity,
session persistence/refresh and auth events. Default builds remain explicit
preview until public configuration and backend rollout approval are supplied.
See SUPABASE_CONFIGURATION.md for configuration, SDK storage limitations and
recovery behavior. A project-scoped nonsecret history marker prevents silent
identity replacement after a lost response or unusable stored session.

Auth presentation carries only identity/status, with no tokens. SDK events
change verified availability independently of the last known local booking
owner. Temporary network errors retain same-owner local bookings but deny
verified operations. Identity changes/sign-out clear bookings and reset all
routes to Landing. Ordinary Home disposal still clears only the local booking
visit, never signs out of Supabase. Debug demo data stays fictional and local.
The full provider user ID is labeled separately in Profile and carries no
privilege by itself. No production booking/GPS request is connected.

A retry after definite rejection can attempt signup again. An ambiguous timeout
or connection loss records possible account creation and permits restoration
only, including after app restart. Recovery has no automatic replacement flow.

## Task022.3 superseding registration contract
The earlier visit-only/no-contact local preview description is historical.
Passwordless profile registration now has a separate owner-scoped repository and
entry guard: name/email/normalized PH mobile, with no customer password/role/OTP.
Local prototype identity/profile persistence is separate from SDK credentials and
never establishes a verified backend identity. Existing anonymous session/history
recovery protections remain unchanged; missing profiles never justify new signup.
See CUSTOMER_REGISTRATION_DESIGN.md and TASK_022_3_REPORT.md for implemented entry,
local storage/privacy, actual tests and the unavailable production profile path.
Unverified contacts do not recover a lost anonymous identity. No live signup or
public.USERS insert/RPC/RLS changes are authorized by this task.
