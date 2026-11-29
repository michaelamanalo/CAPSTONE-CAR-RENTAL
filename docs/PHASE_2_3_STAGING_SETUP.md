# G-FLEET Phase 2.3 — Staging Setup and Baseline

**State: staging configuration prepared; connectivity/live verification blocked.** The owner reports that the existing staging database is structurally populated; no fresh schema restore is indicated. The supplied URL/ref match locally, but the API hostname currently returns DNS NXDOMAIN and the Dashboard's actual Reference ID has not been independently confirmed. The local staging environment file is ignored by Git.

## Backend environment contract

`server.js` reads `SUPABASE_URL`, prefers `SUPABASE_PUBLISHABLE_KEY`, and falls back to legacy `SUPABASE_ANON_KEY`; it also reads `BOOKING_ENGINE_ENABLED`, `HOST`, and `PORT`. In staging mode it requires `GFLEET_STAGING_PROJECT_REF` to match the HTTPS Supabase URL host. The staging test harness reads the staging URL/ref, key, disposable marker, role-specific access tokens, and fixture vehicle ID. The publishable key is sent only in the `apikey` header; the caller's Supabase Auth JWT remains in `Authorization: Bearer ...`.

Populate `SUPABASE_PUBLISHABLE_KEY` only with the staging project's value whose format begins `sb_publishable_` (Dashboard → Project Settings → API Keys). A nonempty publishable variable takes precedence; if its format is wrong the backend fails closed instead of silently using another key. Legacy `SUPABASE_ANON_KEY` remains supported when the publishable field is blank. Do not put an `sb_secret_` or `service_role` key in either variable. Never put an access token in the key field.

The local file `.env.staging.local` contains the supplied staging URL/ref, credential and test-fixture slots, and `BOOKING_ENGINE_ENABLED=false`. It is ignored explicitly by `.gitignore`. The `server.js` entry point loads `.env.staging.local` only when `GFLEET_ENV=staging`; staging runtime configuration is built only from that file, and its URL host must match `GFLEET_STAGING_PROJECT_REF`. Otherwise it retains the existing `.env.server` path. Requiring `server.js` from tests does not load either credential file. The staging harness reads that file plus explicitly `GFLEET_STAGING_*`-prefixed process overrides only; it never falls back to generic Supabase environment variables.

