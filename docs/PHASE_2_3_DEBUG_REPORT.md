# G-FLEET Phase 2.3 Debugging and Repair Report

**Date:** 2026-11-29  
**Overall status:** BLOCKED — local staging-selection defects are repaired and tested, but neither staging API DNS nor PostgreSQL startup is available for live verification. No database was modified.

## 1. Executive summary

The database password is **not established as the cause** of the repeated `psql` timeouts. The reported pooler hostname resolves to three IPv4 addresses and accepts TCP sockets on 5432 and 6543, but `psql` 19.0 timed out against all three addresses on both ports before receiving a PostgreSQL authentication response. A bounded PostgreSQL SSL-startup probe likewise did not complete. This points to a network path, pooler/listener, or connection-endpoint problem before authentication; this session cannot distinguish among those causes.

The staging API URL in the local staging config is structurally paired with the supplied staging project ref, but `aoeyobbowvqcqaspeskj.supabase.co` returned DNS **NXDOMAIN** from the system resolver and Google DNS-over-HTTPS. The staging Auth endpoint therefore could not be reached. This is strong evidence of an incorrect/stale project ref or an unprovisioned/unavailable API hostname; the actual Dashboard project reference must be checked.

Two verified local staging-selection issues were fixed:

- CRA development mode forced demo data even when a staging operator explicitly requested live mode.
- CRA's fixed API proxy sent staging browser requests to port 4000, while the staging backend is configured on port 4001.

The new staging launcher and proxy keep staging URL/key/backend selection together and reject non-loopback backend targets. The booking flag remains disabled. The candidate SQL migration has not been applied or verified against staging.

## 2. Root cause and connectivity diagnosis

### Confirmed evidence

- The staging API hostname failed local DNS resolution. Google DNS-over-HTTPS returned DNS status `3` (NXDOMAIN) for the same hostname.
- The production API hostname resolved to `104.18.38.10` and `172.64.149.246`; an unauthenticated GET to `/auth/v1/settings` returned HTTP 401. That proves only that the production HTTP/Auth gateway is reachable without credentials, not that a user can authenticate.
- The reported regional pooler hostname resolved to `52.74.252.201`, `52.77.146.31`, and `54.255.219.82`.
- TCP connection attempts to pooler ports 5432 and 6543 opened sockets. **This is not proof of PostgreSQL connectivity.**
- `psql` 19.0 was run with SSL required, a four-second connection timeout, password prompting disabled, and only `SELECT 1`. For both configured project refs and both ports, it timed out against all three resolved pooler addresses. No password was supplied and no PostgreSQL authentication response was received.
- The protocol probe could not complete PostgreSQL SSL negotiation/startup. The diagnostic classifies this as inconclusive rather than claiming that TLS or PostgreSQL works.
- No production query succeeded, and no database writes or production changes were attempted.

### Diagnosis and limits

- **Staging hostname/ref:** DNS NXDOMAIN is confirmed for the configured hostname. Most likely causes are a mismatched project ref/URL or missing/unavailable Supabase API DNS for that project. Confirm the Dashboard's actual ref and project status; do not infer the correct ref from the pooler hostname.
- **Pooler timeout:** the failure occurs before an authentication result. A bad password or username is therefore not supported by the evidence. A TCP-only pass is compatible with a load balancer accepting a socket while PostgreSQL startup traffic is blocked or not answered.
- **Not isolated:** this environment cannot determine whether the pooler/backend, Windows endpoint security/firewall, outbound network policy, ISP, or regional routing is responsible. No firewall rules were changed.
- **Client/server version:** client tools report 19.0 and the owner reports server 17.11. No version incompatibility response was received; the observed timeout occurs before a successful PostgreSQL startup. Version mismatch is not established as the cause.
- **IPv4/IPv6 and pooler mode:** the pooler DNS result observed here was IPv4. The direct database hostname and the project's currently published session/transaction pooler connection strings were not obtained from the Dashboard, so direct IPv4/IPv6 availability, exact pooler region, and correct project-specific username remain to be confirmed there.

## 3. Files and configuration inspected

