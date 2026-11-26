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