For the browser app, run `npm run start:staging`. It validates and loads only the dedicated staging URL/key, disables demo mode for that process, and proxies `/api` to the staging backend's loopback `HOST`/`PORT` (currently `127.0.0.1:4001`). It requires a publishable key or legacy anon JWT (not a service-role key). The regular `npm start` remains in development demo mode and its API proxy defaults to `127.0.0.1:4000`. A safe config-only check that does not launch the app is:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/start-staging-frontend.ps1 -ValidateOnly
```

Run the API locally in PowerShell:

```powershell
$env:GFLEET_ENV = 'staging'
npm run server
```

Stop the process with Ctrl+C. Confirm `HOST=127.0.0.1`; do not bind this local staging process publicly. To check Git ignore status without showing any values:

```powershell
git check-ignore -v .env.staging.local
```

## Baseline status and migration order

> The following baseline guidance is historical and applies only to a blank/new database. The owner reports that current staging already contains the expected schema. Do not follow the baseline-restore steps for this staging project; use read-only staging preflight and reconcile only the booking migration state. Do not repeat production schema extraction.

The repository does **not** contain a complete authoritative base-schema migration for all 14 G-FLEET tables, their types, all columns/defaults, every FK/index/trigger, exact grants, and RLS predicates. The currently available Phase 1 files are incremental identity/RLS changes, not a full baseline. The Phase 2.3 booking-engine migration assumes the baseline objects exist and is not a substitute. Therefore no executable staging baseline migration can safely be generated from current repository evidence; inventing omitted definitions risks schema drift. Obtain a schema-only export or the original complete migration chain from the database owner, review it, and add it as the staging baseline before applying later changes.

Use this order in the dedicated staging project only:

1. **Baseline:** apply the owner-provided complete schema creation chain for `public` and required private objects, types, functions, triggers, indexes, grants, and RLS. For a schema-only restore, first verify the export contains no data statements, owner-specific unsafe grants, or production secrets. No baseline file is currently available here.
2. **Auth UUID linkage:** apply `202611090001_users_auth_uuid_link.sql` only if the baseline does not already include `USERS.auth_user_id`, its FK, and unique partial index. It preserves profile IDs and does not link accounts automatically.
3. **Core read RLS:** apply `202611090003_core_read_rls.sql` only if the baseline does not already include the reviewed Phase 1 core policies. Compare full policy predicates and grants first; do not replay blindly.
4. **Do not apply** `202611090002_reviewed_rls_role_policies.sql` or `PHASE_2_3_REVIEW_ONLY_booking_engine.sql`; they are review/proposal files, not the staging migration path.
5. Run all read-only catalog and data preflight queries in [PHASE_2_3_MIGRATION_PREFLIGHT.md](./PHASE_2_3_MIGRATION_PREFLIGHT.md), plus [phase_2_3_staging_catalog.sql](../supabase/tests/phase_2_3_staging_catalog.sql). Save sanitized results and resolve mismatches.
6. Confirm `btree_gist` is available in the `extensions` schema and the required UUID GiST opclass exists. If missing, enable it in Database → Extensions in staging and re-run catalog checks.
7. Only after owner approval of provisional business rules and a clean baseline/preflight, review and apply `202611110001_booking_transaction_engine.sql` to staging as a separate migration. Do not execute it as part of this setup task.
8. Keep both switches false: Node `BOOKING_ENGINE_ENABLED=false` and database `private.gfleet_booking_engine_settings.enabled=false`. Do not run booking mutation acceptance tests until separately approved; the harness creates durable test rows.

SQL Editor does not update Supabase CLI migration history. If SQL Editor is used, record the exact applied migration names/hashes and have the database owner reconcile the history before any later CLI migration push.

## Missing source-schema evidence

The preflight doc contains read-only queries for the exact columns and types, defaults/nullability, keys/constraints, indexes, triggers/function definitions, RLS and policy predicates, grants, extensions/opclasses, and enum labels/order. Run them on the owner-designated source and staging database using read-only catalog access, then compare sanitized outputs. Do not query or export user names, emails, tokens, or booking notes for baseline verification.

At minimum, the owner must supply/confirm the full definitions for `NOTIFICATIONS` and the baseline creation history; the repo does not establish every supporting-table column, default, FK, index, trigger, grant, or policy. It also does not contain an authoritative production schema dump or complete migration history. Do not infer these definitions from application projections.

## Staging accounts and verification commands

Use dedicated disposable staging identities only: active admin, active staff, customer A, customer B, inactive linked profile, and authenticated user without a linked `USERS` profile. Supply short-lived access tokens via the local ignored file or process environment, never source control or logs. Also provide an active staging vehicle UUID visible to staff, with a known daily rate. Do not reuse production accounts/tokens.

After baseline setup, preflight, business-rule approval, and explicit approval to create test bookings, enter the confirmed staging publishable/anon key and test fixtures into `.env.staging.local`, keep `GFLEET_STAGING_DISPOSABLE=YES`, and run:

```powershell
npm run test:server
npm test -- --watchAll=false
npm run build
node --check server.js
npm run test:booking-staging
```

The first four are local regression/build checks. The final command is a live staging test only when all fixture values are present; otherwise Node reports it as skipped, which is **not** a pass. It creates persistent staging bookings and the harness temporarily enables the application flag inside its isolated in-process server. The database switch must be explicitly enabled by the owner for those tests and returned to false immediately afterwards. Both switches remain disabled now.

No live connection, SQL, migration, or staging acceptance test was run for this setup. The local application switch is confirmed false; the database switch was not queried and may not exist before baseline setup. Keep it disabled and verify before any later booking migration or test. Current blockers are the authoritative complete base schema/migration chain, sanitized catalog comparison, populated staging test identities/vehicle, and separate approval to run the persistent mutation suite.
