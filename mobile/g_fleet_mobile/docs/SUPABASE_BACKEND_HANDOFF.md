# Supabase backend handoff

Please provide sanitized schema exports, migrations, grants, RLS policies,
signup/profile triggers, function definitions, storage policies, API contracts
and the current staff authorization implementation. Provide configuration status
without secret values. This checkout contains only Flutter.

Before permitting anonymous mobile authentication, review authenticated-role
access and trigger role defaults, nullable-email compatibility, ownership and FK
constraints, privileged columns, storage and GPS exposure. Determine whether
existing customer tables suffice. Schema/RLS/trigger changes remain undetermined.
No SQL is proposed or applied because verified schema definitions are unavailable.

In an approved staging project, configure anonymous sign-ins and abuse controls,
test CAPTCHA compatibility before imposing customer friction, and establish
server rate limits and monitoring. Verify restored identity, expired sessions,
disabled sign-in, quota responses and network interruptions. Test all CRUD paths
with customer A, customer B, unauthenticated requests and staff/admin. Attempt
owner changes, role escalation, booking approval, price/payment modification,
unauthorized GPS reads and RPC/view bypasses. Preserve staff dashboard behavior.
Only publish public URL and publishable/legacy anon key to mobile.

The mobile build will require SUPABASE_AUTH_APPROVED=true explicitly as an
operational rollout gate after this review. This flag grants no backend privilege
and cannot replace RLS. Default builds stay local. Enabling the provider, running
SQL, changing policies and authorizing live tests are backend-owner operations.

Rollback must consider already issued anonymous sessions. Disabling new signups
may not revoke existing sessions. Review revocation and access policy rollback
before rollout, retain verified staff access, and protect existing customer data.
Reverting mobile rollout must not erase provider identities or expose cached
records to another identity. Do not delete users as a routine rollback.

Future bookings require server-authoritative pricing, overlaps, status rules and
idempotency. Proposed GPS APIs must authorize per-vehicle access independently.
No production schema or policy change is justified until the exports are reviewed.

## Task022.3 — public.USERS profile contract required
The supplied target fields are user_id,name,email,phone_number,role,created_at,
is_active,updated_at,auth_user_id. This is compatibility preparation, not verified
DDL or permission evidence. No new table is proposed and no executable SQL/RPC
name is supplied. Confirm existing staff/admin records and auth linking first.
Require server-derived auth.uid(), server-generated distinct business UUID and
timestamps, fixed customer role, controlled active state, unique auth_user_id,
idempotent create/owner lookup and customer-only ownership restrictions. Client
contact payloads/IDs/roles are never authorization. Define duplicate/lost-response,
incomplete/inactive/error semantics and response validation. Preserve anonymous
SDK sessions instead of creating a new identity when profile lookup fails.
Contacts are unverified PII; no email/phone recovery is implied. Approve secure
storage/retention, abuse limits and optional verified recovery separately.
See CUSTOMER_REGISTRATION_DESIGN.md; current implementation uses local/fake
storage and an unavailable backend adapter only. No live accounts/records,
Supabase configuration, staff auth or RLS was changed.
