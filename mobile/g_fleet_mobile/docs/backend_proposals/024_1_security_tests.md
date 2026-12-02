# Task024.1 SQL verification specification — NOT EXECUTED

Only run against an explicitly authorized disposable local database containing
sanitized representative schema/functions/triggers and test auth identities.
No such database is authorized/available in this session. Never point these
checks at shared staging or production. SQL proposal is pending backend review.

Preflight: inspect USERS exact types/lengths/defaults/nullability/FKs/triggers;
existing partial unique index definition/validity; private.gfleet_core_role body;
all policies/table grants and role memberships. Confirm server-created_at Manila
local and updated_at instant convention with team. Inspect migration creator and
effective definer privileges/RLS behavior; a caller must not own/replace function.
Proposal intentionally refuses an existing same-named function (including overloads)
and missing/wrong varchar types. NULL bounds are valid unrestricted varchar. Verify
any future bounded columns without altering them. Record PostgreSQL version/isolation.

Before/after snapshots: table definitions, grants, policies, public function bodies,
index definitions, existing staff/admin/customer rows, booking/geofence behavior,
Realtime membership and Storage. Only this new function/ACL may differ.

| Case | Required assertion |
| --- | --- |
| PUBLIC/anon execution | has_function_privilege false; execution denied before body |
| authenticated without uid | GFLEET_AUTH_REQUIRED; no inserted row |
| normal non-anonymous signed user | GFLEET_ANONYMOUS_REQUIRED; no mutation |
| valid signed anonymous identity A | one active customer, auth_user_id=A, new default businessUUID !=A, normalized contacts, server times |
| three-input boundary | only p_name,p_email,p_phone_number accepted; attempts to pass IDs/role/active/timestamps fail |
| repeat request/different contacts | same original ID/contacts/timestamps, no update, one row |
| concurrent same owner, two connections | one row, same returned ID; READ COMMITTED wait then read winner; stricter isolation safe sanitized retry |
| lost-response retry | restore same auth identity, return original row, no new signup/profile |
| staff/admin existing profile with anonymous claim in privileged local harness | GFLEET_PROFILE_RESTRICTED, role/active/contact unchanged |
| inactive customer | restricted, no reactivation/update |
| customer A/B isolation | A cannot retrieve B through ordinary authenticated client SELECT; RPC has no owner argument and never returns B |
| client metadata escalation | app_metadata/user_metadata role strings do not change authorization; only signed is_anonymous boolean accepted |
| empty/null/whitespace contacts | sanitized validation error, no row |
| malformed email/PH number | rejected; no contact ownership claim |
| 09/+63 plus whitespace/hyphen | exact +639xxxxxxxxx; no other prefixes accepted |
| application limits | trimmed name1/150 accepted,0/151 rejected; email254 accepted/255 rejected; count Unicode codepoints, not UTF16 units; canonical phone exactly13; no PII error detail |
| unrestricted/future bounded varchar | NULL bounds accepted; future nonnull bounds additionally enforced; wrong/missing column types rejected; bounded phone<13 blocks preflight; no column alterations |
| extra constraint/trigger failure | sanitized unavailable error, no PII detail, rollback statement |
| existing invalid/incomplete customer | restricted, not silently overwritten or merged by email/phone |
| SECURITY DEFINER hardening | proconfig search_path empty, known trusted owner, PUBLIC/anon no EXECUTE, authenticated only intended grant, no hostile-schema resolution |
| owner/RLS mismatch | fail closed; do not add broad table grants or disable RLS to fix deployment |
| rollback | remove only exact new function/ACL, no CASCADE, rows and old objects preserved |
| compatibility | existing staff/admin login/helper and every booking RPC/history/audit/overlap restriction unchanged |

Use verified JWTs through a disposable test gateway for end-to-end claim tests.
Privileged local SET request.jwt.claims simulation can test branches, but does not
prove JWT signature validation or represent app authorization. Test anon database
role separately from a Supabase anonymous user (authenticated DB role).
No live penetration/integration claim follows from static review or mock tests.

## Task024.1.1 fixtures (not executed)
Run all preceding auth/concurrency/rollback cases with the confirmed unrestricted
varchar schema. Repeat with an independently authorized disposable fixture of
future bounded varchar columns (never ALTER shared USERS): check application
limit and smaller column limit both apply. At150name/254email boundaries include
nonBMP Unicode and surrounding whitespace. Compare client normalization to SQL.
Retain UUID-default/unique FK, staff/inactive, concurrent-idempotence and rollback
assertions. Simulated request.jwt.claims tests do not validate actual Supabase
JWT signatures, CAPTCHA or anonymous signup. No localDB/runtime available here.
