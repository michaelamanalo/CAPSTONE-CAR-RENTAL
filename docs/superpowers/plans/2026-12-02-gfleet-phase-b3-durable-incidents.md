# G-FLEET Phase B3 implementation plan

> **For agentic implementers:** follow the design in `docs/superpowers/specs/2026-12-02-gfleet-phase-b3-durable-incidents-design.md`. Implement each task test-first and run its named checks before continuing.

**Goal:** Add a review-only schema proposal and locally tested durable processing/API/UI contracts while keeping Supabase staging untouched and feature switches disabled.

**Architecture:** Extend current rows with idempotency and source metadata; one transaction RPC handles an observation and its confirmed transitions. A worker-only backend adapter calls that RPC. Staff list/ack RPCs use caller-authenticated JWTs. The current Alerts page renders persisted geofence alerts alongside existing emergency alerts.

**Files:** `server/geofence/geofenceEngine.cjs`, new `server/geofence/durableProcessor.cjs`, `server.js`, `src/services/api.js`, `src/services/normalize.js`, `src/hooks/useFleetSnapshot.js`, `src/pages/Alerts.jsx`, Alert/server tests, new review-only SQL and verification files under `docs/`, and `package.json` test script.

### Task 1: engine transition outputs and mobile lifecycle rules

- Add tests for confirmed per-geofence entry/exit output, permitted union non-violation crossings, distinct repeated crossings, provisional phone alerts, tracker corroboration, and tracker-only incident resolution.
- Extend the engine to retain per-geofence membership candidates and include `transitions` with confirming observation identifiers in results. Preserve existing incident behavior and simulator output.
- Run Phase A tests.

### Task 2: durable observation processor contract

- Add tests around the real processor using injected RPC transport: simulation rejection, transition identity, one atomic request, source/vehicle context, source error sanitization, retry-safe payload.
- Implement a processor that consumes normalized observations and engine results and calls exactly one privileged processing RPC for the observation.
- Run telemetry and processor tests.

### Task 3: review-only SQL and pre/postflight/rollback

- Add static SQL tests first for table/column assumptions, event type check, partial active uniqueness, non-null idempotency uniqueness, function role gates, recipient booking criteria, and disabled defaults untouched.
- Write exact catalog preflight assertions, one transaction migration proposal, postflight assertions, and rollback steps using supplied schema and existing migration conventions. Do not place the proposal in an auto-discovered migration directory and do not execute it.
- Run SQL static tests and inspect the diff.

### Task 4: protected incident APIs

- Add server tests first for worker-only observation processing, switch-off denial, customer/inactive/anonymous denial, staff/admin list and acknowledgement, idempotent concurrency responses, sanitized database failures, and no acknowledgement-based resolution.
- Implement a server-only worker JWT configuration, one worker RPC transport, staff list/ack routes, and merge durable geofence incidents into `/api/alerts` only when the existing API switch is enabled.
- Run `npm run test:server`.

### Task 5: Alerts page integration

- Add frontend tests first for open/acknowledged/resolved rendering, source/provisional details, persistent acknowledge errors/success, history, and preserved emergency alert behavior.
- Add alert fields in `normalizeAlert`, API acknowledgement, periodic alert refresh, and status-aware rendering. Keep all DEMO simulator state out of this path.
- Run React tests and production build.

### Task 6: final verification and documentation

- Run Phase A, complete server suite, React suite, production build, and `git diff --check`.
- Reconcile implementation status, endpoint contracts, exact file inventory, and staging review instructions. State that the SQL was not executed and FCM/provider integrations are still external.
