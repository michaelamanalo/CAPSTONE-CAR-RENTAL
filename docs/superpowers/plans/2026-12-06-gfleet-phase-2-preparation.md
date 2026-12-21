# G-FLEET Phase 2 Integration Preparation Plan

> **For agentic workers:** This task is executed inline by the current worker. Steps use checkbox syntax for tracking.

**Goal:** Prepare booking geofencing for a safely reviewed staging deployment while preserving the existing booking engine, current uncommitted SOS/messaging work, and default-off behavior.

**Architecture:** Keep remote database state untouched. Treat owner-confirmed deployments as evidence in a reconciliation report, not as proof of migration-ledger state. Keep unverified or review-only SQL outside the executable migration baseline, preserve the existing booking transition helper, and validate local backend/frontend behavior with repository tests and a production build.

**Tech Stack:** PostgreSQL/Supabase SQL review, Node.js `node:test`, React Testing Library, Create React App production build, PowerShell offline safety checks.

**Spec:** User request in the conversation; final deliverable report at `docs/GFLEET_PHASE_2_MIGRATION_RECONCILIATION.md`.

## Global Constraints

- No remote database connections, migration execution, activation, deploy, commit, or push.
- No production changes and no modification to unrelated SOS/messaging implementation.
- Preserve all existing bookings, legacy geofences, booking transaction helper, and uncommitted files.
- Keep booking geofencing disabled by default and do not represent worker heartbeat as GPS observations.
- Record actual deployment state as unknown unless independently verified; classify owner-confirmed state separately.

## Review Focus

- Proposal files in migration paths can be misapplied or confused with deployed migrations; keep proposals out of the executable baseline and report their dependency/status.
- RLS historical files were moved in the current working tree; tests must follow the archived paths without reversing those changes.
- Booking pickup must remain usable while the geofence feature switch is false; the geofence SQL remains review-only.
- Candidate registration must be server-authoritative and assignment accepts only opaque candidate IDs.
- Event writes must match booking and vehicle and serialize with return while allowing delayed telemetry within the saved active interval.
- Missing GPS worker/provider readiness must never be presented as live vehicle monitoring.
- SQL integration fixtures commit and are disposable-only; do not execute them here.

---

### Task 1: Reconcile repository migration inventory

**Files:** inspect all tracked/untracked SQL and database documentation; create `docs/GFLEET_PHASE_2_MIGRATION_RECONCILIATION.md`.

- [ ] Classify committed historical proposals, owner-reported installed functions, review-only proposals, and unknown migration-ledger state.
- [ ] Record dependency order and exact owner/read-only verification needed to generate a reproducible baseline.
- [ ] Document deployment checklist, expected outcomes, rollback, and external blockers.

### Task 2: Repair repository-only regression from current migration archive move

**Files:** modify `server.test.cjs`; tests `server.test.cjs`.

- [ ] Update the two static RLS tests to read the existing archived SQL copies under `docs/migration-preparation/legacy-rls-proposals`.
- [ ] Run `node --test server.test.cjs` and confirm the current ENOENT failures are resolved without restoring or deleting any proposal file.

### Task 3: Verify geofence implementation and SQL contracts

**Files:** inspect (edit only if a reproduced defect is found) `docs/GFLEET_BOOKING_GEOFENCE_REVIEW_ONLY.sql`, `server/geofence/administrativeBoundary.cjs`, `src/components/bookings/BookingGeofenceAssignment.jsx`, their existing tests, and the dry-run scripts.

- [ ] Run backend, frontend, dry-run safety, SQL static contract, and production build checks.
- [ ] Report the limits of static/synthetic verification and the live-catalog facts still requiring an owner-approved read-only query.

### Task 4: Final workspace verification

**Files:** all changed files.

- [ ] Run `git diff --check` and inspect `git status`/diff to confirm no unrelated work was overwritten.
- [ ] Report exact tests/build outcomes and any unresolved blocker; do not claim remote migration readiness beyond repository review.