- Backend and tests: `server.js`, `package.json`, `server.test.cjs`, `server.booking.test.cjs`, `server.config.test.cjs`, and `server.booking.staging.test.cjs`.
- Frontend Supabase and services: `src/services/supabaseClient.js`, `demoMode.js`, `api.js`, `normalize.js`, `tableNames.js`, `demoStore.js`, plus `src/context/AuthContext.jsx`.
- Database: all repository migrations, including `202611110001_booking_transaction_engine.sql`, and the Phase 2.3 catalog/preflight SQL.
- Phase 2.3 docs: implementation report, staging setup, staging verification, staging baseline, migration preflight/runbook, and security review.
- Local environment files were inspected **with all sensitive values redacted**. `.env.local` and `.env.server` select the production project. `.env.staging.local` selects the supplied staging project, has a publishable key configured, has `BOOKING_ENGINE_ENABLED=false`, and has empty staging account-token slots. Its disposable marker and fixture vehicle slot do not satisfy the live harness prerequisites by themselves.
- The configured staging URL host matches `GFLEET_STAGING_PROJECT_REF`. The backend's existing staging code selects only `.env.staging.local`, validates the ref/HTTPS host, prefers `SUPABASE_PUBLISHABLE_KEY`, and forwards the user's JWT rather than using a service-role key.
- No `.env.example` or `supabase/config.toml` exists in the working tree. The tracked `.env.local.example` and `.env.server.example` files were already deleted in the pre-existing worktree; they were not restored or changed. No earlier connection diagnostic script existed under `tools/`.
- The worktree contained numerous pre-existing uncommitted changes. They were preserved; in particular, this task did not alter the pre-existing `server.js` changes or local credential files.

## 4. Connection test results

The diagnostic command used the selected local environment files, with no passwords or tokens:

```powershell
.\tools\diagnose-supabase-connection.ps1 -Environment Both -TimeoutSeconds 2
```

| Target/check | Result | Interpretation |
|---|---|---|
| Staging API DNS | FAIL — no system-resolver result; Google DNS-over-HTTPS returned NXDOMAIN | Auth/API HTTP requests cannot proceed until the ref/hostname is corrected or DNS is restored |
| Staging Auth HTTP | FAIL — hostname could not be reached | No staging auth request reached Supabase |
| Production API DNS | PASS — two IPv4 addresses | DNS only |
| Production `/auth/v1/settings` | PASS — HTTP 401 without credentials | HTTP/Auth gateway reachable; not an authenticated user test |
| Pooler DNS | PASS — three IPv4 addresses | Shared pooler hostname resolves |
| Pooler TCP 5432 / 6543 | PASS — socket only, for both environment profiles | Not a PostgreSQL success |
| Pooler TLS / PostgreSQL startup | INCONCLUSIVE on both ports | No completed PostgreSQL SSL/startup exchange |
| Direct `psql` `SELECT 1` probes | FAIL — timeouts across all three pooler IPs on both ports | No PostgreSQL query or authentication response |
| Client tools | PASS — `psql` 19.0 and `pg_dump` 19.0 found under the standard PostgreSQL install directory | `pg_dump` was version-checked only |

Final diagnostic summary: **10 PASS, 2 FAIL, 8 INCONCLUSIVE** across staging and production. PASS counts include configuration, DNS, HTTP gateway, and TCP socket checks; they do not represent successful SQL queries.

## 5. Staging configuration assessment

- Public API URL/ref: the local staging URL is `https://aoeyobbowvqcqaspeskj.supabase.co` and matches the configured staging ref. Its current DNS result prevents reaching it. The Dashboard's actual ref and project status have not been independently confirmed.
- Browser key: the staging file contains a publishable-key value and a legacy anon-key value; values are not reproduced here. The launcher selects the publishable key and rejects secret-key formats. No service-role key is introduced into browser code.
- Authentication: no staging authentication endpoint response was obtained because DNS failed. No auth tokens were supplied or used.
- Backend selection: existing server code isolates staging from production configuration; local config selects `127.0.0.1:4001`. Production config selects the other project and port 4000.
- Frontend selection: the regular `npm start` remains demo-mode by default. A new `npm run start:staging` explicitly selects the staging URL/key, disables demo mode, and targets the staging backend's loopback address/port. Non-loopback staging backend hosts are rejected.
- Booking feature flag: the staging app flag is explicitly false. Backend logic also treats an unset flag as disabled. The database-side switch was not queried; whether the booking migration is deployed is unknown.
- The `.env.staging.local` file is ignored by Git. It should remain local and must not be copied into source control.

## 6. Phase 2.3 booking engine readiness

### Owner-supplied database facts

