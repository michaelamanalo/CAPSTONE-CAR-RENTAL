# TASK 015 — CENTRALIZED DEVELOPMENT SEEDERS AND MOCK DATA

## 15.1 — Objective

Establish a reusable, deterministic development data system that supports frontend development, demonstrations and automated testing without requiring Supabase.

Development seed data must be distinct from actual production records.

Avoid scattering unrelated hardcoded sample data throughout presentation widgets.

## 15.2 — Seeder Architecture

Inspect existing architecture before choosing a location for centralized development fixtures.

A possible structure is:

lib/core/development/

- development_fixtures.dart
- development_seed_controller.dart

Alternatively, retain feature-specific fixtures where that better matches existing architecture.

Do not introduce unnecessary architectural complexity.

Separate:

- Development data definitions.
- Seed generation and installation.
- Feature repositories and stores.
- Presentation.

Use stable identifiers and injectable reference times for deterministic testing.

Do not create database seed scripts because the real database schema is unavailable.

## 15.3 — Development Seed Controls

Provide a clearly identified debug-only mechanism for loading development fixtures.

Prefer a dedicated Developer Tools section accessible through the existing debug Profile or development entry flow.

Support:

- Load development sample data.
- Reset development sample data.
- Clear development sample data.
- Display whether a seeded development scenario is active.

Requirements:

- Seeding must be explicitly initiated.
- Do not automatically populate every new customer session.
- Repeated loading must not duplicate records.
- Seed operations must not call Supabase.
- Seed operations must never affect actual backend records.
- Seed controls must be unavailable in profile and release builds.
- Seed operations must be restricted to isolated local development identities.
- Never inject fictional customer records into a real authenticated customer's session.
- Do not silently delete manually created mock bookings.
- Document precisely which records are affected by Reset and Clear.

Preserve existing preview behavior unless explicitly superseded.

The existing public sample vehicle catalog may remain available as a clearly labeled prototype catalog. Do not confuse it with the new opt-in development seed system.

## 15.4 — Vehicle Fixtures

Review and reuse existing sample vehicles.

Preserve existing sample rates and categories unless changes are necessary for a specific test fixture.

Prepare representative data for:

- Sedan.
- SUV.
- MPV.
- Other categories only when supported by existing models or justified for development.

Where supported by existing domain models, provide:

- Stable vehicle ID.
- Vehicle make and model.
- Category.
- Seating capacity.
- Transmission.
- Fuel type.
- Sample daily rental rate.
- Local image or icon placeholder.
- Illustrative availability information.

Do not invent actual SGT Car Rentals inventory.

Do not download unauthorized vehicle photographs.

Do not present mock availability as authoritative fleet availability.

Avoid unnecessary changes to Vehicle Details and catalog filtering.

## 15.5 — Booking Fixtures

Prepare deterministic sample bookings demonstrating:

- Upcoming rental schedule.
- Rental within its scheduled period.
- Rental whose scheduled return has passed.
- Multiple bookings belonging to the same development identity.
- Different vehicle selections and rental durations.

Use the existing booking domain models and BookingStore where appropriate.

Preserve:

- Single rental shop.
- Existing estimated pricing rules.
- Stored pricing snapshots.
- Existing local booking references.
- Newest-first ordering.
- Booking Details navigation.
- Schedule countdown.
- Duplicate-safe confirmation.

Do not introduce production booking statuses that have not been approved.

Distinguish scheduled time conditions from authoritative rental status.

For example, a passed return time does not automatically prove that a vehicle has been returned.

If future status demonstrations are useful, represent them as isolated development scenarios rather than changing production booking semantics.

Ensure seeded booking identifiers do not collide with manually created mock booking identifiers.

## 15.6 — Development Customer Identities

Prepare fictional customer fixtures compatible with the current authentication architecture.

Requirements:

- Reuse existing local preview and debug demo mechanisms.
- Use clearly fictional customer references.
- Never construct fake Supabase access tokens.
- Never claim development fixtures are real authenticated accounts.
- Do not change the authoritative backend identity mechanism.
- Do not interfere with the nonsecret project identity marker.
- Preserve session restoration and identity-loss protections.
- Ensure all seeded private records are isolated by development identity.

Do not add real email addresses, phone numbers or personal information.

## 15.7 — Messaging Fixtures

Prepare reusable fictional conversations between a customer and the rental shop.

Examples may include:

- Questions about vehicle availability.
- Pickup schedule clarification.
- Rental requirements.
- Questions about visiting the physical shop.
- General rental assistance.

Prepare representative cases:

- Empty conversation.
- Conversation containing customer and staff messages.
- Unread staff message.
- Long conversation requiring scrolling.
- Long text message requiring wrapping.
- Simulated send failure.
- Multiple message timestamps.

Use stable fictional message identifiers and deterministic timestamps.

Do not imply that actual staff members sent the messages.

Do not promise unconfirmed prices, discounts, refunds or booking approvals.

Coordinate these fixtures with the messaging domain models implemented in Task 016.

## 15.8 — GPS and Emergency Fixtures

Inspect the existing tracking domain models from Task 012.

Reuse existing mock tracking data where appropriate.

Prepare or retain isolated fixtures for:

- Tracker not configured.
- Tracking data unavailable.
- Last known location.
- Stale location.
- Integration error.

Do not add customer fleet monitoring screens.

Do not expose tracker credentials.

If no emergency alert domain model exists yet, document the planned emergency fixture requirements and defer implementation until Task 017.

Do not implement emergency response functionality during this batch.

Do not implement hybrid tracking or continuous phone location sharing.

## 15.9 — Data Isolation and Lifecycle

All new development fixtures must respect the existing authentication and booking ownership boundaries.

Verify:

- Identity A cannot access identity B's seeded records.
- Leaving a development session clears or detaches its private state according to existing lifecycle rules.
- Temporary connectivity failures do not leak data between identities.
- Seeded data cannot migrate into a real authenticated session.
- Loading fixtures does not create backend accounts.
- Clearing fixtures does not clear authentication credentials.
- Existing session markers and identity restoration remain unchanged.

Preserve existing memory-only mock booking semantics.

Do not add persistent customer data storage unless explicitly required and justified.

## 15.10 — Task 015 Verification

Add meaningful tests for:

- Deterministic fixture generation.
- Stable identifiers.
- Duplicate-free seeding.
- Seed clearing and resetting.
- Preservation of non-seeded mock records.
- Booking reference collision prevention.
- Development identity isolation.
- Existing booking compatibility.
- Debug-only development controls.
- No backend dependency.

Run Flutter analysis and automated tests.

Create TASK_015_REPORT.md.

Update BATCH_03_PROGRESS.md before proceeding to Task 016.

---

