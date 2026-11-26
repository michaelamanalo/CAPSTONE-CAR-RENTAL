# G-FLEET — TASK 011: CLIENT REQUIREMENTS AND CUSTOMER WORKFLOW REDESIGN

Project: G-FLEET Car Rental Management System
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/ only

## Objective

Update the existing Flutter customer application according to the latest client meeting.

Tasks 001–009 are implemented. The last recorded automated verification passed 132 tests.

The project owner has reported successful Android testing of the booking process, authentication UI, navigation, and UI quality.

Preserve all working functionality unless explicitly superseded by the new requirements.

## 1. Initial Inspection

Before implementation:

1. Read AGENTS.md and applicable nested instructions, if present.
2. Verify the branch is FLUTTER-FRESH-START. Stop if different.
3. Inspect git status and preserve all uncommitted work.
4. Read README.md, BATCH_01_REPORT.md, TASK_009_REPORT.md and BATCH_01_PROGRESS.md.
5. Inspect the complete relevant Flutter architecture.
6. Inspect available project requirements and backend contracts read-only.
7. Identify all dependencies on the existing authentication, booking, location and Profile workflows.

Save this task's requirements in docs/TASK_011_REQUIREMENTS.md.

Create TASK_011_PROGRESS.md before implementation.

## 2. Client Requirements

The following requirements supersede conflicting temporary assumptions from previous tasks:

- Customers should be able to book quickly.
- Security must be maintained.
- Conventional email/password customer login is proposed to be removed.
- Customer identification should be assigned automatically.
- The business operates only one physical rental branch.
- Customers must physically visit the rental shop.
- Online payment is not supported.
- The application facilitates booking, not remote payment or vehicle handover.

Do not invent additional client policies.

Automatic anonymous authentication is the proposed technical implementation, not yet a production backend authorization.

## 3. Customer Entry Redesign

Remove mandatory email/password authentication from the normal customer journey.

The proposed customer experience is:

Open application → automatic local preview session → customer dashboard → vehicle browsing and booking.

Retain the existing Landing screen if it provides useful branding or introduction, but do not require registration or credential entry.

Preserve existing authentication screen implementations temporarily if they may be useful for future recovery or development.

Remove them from the normal customer booking flow.

Do not permanently delete working authentication code unnecessarily.

Do not modify staff/admin authentication.

## 4. Automatic Customer Identity Preparation

Prepare an authentication/session abstraction compatible with future Supabase Anonymous Authentication.

Requirements:

- Distinguish local prototype state from real authenticated state.
- Permit the current frontend to simulate frictionless customer entry.
- Do not claim that local preview sessions provide real authentication.
- Do not use IMEI, hardware serial numbers, MAC addresses or advertising IDs.
- Do not derive authentication credentials from device information.
- Do not treat customer identifiers as authentication secrets.

Prefer the existing session architecture where appropriate.

If a local installation identifier is useful, use an app-scoped random identifier and clearly document its limitations and reset behavior.

Do not introduce a permanent hardware identity or collect unnecessary permissions.

The future production identity must come from the backend authentication provider, not from a trusted client-supplied ID.

Do not enable anonymous authentication on a real Supabase project during this task.

## 5. Booking Form Redesign

Remove the temporary Sample branch A and Sample branch B selection controls.

The client operates one physical rental shop.

Customers must still provide:

- Selected vehicle.
- Pickup date and time.
- Return date and time.

Preserve:

- Existing date/time validation.
- Rental duration calculation.
- Estimated price calculation.
- Review navigation.
- Editing without loss of form data.

Replace the previous location-selection requirement with a single-branch rental arrangement.

Keep the branch name/address configurable or use clearly labeled temporary wording such as Rental Shop until the actual business information is supplied.

Do not invent an address or coordinates.

Update models, validation and tests consistently where necessary.

## 6. Booking Review

Update Booking Review to display:

- Selected vehicle.
- Pickup and return schedule.
- Rental duration.
- Estimated rental cost.
- Single rental shop arrangement.
- Clear physical-visit requirement.
- Clear mock-data disclaimer.

Explain that no online payment is required or processed through the application.

Preserve the existing Edit Booking behavior.

## 7. Booking Confirmation

Maintain duplicate-safe local booking confirmation.

After confirmation, display:

- Local booking reference.
- Booking summary.
- Instructions to visit the rental shop.
- Notice that payment and vehicle handover occur physically.
- View My Bookings action.