The owner reports that staging already contains 14 public application tables, matching expected column counts, six matching enum types, 44 validated constraints, 30 valid/ready indexes, five `gfleet_updated_at` triggers, two existing G-FLEET functions, six authenticated SELECT policies, and six extensions including `btree_gist` 1.7. These findings are recorded as owner-supplied facts, not as catalog queries independently run in this session. **No fresh schema restore or repeat production catalog extraction is indicated.**

Those structural facts do not prove that the booking-engine migration is installed, that `extensions.gist_uuid_ops` exists, that the required private role helper matches the migration contract, or that RPCs work with Auth/RLS. The staging API could not be reached, and no database catalog query ran here.

### Static migration/application review

- The candidate migration checks required tables, the booking/role/vehicle enum labels, RLS/owner expectations, the existing private role helper's security properties, existing booking intervals/overlaps, and `btree_gist`/UUID GiST support. A local change adds a preflight for the application columns used by the booking RPCs. It checks column presence, not the live staging types/defaults.
- It adds a customer/idempotency partial unique index and an Approved/Active GiST exclusion over UUID vehicle IDs using `extensions.gist_uuid_ops` and half-open `tsrange(..., '[)')`. The explicit operator-class/schema requirement must be checked against staging.
- The create RPC uses the linked profile `USERS.user_id` as `BOOKINGS.customer_id`; all RPC identity checks map `auth.uid()` to exactly one active `USERS.auth_user_id`. It does not identify customers by email or use the Auth UUID as the booking owner.
- Create/replay handling is idempotency-key based. Booking inserts/transitions, history writes, and audit writes occur in the same PostgreSQL transaction.
- The migration defines create, availability, approve, reject, cancel, pickup, and return RPCs. Static review found `SECURITY DEFINER`, fixed empty `search_path`, `row_security=off`, `postgres` ownership, default execute revocation, and `authenticated` grants for the public RPC signatures. These properties have not been verified in a live catalog.
- Existing RLS policies are not dropped or recreated. The migration revokes direct client table writes and anonymous SELECT grants while retaining authenticated SELECT paths. This matches the reviewed API pattern but must be compared with the current grants/policy catalog before apply.
- The SQL transaction initializes its private database booking switch to false. The Node application switch is also false by default. Do not infer the existing staging database switch state without querying it.
- The migration is not safe to blindly rerun: inspect staging migration history and object state before deciding whether it has already been applied.
- Existing mocked/static tests pass but do not establish PostgreSQL syntax/catalog compatibility, transaction rollback, concurrency, RLS behavior, or authenticated RPC behavior.

## 7. Changes made

- Added [`tools/diagnose-supabase-connection.ps1`](../tools/diagnose-supabase-connection.ps1): bounded DNS/TCP/PostgreSQL SSL-startup/Auth HTTP diagnostics; discovers PostgreSQL clients and versions; optionally prompts for a database username and hidden password and runs read-only `SELECT 1`; does not log credentials.
- Added [`tools/start-staging-frontend.ps1`](../tools/start-staging-frontend.ps1) and `npm run start:staging`: validates the dedicated staging ref/URL and public key type, sets explicit live mode, and supplies a loopback API target. `-ValidateOnly` checks settings without starting the app.
- Added [`src/setupProxy.js`](../src/setupProxy.js) and removed the fixed package-level proxy. The standard development target remains `127.0.0.1:4000`; staging uses its configured loopback port 4001.
- Updated [`src/services/demoMode.js`](../src/services/demoMode.js): explicit `REACT_APP_DEMO_MODE=false` now overrides the development default while an unset setting preserves the existing demo default.
- Added focused demo-mode and staging-proxy tests.
- Updated the un-deployed booking migration with a fail-fast required-column check and extended its existing static contract test.
- Updated Phase 2.3 setup, baseline, verification, preflight, runbook, implementation, and security-review docs to reflect current staging findings and supersede outdated fresh-baseline/production-extraction assumptions.
- No database SQL was executed, no migration was deployed, no password was reset, no RLS policy was disabled, and no feature flag was enabled.

## 8. Automated test results

