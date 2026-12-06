# Passwordless customer registration — Task022.3
December 2, 2026. Mobile only; implementation/verification tracked in task report.

## Identity and entry
Reuse the app-owned CustomerAuthController and Supabase SDK session restoration.
Never create another anonymous identity for a missing profile, failed request,
refresh, reconnect or app resume. Existing ambiguous-signup/history-marker and
identity-loss protections remain authoritative. Profile state is separate from
authentication; a completed form is not proof of backend authentication.
For a resolved authenticated owner, retrieve its profile before showing customer
features: missing profile needs registration, completed active profile restores
Home, unavailable service shows a bounded retry state. Registration cannot be
bypassed by Back or alternate named routes. Debug demo exemption requires actual
debug session evidence and never creates a customer profile.

Default unconfigured development mode uses an explicitly local identity/profile,
never a substitute for a real backend owner. Local identity is random and stable
across restarts rather than IMEI/hardware-derived. Existing mock local identities
remain scoped to their own owner. Same-owner refresh retains completed state;
owner changes cancel/ignore pending reads/writes and detach previous private data.
Fresh unconfigured local entry remains Landing → Continue → required registration;
returning completed local profiles auto-open Home once per Landing mount. Back
then returns to Landing without a redirect loop. Authenticated backend owners
automatically enter the profile gate even when their profile is missing or the
profile service is unavailable. Their recoverable auth failures hide customer
content and deny submissions. The same owner's mounted Home/form state is retained
until recovery; a different owner resets navigation and discards private state.
Resolved mock owners remain local during mock connectivity errors; they never
become verified backend identities. Actual demo sessions stay independent.

## Model and contact validation
public.USERS-compatible fields: user_id (business UUID), auth_user_id (distinct
authentication UUID), name, email, phone_number, role, created_at, updated_at,
is_active. Local provenance/timestamps/role are explicitly prototype values;
none confer server permissions. Forms accept only name/email/phone, never IDs,
role, password or OTP. Trim surrounding whitespace; validate a basic email format
and Philippine09/+63 mobile syntax, normalize to canonical+639xxxxxxxxx.
Formatting does not verify contact ownership or deliverability.
`CustomerProfile.role` is fixed to customer, with separate `isLocal` provenance
and explicit Local customer wording in Profile. JSON's `local_prototype` marker
is local storage metadata, not a proposed public.USERS column or server claim.

## Repository, local storage and failure
An injectable profile repository supplies owner lookup/restoration and idempotent
profile creation. No production table insert/RPC is invented. The default backend
profile path is unavailable until a verified contract is supplied; tests use
fakes, not a live SDK network session. No new custom token store is created.
Local prototype storage may reuse existing SharedPreferences for its local owner
and profile, in a separate namespace from Supabase SDK/history keys. Contacts are
PII; app-private SharedPreferences are not encrypted production PII storage.
No logging of names/emails/phone numbers, contact-based cross-owner lookup, or
permanent hardware identifier. Return only the current owner's validated record.
Foreign/corrupt/inactive/unavailable state must not silently unlock Home or create
a replacement identity. Bound and deduplicate requests, preserve form input on
error and use owner/generation guards against obsolete completions.

## Required future backend contract — no SQL executed
Use the existing public.USERS table only after reviewing sanitized schema,
constraints/grants/RLS/triggers and staff/admin compatibility with the backend team.
A secure backend operation must derive auth_user_id from auth.uid(), generate the
business user_id and timestamps, set the customer role and allowed active state,
and enforce unique auth_user_id. It must be idempotent across retry/lost responses.
The client submits contact fields only; client IDs/roles are not authorization.
Define response validation, incomplete/inactive handling, conflict semantics,
owner-only retrieval and permitted updates, rate limits, retention and PII access.
Never allow customers to select or escalate role, edit another owner, activate an
account or affect staff/admin records. Do not assume a particular RPC name or
policy merely because the schema lists fields. No additional table is proposed.

## Recovery and verification limits
Unverified email/phone cannot recover a lost anonymous session. Future verified
contact linking/recovery requires an explicit approved design; no OTP or recovery
is implemented here. Local prototype data/identity may be lost on app-data deletion;
this does not recover a production account. Production rollout still needs
approved SDK configuration, anonymous-auth enablement, abuse controls, secure
session/PII storage review, backend authorization and separately authorized live
A/B-owner/staff tests. Nothing here enables Supabase, changes RLS or creates real
accounts/records. Physical restart/process-death/keyboard/accessibility and live
backend checks must be distinguished from fake-repository automated verification.

## Batch06 prepared backend adapter (Task024.1)
The previous unavailable-only backend boundary is superseded by an injectable
SDK-backed profile repository. It uses the approved three-input proposed
public.gfleet_customer_register contract and existing USERS owner read policy.
No live connection or RPC deployment is performed; default config approval stays
false and local/demo behavior remains local. Backend failures never import or
fall back to local profiles. SDK auth/history and twenty-second stale-owner guards
remain. See SUPABASE_BACKEND_HANDOFF.md and Batch06 reports for pending server
approvals and actual mocked verification. The former CAPTCHA preparation is
retired; see TASK_024_2_REMOVAL_REPORT.md. created_at without
zone is interpreted as proposed Manila wall-clock time; updated_at is an instant.

## Task024.1.1 application validation
Registration now applies explicit trimmed name1–150/emailmax254 Unicode codepoint
limits (SQLchar_length / Dartrunes.length), basic email syntax and canonical PH
mobileexact13. These apply with unrestricted varchar; future narrower database
bounds additionally apply server-side. Fields remain unverified contacts, with no
ownership/recovery claim. Existing Login validation remains unchanged.