Do not imply that the booking has been approved by staff or that a vehicle has been reserved in the real fleet.

The confirmation remains a local mock example.

Do not introduce real payment, staff approval or reservation submission.

## 8. My Bookings and Booking Details

Update existing booking displays to reflect the single-branch arrangement.

Remove obsolete sample branch labels.

Preserve:

- Reactive BookingStore integration.
- Stable booking identifiers.
- Newest-first ordering.
- Stored pricing snapshots.
- Booking Details navigation.
- Safe unavailable states.
- Schedule-only countdown.
- Existing session isolation and cleanup.

Do not introduce real booking statuses without approved requirements.

## 9. Customer Profile Redesign

Update Profile to reflect frictionless customer access.

Remove mandatory Login and Register actions from the normal customer journey.

Display appropriate customer/session information, clearly labeled as local prototype data where applicable.

Retain:

- My Bookings shortcut.
- Existing bottom navigation.
- Suitable support information.
- Debug-only development behavior where still necessary.

Do not invent personal information.

Do not implement a fake account recovery system or claim that local identity is secure authentication.

Document how Profile should eventually use a real Supabase anonymous user session.

## 10. Security Architecture Documentation

Create docs/CUSTOMER_AUTH_DESIGN.md.

Document the proposed production architecture:

- Supabase Anonymous Authentication.
- Backend-generated customer user IDs.
- Session restoration.
- Row Level Security.
- Customer ownership of booking records.
- Separation of customer and staff/admin privileges.
- Abuse prevention and rate limiting.
- Staff verification at the physical rental shop.
- Lost-phone and app-reinstallation recovery limitations.
- Optional future account recovery.

Explicitly identify all changes that require coordination with the backend developer.

Do not enable anonymous sign-ins or change existing database policies.

## 11. Preserve Existing Features

Preserve:

- Vehicle catalog.
- Search and category filters.
- Vehicle Details.
- Booking pricing rules unless explicitly superseded.
- Booking Review/Edit behavior.
- Duplicate confirmation prevention.
- My Bookings.
- Booking Details countdown.
- Navigation and scroll state.
- Light/dark themes.
- Accessibility corrections.
- Android Back behavior.

Update superseded tests to reflect approved changes without weakening unrelated regression coverage.

## 12. Verification

Add or update meaningful tests for:

- Frictionless customer entry.
- No mandatory email/password login.
- Clear distinction between preview and real authentication.
- Single-branch booking form.
- Booking validation without location selectors.
- Correct rental pricing.
- Review/Edit behavior.
- Physical-shop instructions.
- No-online-payment notices.
- Duplicate booking prevention.
- My Bookings and Booking Details compatibility.
- Customer Profile.
- Session isolation and cleanup.
- Existing navigation and accessibility behavior.

Run:

flutter pub get
dart format lib test
flutter analyze
flutter test
git diff --check

Perform a final scoped code review.

Report actual results.

## 13. Progress and Interruption Recovery

Maintain TASK_011_PROGRESS.md throughout development.

Update it:

- Before each implementation milestone.
- After significant changes.
- After running tests.
- Before intentionally stopping.

Record:

- Completed work.
- Incomplete work.
- Modified files.
- Actual verification results.
- Known issues.
- Exact resume instructions.

If usage or execution resources become insufficient, preserve existing work and save the latest checkpoint.

Do not mark Task 011 complete unless implementation and required automated verification pass.

## 14. Documentation and Reporting

Create TASK_011_REPORT.md.

Update README.md and relevant progress documentation.

Include:

- Implemented features.
- Important files changed.
- Revised customer journey.
- Authentication architecture decisions.
- Single-branch booking changes.
- Actual test results.
- Known limitations.
- Remaining client questions.
- Backend integration dependencies.
- Android manual testing checklist.

Return the task report or concise summary only.

Do not paste the full README, source code or git diff unless requested.

## 15. Restrictions

Do not:

- Implement Task 012.
- Connect real GPS trackers.
- Enable real Supabase anonymous authentication.
- Perform database operations.
- Modify backend or web files.
- Modify staff/admin authentication.
- Implement online payments.
- Collect hardware identifiers.
- Embed secrets in the application.
- Invent unapproved business policies.
- Discard uncommitted changes.
- Commit, push, merge or switch branches.

Complete Task 011 only.