| Command | Result |
|---|---|
| `npm run test:server` | PASS — 39 tests, 39 passed, 0 failed |
| `CI=true npm test -- --watchAll=false` | PASS — 2 suites, 7 tests passed |
| `node --check server.js` | PASS |
| `node --check src/setupProxy.js` | PASS |
| `node --check server.frontend-proxy.test.cjs` | PASS |
| `npm run build` | PASS — optimized production build compiled |
| PowerShell parser + `start-staging-frontend.ps1 -ValidateOnly` | PASS — staging URL/key type and loopback target validated without displaying secrets |
| `npm run test:booking-staging` | SKIPPED — 1 test; required staging access tokens are empty. This is not a pass and made no live request. |
| SQL syntax/catalog/integration checks | NOT RUN — no PostgreSQL connection completed |

The frontend tests/build emitted existing React Router/`act()` and Node deprecation warnings; they did not fail. The backend proxy test also emitted a dependency deprecation warning.

## 9. Unresolved blockers

1. The Dashboard's actual staging project ref/URL must be confirmed because the configured API hostname currently returns NXDOMAIN.
2. The pooler endpoint does not complete PostgreSQL startup from this machine. Firewall/endpoint-security, ISP/network policy, project network restrictions, pooler listener health, exact region/host, and IPv4/IPv6 availability remain unisolated.
3. No successful PostgreSQL query, staging Auth call, or live booking/RLS/RPC test occurred. The `psql` password/authentication stage was never reached.
4. Candidate migration deployment/history, live `btree_gist` schema/opclass, `private.gfleet_core_role()` definition, and database feature-switch state remain unknown.
5. Dedicated staging admin/staff/customer/inactive/unlinked tokens are empty. Provisional booking rules still require owner approval before mutation tests.
6. The migration's column-name preflight does not replace checking live column types, defaults, constraints, grants, triggers, and migration history against staging before a separate approved apply.

## 10. Recommended dashboard checks and next steps

**First action:** In the Supabase Dashboard, select the intended staging project and compare **Project Settings → General → Reference ID** and **Project Settings → API → Project URL** to `GFLEET_STAGING_PROJECT_REF` and `SUPABASE_URL` in the local staging file. Do not paste API keys or database passwords into chat or reports. If the Dashboard ref differs, correct only the local staging URL/ref after verifying the target; if it matches, check project status and ask Supabase support why its API hostname returns NXDOMAIN.

Then inspect **Connect → Connection string** for the selected project's Session Pooler and Transaction Pooler: compare the displayed hostname, port, region, database name, and project-specific username with the diagnostic target. Do not copy the password into logs. Review **Project Settings → Database → Network restrictions** read-only and ask the network administrator to verify outbound TCP/TLS access to the Dashboard-provided endpoint on its listed ports; do not disable Windows Firewall or endpoint security. Re-test on another organization-approved network if available.

When SQL Editor is available, the following are read-only and safe for the selected staging project:

```sql
SELECT current_database() AS database_name,
       current_user AS executing_role,
       current_setting('server_version') AS server_version;

SELECT e.extname, e.extversion, n.nspname AS extension_schema
FROM pg_catalog.pg_extension e
JOIN pg_catalog.pg_namespace n ON n.oid = e.extnamespace
WHERE e.extname = 'btree_gist';

SELECT n.nspname AS operator_schema, opc.opcname, am.amname,
       typ.typname AS input_type
FROM pg_catalog.pg_opclass opc
JOIN pg_catalog.pg_namespace n ON n.oid = opc.opcnamespace
JOIN pg_catalog.pg_am am ON am.oid = opc.opcmethod
JOIN pg_catalog.pg_type typ ON typ.oid = opc.opcintype
WHERE opc.opcname = 'gist_uuid_ops' AND typ.typname = 'uuid';

SELECT p.oid::regprocedure AS function_signature,
       pg_catalog.pg_get_userbyid(p.proowner) AS owner_name,
       p.prosecdef AS security_definer,
       p.proconfig,
       pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_can_execute,
       pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute
FROM pg_catalog.pg_proc p
JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'private' AND p.proname = 'gfleet_core_role';

SELECT pg_catalog.to_regclass('private.gfleet_booking_engine_settings') AS booking_switch_table;
```

Only if the last query confirms the private switch table exists, query its state read-only:

```sql
SELECT enabled
FROM private.gfleet_booking_engine_settings
WHERE singleton IS TRUE;
```

After connectivity is restored, use the existing read-only staging preflight and catalog assertions; do not restore the 14-table schema. Confirm whether the candidate migration is already recorded/applied before considering it. Any SQL apply or switch change requires separate explicit approval. Keep the booking engine disabled until real authenticated staging acceptance, concurrency, and transaction-rollback tests pass.
