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

## Batch 06 / Task024.1 review package
Owner audit now documents the existing USERS schema, unique partial
users_auth_user_id_unique, private.gfleet_core_role(), grants/RLS and booking RPCs
in SUPABASE_SECURITY_AUDIT.md. Earlier statements that every schema detail is
unknown are historical. Exact column lengths, triggers/full policies and effective
function-owner privileges are still unavailable and must be provided/verified.

Proposed signature: public.gfleet_customer_register(p_name text,p_email text,
p_phone_number text). RETURNS TABLE user_id UUID,auth_user_id UUID,name varchar,
email varchar,phone_number varchar,role public.role,created_at timestamp without
time zone,updated_at timestamptz,is_active boolean. PostgREST JSON is a one-row
array for registration. Owner lookup uses the existing USERS SELECT policy and
explicit auth_user_id filter; missing returns no row. Never expose another owner.

Files (all pending review, unexecuted):
- backend_proposals/024_1_customer_register.proposed.sql
- backend_proposals/024_1_customer_register.rollback.sql
- backend_proposals/024_1_verify.readonly.sql
- backend_proposals/024_1_security_tests.md

No extra customer table/index is proposed. Fixed empty search_path, explicit
qualified objects, signed anonymous claim, server-only identity/role/defaultID/
timestamps, existing index conflict inference, no update-on-conflict and restricted
execution isolate this function. Registration must not alter staff/admin/inactive
profiles. Function-definer ownership/RLS bypass is a backend review prerequisite;
no automatic owner escalation or table grants are provided. Proposed creation
created_at uses Manila wall-clock timestamp and updated_at an absolute instant;
confirm this convention with existing profile triggers before deployment.

Task024.1.1 accepts confirmed unrestricted varchar. Server application limits are
trimmed name1–150/email254/phone13; future nonnull varchar bounds additionally
constrain inputs. Missing or wrong types still block the proposal.
A prior same-named function also aborts deployment instead of replacing it.
No error includes submitted contacts. No automatic merging by email/phone.

Next owner actions: supply sanitized missing definitions; approve function owner,
input bounds/timestamp/trigger/idempotence and staff compatibility; authorize a
disposable local security test environment; review/apply only through backend
workflow after approval. Task024.2 Flutter Turnstile wiring is implemented, but
the backend owner must create the Turnstile widget, add the exact staging
Supabase hostname, configure its secret directly in `gfleet-staging`, review
the anonymous-registration SQL and explicitly approve the staging rollout before
any enabled-auth device test. Do not give the app or agent the secret. Task024.3's
first real customer registration requires that review/deployment and customer
phone/USERS/admin-dashboard verification; none is claimed here. Preserve existing
booking engine and confirm past-pickup/competing-Pending business rules before
integration.

Static-review correction: SELECT FOR SHARE requires effective row-lock UPDATE
privilege (or table ownership) as well as SELECT/INSERT; team must inspect definer
privileges/RLS, not add broad client grants. Outer sanitizer maps serialization/
deadlock to GFLEET_REGISTRATION_RETRY and other unexpected failures to unavailable,
allowlisting only fixed application messages. No SQL runtime validation occurred.

Phone column must support the13-character canonical +639xxxxxxxxx value. Proposed
preflight rejects a shorter bound rather than altering USERS or guessing a fix.

## Task024.1.1 compatibility correction — current contract
Queries14–16 confirm unrestricted varchar (NULL bounds), postgres table owner and
SQL Editor with BYPASSRLS but not superuser, enabled/notforced RLS, default UUID,
existing FK/partial unique auth index. This supersedes the earlier bounded-only
preflight requirement; absence of varchar bounds is no longer a deployment blocker.
Server and Flutter now enforce trimmed name1–150/emailmax254 Unicode codepoints,
basic email syntax and normalized PHphoneexact13. NULL varchar bounds accepted;
future nonnull bounds further constrain input. No column/table/index/grant changes.
Definer effective ownership/privileges/triggers and timestamp review remain needed;
postgres nonsuperuser status is not itself a reason to reject this proposal.
SQL files remain unexecuted and pending backend deployment approval. No psql/docker
on PATH or authorized disposable DB identified; security/concurrency/rollback
specifications were updated, not executed. Simulated claims cannot prove actual
Supabase Auth. Signed claim, auth.uid(),role/defaultUUID, existing index/idempotence,
restricted ACL/empty search_path and sanitizer protections remain unchanged.
