# G-FLEET — BATCH 03: DEVELOPMENT SEEDERS AND MESSAGING UI

## Project Information

- Project: G-FLEET Car Rental and Fleet Management System
- Repository: CAPSTONE-CAR-RENTAL
- Branch: FLUTTER-FRESH-START
- Scope: mobile/g_fleet_mobile/
- Framework: Flutter and Dart
- Backend: Supabase, currently paused
- Target platform: Android

## Batch Objective

Complete the following tasks sequentially:

- Task 015 — Centralized Development Seeders and Mock Data
- Task 016 — Customer Messaging UI and Local Messaging Architecture

Proceed autonomously through both tasks without requiring owner confirmation between ordinary implementation milestones.

The live Supabase database is currently unavailable. All new functionality must be developed and tested locally without connecting to the database.

Do not implement subsequent tasks.

---

# PHASE 0 — INITIAL INSPECTION

Before implementation:

1. Read AGENTS.md and applicable nested instructions if present.
2. Verify the current branch is FLUTTER-FRESH-START.
3. Stop if the branch is incorrect. Do not switch branches.
4. Inspect git status and preserve all uncommitted work.
5. Read README.md and available previous task reports.
6. Read BATCH_02_REPORT.md and BATCH_02_PROGRESS.md.
7. Review docs/SUPABASE_BACKEND_HANDOFF.md.
8. Inspect the authentication controller, repository, session scope and identity lifecycle.
9. Inspect BookingStore and its ownership isolation mechanisms.
10. Inspect existing vehicle sample data, Profile, Messages placeholder and bottom navigation.
11. Inspect existing GPS tracking preparation from Task 012.
12. Run baseline Flutter analysis and automated tests.

The last recorded baseline is 153 passing tests with no analysis issues.

Record actual baseline results rather than assuming the previous results remain valid.

Create:

- BATCH_03_PROGRESS.md
- docs/BATCH_03_REQUIREMENTS.md
- docs/TASK_015_REQUIREMENTS.md
- docs/TASK_016_REQUIREMENTS.md

---

# CONFIRMED PROJECT REQUIREMENTS

Preserve the following requirements:

- Frictionless customer entry without mandatory email/password login.
- Supabase Anonymous Authentication as the proposed production identity mechanism.
- Single physical rental shop.
- Customers physically visit the shop for payment and vehicle handover.
- No online payment functionality.
- Staff and administrators use the separate web dashboard.
- Customer-to-rental-shop messaging.
- Vehicle trackers are handled by the backend and web dashboard.
- Mobile phone GPS is intended for navigation and emergency assistance.
- No hybrid phone/vehicle tracker location-sharing feature.

The backend schema remains unverified.

Do not invent production database tables, columns, policies or API endpoints.

---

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

# TASK 016 — CUSTOMER MESSAGING UI

## 16.1 — Objective

Replace the existing Messages tab placeholder with a functional local messaging prototype.

The manuscript requires communication between customers using the Flutter application and staff or administrators using the web dashboard.

For the initial implementation, use a single rental shop conversation rather than a general-purpose multi-contact messaging system.

This is a provisional UX design decision.

The architecture should remain extensible if the client later requires multiple support conversations.

## 16.2 — Messaging Architecture

Create or extend the existing messages feature directory.

Suggested structure:

lib/features/messages/

- domain/
- data/
- presentation/
- presentation/widgets/

Use the actual project conventions where possible.

Separate:

- Message domain models.
- Conversation domain state.
- Messaging repository contract.
- Local/mock repository.
- Messaging state management.
- Messaging screens and reusable widgets.

Use a testable repository abstraction that can later support Supabase Realtime.

Do not implement actual Supabase messaging during this task.

Do not invent the production messaging schema.

## 16.3 — Message Domain Model

Prepare a practical local message model supporting:

- Stable message ID.
- Conversation ID.
- Sender identity or sender category.
- Message text.
- Creation timestamp.
- Local send state.
- Read/unread information where needed.

Sender categories may distinguish:

- Customer.
- Rental shop staff.

Use the current authenticated or local development identity appropriately.

Do not expose access tokens or authentication credentials.

Use local prototype delivery states honestly.

For example:

- Sending locally.
- Saved locally.
- Failed locally.

Do not display real delivered or read receipts without backend confirmation.

Do not invent actual staff identities.

## 16.4 — Messages Tab

Replace the current Messages placeholder with a rental shop messaging entry screen.

Display:

- SGT Car Rentals conversation.
- Appropriate business avatar or existing branding.
- Most recent message preview, when available.
- Relevant timestamp.
- Unread indicator, when applicable.
- Clear empty state.

