# Supabase mobile configuration

## Prerequisites and owner actions
The repository audit found no backend/schema/web sources. Supply the sanitized
exports requested in SUPABASE_BACKEND_HANDOFF.md. Verify all customer/staff/RLS,
trigger, storage and GPS access before enabling anonymous users. In an approved
staging project, the backend owner enables anonymous sign-ins in Supabase Auth
settings, reviews CAPTCHA/rate limits and permits live testing explicitly.
This batch enabled no project settings and created no live accounts.

## Public build configuration
Only use the project HTTPS root URL and publishable key or legacy anon key.
Service role, secret keys, passwords, administrative tokens and tracker keys
are forbidden. Treat the approval define as deployment configuration, never
authorization. It defaults to false. URL/key checks are local format screening,
not proof of a safe project or valid server credential.

After backend review and authorization, an example staging build is:

    flutter run --dart-define=SUPABASE_URL=https://PROJECT.supabase.co --dart-define=SUPABASE_PUBLIC_KEY=sb_publishable_PLACEHOLDER --dart-define=SUPABASE_AUTH_APPROVED=true

Replace placeholders only with public client values. Do not put secrets in
command history, build arguments, source or config files. With missing, invalid
or unapproved config the app displays local preview and makes no SDK auth calls.
Production authentication failures display recovery/retry information. No fake
identity is reported as authenticated. Development demo remains debug-only.

## Session lifecycle
The app owns one auth controller and configured SDK client. Initialization,
restoration and sign-in are single-flight. SDK persistence, refresh and lifecycle
handling retain credentials. The application stores only a separate project-scoped
boolean safety marker indicating a session or ambiguous creation attempt may
exist. It contains no token or user ID. It survives restart to prevent silent
replacement when SDK session recovery fails. Definite rejected signup responses
can clear a new attempt marker and be retried. Temporary/ambiguous failures do not.

Recovery-required state does not offer a destructive replacement or sign-out
action. Retry attempts restore the existing identity. Clearing app data/uninstall
can lose both SDK session and marker. Reinstall or another phone can result in
a new identity with no access to the old one. Future verified phone/email linking
or secure staff recovery requires client approval and backend design.

SDK default Flutter persistence uses SharedPreferences. It is SDK-managed but
is not hardware-backed encrypted storage. Review device threats, backup policy
and supported secure SDK LocalStorage options before production. No custom token
serialization/storage was implemented. SDK auth URL detection is disabled since
this customer flow has no email/OAuth callback requirements.

## Troubleshooting
- Missing configuration or approval shows explicit local preview. Check public
  build values and rebuild. Retry cannot change compiled configuration.
- Network/timeout shows controlled retry. No automatic signup loop is used.
- Disabled anonymous auth, CAPTCHA requirements, invalid public key or quotas
  produce a sanitized failure. Backend owner checks dashboard and logs safely.
- Lost/invalid saved identity shows recovery guidance. Do not clear application
  data as a routine fix if existing identity must be retained.
- Windows Flutter plugins require link support. This environment used ignored
  workspace-local plugin junctions after pub initially failed on symlink creation.
  Other Windows hosts may need Developer Mode or administrator-enabled symlinks.
- Main Android manifest includes INTERNET for profile/release authentication.
  No cleartext exception or hardware/location permission is added.

## Verification
Local automated tests use injected mocks and mocked SDK HTTP responses. They
never contact the placeholder URL or a Supabase project. Verify actual storage
restoration, background refresh, quota/CAPTCHA behavior and backend isolation
in approved staging before production. SDK usage was checked against the official
Flutter references and installed 2.18.3 source.
[Flutter initialization](https://supabase.com/docs/reference/dart/initializing)
[Anonymous sign-in](https://supabase.com/docs/reference/dart/auth-signinanonymously)

## Batch 06 staging boundary (December 2, 2026)
Owner-supplied projects: G-Fleet=production; gfleet-staging=only future development
integration target. config/staging.local.json exists and git check-ignore confirms
it is ignored. Contents were not read/printed/modified; the owner reports its
SUPABASE_AUTH_APPROVED remains false. Do not pass it to live runs or set approval
true in this batch. No accounts/dashboard/SQL changes are authorized.
Owner reports anonymous sign-ins/manual identity linking disabled, email
confirmation enabled, signup enabled, CAPTCHA disabled and anonymous signup rate
limit30/hour/IP; those settings were not independently inspected by the agent.

Task024.1 adds an SDK-backed profile adapter prepared for USERS owner SELECT and
three-input gfleet_customer_register RPC. Mock transport verifies it; the proposed
RPC is not deployed. Existing auth approval gate, SDK persistence/history and
recovery protections remain authoritative. Local mode and debug demo stay local.
No local contact profile is automatically uploaded after switching to backend.
Approval alone is not enough for rollout: backend schema/owner/RLS/CAPTCHA review,
reviewed migration and separate disposable/staging security verification precede
Task024.2 authorization. Never use the production project's configuration here.
See CAPTCHA_PREPARATION.md and backend_proposals/024_1_security_tests.md.