The default customer session must not contain fabricated staff messages.

Seeded conversations must appear only when an authorized local development fixture scenario is active.

Tapping the conversation opens the dedicated chat interface.

Maintain existing bottom navigation behavior and state retention.

## 16.5 — Chat Interface

Create a dedicated Material 3 chat screen.

Include:

- App bar with SGT Car Rentals.
- Appropriate avatar or branding.
- Chronologically ordered message bubbles.
- Visually distinct customer and staff messages.
- Message timestamps.
- Scrollable conversation history.
- Multiline text input.
- Send button.
- Empty conversation state.
- Clear local prototype notice.

Keep the design consistent with the existing G-FLEET theme.

Support light and dark modes.

Avoid decorative elements that interfere with readability.

Do not display fake online indicators or promise staff availability.

Do not introduce unapproved business hours or contact information.

## 16.6 — Local Message Sending

Implement local message sending through the mock repository.

Requirements:

- Reject empty and whitespace-only messages.
- Preserve the original content of valid messages where appropriate.
- Prevent accidental duplicate submissions caused by rapid taps.
- Clear the input after successful local submission.
- Preserve or recover message content after a simulated failure.
- Append successful messages to the local conversation.
- Update the conversation preview.
- Handle long messages without overflow.
- Maintain chronological ordering.
- Keep sending responsive.

Use stable local message identifiers.

No message should be transmitted to actual rental shop staff.

Make this limitation visible.

Do not simulate a successful server delivery.

## 16.7 — Mock Staff Messages

Allow fictional staff messages through development fixtures or a debug-only simulation mechanism.

Support testing:

- Incoming staff message.
- Conversation preview updates.
- Unread indicators.
- Chat history updates.
- Reading an unread conversation.

Do not generate fake staff responses in normal customer preview or production authentication modes.

Do not implement AI-generated rental shop replies.

Do not represent simulated responses as real customer support.

## 16.8 — Messaging States

Provide appropriate UI behavior for:

- Empty conversation.
- Loading.
- Available local conversation.
- Sending.
- Local send failure.
- Retry.
- Messaging service unavailable.

When future production messaging is not configured, display an honest unavailable state.

Do not silently allow a real authenticated customer to believe a locally simulated message has been delivered.

In release and profile builds, disable debug simulations and seeded conversations.

Preserve existing clearly identified prototype behavior where applicable.

## 16.9 — Navigation and State Preservation

Integrate chat navigation into the existing routing architecture.

Requirements:

- Android Back returns to the Messages tab.
- Returning from chat preserves relevant state.
- Switching bottom navigation tabs does not duplicate routes.
- Message drafts remain available during ordinary same-identity navigation where appropriate.
- Switching customer identities clears previous private conversation state and drafts.
- Leaving the local preview visit respects the existing lifecycle rules.
- Authentication refresh must not unnecessarily reset same-owner messages.
- Disposed listeners and controllers must not trigger stale UI updates.

Do not introduce a second independent authentication controller.

Use the existing application-owned authentication scope.

## 16.10 — Keyboard and Accessibility

Verify:

- Message input remains reachable when the keyboard is visible.
- Send button remains usable.
- Chat scrolling behaves predictably.
- Long messages wrap.
- Small screen layouts remain usable.
- Enlarged text does not cause overflow.
- Screen reader labels are meaningful.
- Light and dark themes remain readable.

Preserve the existing AuthLayout accessibility correction.

## 16.11 — Future Supabase Realtime Integration Design

Create:

docs/MESSAGING_INTEGRATION_DESIGN.md

Document the proposed future production architecture:

Flutter customer application → Supabase backend → authorized message records → Supabase Realtime → React staff dashboard.

Document requirements for:

- Authenticated customer ownership.
- Conversation authorization.
- Staff participation.
- Message creation.
- Server-generated timestamps.
- Stable message ordering.
- Realtime subscriptions.
- Subscription cleanup.
- Reconnection and history retrieval.
- Duplicate message handling.
- Pagination for long conversations.
- Read receipts, if later approved.
- Rate limiting and spam prevention.
- Message privacy and retention.

Explain that anonymous customers belong to the authenticated database role and must not inherit staff privileges.

Do not invent executable SQL or claim that proposed table names match the existing database.

All future schema and RLS changes require coordination with the backend groupmate.

Do not implement file attachments, voice messages, calls, group chats or push notifications during this task.

## 16.12 — Messaging Tests

Add meaningful automated tests covering:

- Messages tab entry.
- Empty conversation state.
- Opening the chat screen.
- Customer and staff message rendering.
- Local message sending.
- Whitespace validation.
- Duplicate submission prevention.
- Message ordering.
- Conversation preview updates.
- Unread message behavior.
- Failed sending and retry.
- Long text wrapping.
- Keyboard and small screen layouts.
- Light and dark themes.
- Android Back behavior.
- Navigation state preservation.
- Identity isolation.
- Draft cleanup on identity changes.
- Debug-only fixture behavior.
- Honest messaging unavailable states.
- No real backend requests.

Preserve existing tests and unrelated functionality.

Do not weaken tests merely to obtain passing results.

---

# FINAL VERIFICATION

Run:

flutter pub get

dart format lib test

flutter analyze

flutter test

git diff --check

Perform a final scoped code review.

Inspect:

- Authentication compatibility.
- Data ownership and identity isolation.
- Development fixture restrictions.
- Booking regression behavior.
- Messaging state management.
- Navigation and lifecycle cleanup.
- Debug-only feature gates.
- Accessibility.
- Dependency changes.
- Accidental credential exposure.

Fix actionable findings within the authorized scope.

If practical, verify Android debug compilation.

The previous batch encountered Kotlin incremental cache errors involving the C: package cache and D: project directory.

If the same issue occurs, inspect BATCH_02_REPORT.md and reuse its documented process-local Android Studio JBR and Gradle workaround where appropriate.

Do not modify global Windows settings, permanently change the JDK or disable Kotlin incremental compilation globally without authorization.

Do not claim physical Android testing or profile/release verification unless actually performed.

---

# ANDROID MANUAL TESTING CHECKLIST

Prepare a checklist for the project owner covering:

1. Frictionless startup and explicit local preview status.
2. Existing vehicle browsing and search.
3. Existing complete booking workflow.
4. Opening Developer Tools in debug mode.
5. Loading development fixtures.
6. Repeated seeding without duplicated records.
7. Seeded booking details and countdowns.
8. Clearing seeded records without affecting unrelated mock records.
9. Opening Messages.
10. Empty conversation behavior.
11. Local message sending.
12. Incoming fictional staff messages in development mode.
13. Unread indicators and conversation previews.
14. Message failure and retry scenarios.
15. Long conversation scrolling.
16. Keyboard and Android Back behavior.
17. Light and dark themes.
18. Enlarged text and small screens.
19. Identity changes and private data isolation.
20. Debug tools unavailable in profile and release builds.

Clearly distinguish simulated functionality from actual backend integration.

---

# PROGRESS AND INTERRUPTION RECOVERY

Maintain BATCH_03_PROGRESS.md throughout development.

Save checkpoints:

- Before starting each task.
- After implementing each major milestone.
- After significant refactoring.
- After automated testing.
- When encountering a blocker.
- Before intentionally stopping.

Record:

- Current task and milestone.
- Completed work.
- Remaining work.
- Modified files.
- Actual test results.
- Known issues.
- Exact resume instructions.

If execution resources become insufficient, preserve existing work and the most recent checkpoint.

Do not restart completed tasks unnecessarily.

---

# DOCUMENTATION AND REPORTING

Create or update:

- TASK_015_REPORT.md
- TASK_016_REPORT.md
- BATCH_03_REPORT.md
- BATCH_03_PROGRESS.md
- README.md
- docs/MESSAGING_INTEGRATION_DESIGN.md

Document:

- How to activate development fixtures.
- How to reset and clear seeded records.
- Which fixtures are implemented.
- Messaging architecture.
- Local message behavior.
- Identity isolation.
- Debug and release restrictions.
- Actual automated verification results.
- Android build results.
- Remaining limitations.
- Future backend integration requirements.

Return a concise final summary.

Do not paste entire source files, README contents, implementation plans or git diffs unless requested.

---

# GLOBAL RESTRICTIONS

Do not:

- Connect to live Supabase.
- Resume or modify the paused Supabase project.
- Execute SQL.
- Create real customer accounts.
- Create real database seed records.
- Transmit actual messages.
- Modify React web application files.
- Modify backend source or migration files.
- Change staff/admin authentication.
- Weaken authentication ownership boundaries.
- Expose tokens or secrets.
- Implement live GPS tracker integration.
- Implement hybrid phone tracking.
- Implement SOS functionality.
- Implement navigation maps.
- Implement online payments.
- Implement Task 017 or subsequent tasks.
- Discard uncommitted changes.
- Commit, push, merge or switch branches.

Complete Tasks 015 and 016 sequentially.

Begin with Phase 0 and continue autonomously within the authorized scope.