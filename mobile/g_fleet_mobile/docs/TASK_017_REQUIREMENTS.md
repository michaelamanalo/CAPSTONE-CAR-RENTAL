# TASK 017 — SOS AND EMERGENCY RESPONSE UI

## 17.1 — Objective

Create a dedicated emergency assistance interface that customers can access when encountering vehicle problems or roadside emergencies.

The eventual production workflow is:

Customer initiates assistance request → phone GPS coordinates are captured → emergency alert is submitted to the backend → staff receives the alert on the web dashboard.

During this task, all emergency request submission remains local and simulated.

Do not claim that emergency services or rental shop staff have been contacted.

## 17.2 — Feature Architecture

Create or extend the existing emergency/SOS feature directory.

Follow the existing feature-first project architecture.

Separate:

- Emergency domain models.
- Emergency repository contract.
- Local mock implementation.
- Emergency state management.
- Emergency presentation.
- Reusable emergency widgets.

Prepare the feature to consume a shared phone location service from Task 019.

If the service does not exist yet, define a minimal injectable contract with a fake implementation.

Avoid unnecessary architectural complexity.

## 17.3 — Emergency Assistance Entry Points

Provide an easily discoverable emergency assistance shortcut.

Recommended placement:

- Customer Home screen.
- Booking Details screen.
- Navigation screen when implemented in Task 018.

Use the existing visual hierarchy and design conventions.

Do not introduce another bottom navigation tab unless necessary.

Do not redesign unrelated screens.

Do not treat a scheduled mock booking as proof that a real rental is active.

Preserve access to general assistance without requiring an active mock booking.

Any future rental-specific emergency association must be validated by the backend.

## 17.4 — Emergency Assistance Screen

Create a dedicated emergency assistance screen containing:

- Clear emergency assistance heading.
- Prominent SOS or Request Assistance action.
- Current location availability.
- Optional description of the incident.
- Relevant booking reference, when legitimately available.
- Clear local prototype notice.
- Instructions explaining that the prototype does not contact real staff.

Prepare illustrative assistance categories:

- Vehicle breakdown.
- Accident.
- General roadside assistance.
- Other emergency.

These categories are provisional UI choices, not confirmed business classifications.

Do not invent client-specific emergency response procedures.

Do not invent staff phone numbers, shop addresses or emergency contact information.

Make clear that the app is not a replacement for contacting emergency services in a real emergency.

## 17.5 — Confirmation Flow

Prevent accidental SOS activation using an accessible confirmation step.

The confirmation interface should summarize:

- Selected assistance category.
- Optional incident description.
- Available location information.
- Associated booking reference, if applicable.

Allow the customer to cancel before submission.

Avoid complicated confirmation sequences.

The eventual production design should minimize unnecessary delays during a genuine emergency.

## 17.6 — Emergency Domain Model

Prepare a minimal domain model supporting:

- Stable local emergency request identifier.
- Customer identity reference.
- Optional booking reference.
- Assistance category.
- Optional incident description.
- Request timestamp.
- Optional location coordinates.
- Optional location accuracy.
- Location capture timestamp.
- Local request state.

Do not invent a production database schema.

Do not include authentication tokens or tracker API credentials.

Use explicit local prototype states such as:

- Draft.
- Preparing location.
- Saving locally.
- Saved locally.
- Local save failed.

Do not represent a locally saved request as successfully delivered to staff.

Any acknowledgment fixture must be clearly fictional and debug-only.

## 17.7 — Emergency Location Preview

Prepare the emergency interface to display:

- Latitude and longitude when available.
- Location accuracy estimate when available.
- Time of location capture.
- Location unavailable state.
- Stale location warning when relevant.

Never invent coordinates when the location is unavailable.

Do not require GPS availability to prepare a local assistance request.

In Task 017, use injected location fixtures for automated tests.

Connect real phone location access in Task 019.

## 17.8 — Local Emergency Request Behavior

Implement a local emergency repository.

Requirements:

- Stable local request identifiers.
- Duplicate submission prevention.
- Meaningful loading and error states.
- Safe retry behavior.
- Preservation of incident details after failure.
- Correct customer identity isolation.
- No real network transmission.

For authenticated backend identities, clearly indicate that emergency transmission is not configured.

Do not allow a real customer to mistake a simulated request for actual emergency assistance.

Do not automatically send any location or emergency information.

## 17.9 — Emergency Development Fixtures

Extend the existing Batch 03 development fixture system where appropriate.

Prepare deterministic examples for:

- Location available.
- Location unavailable.
- Inaccurate location.
- Local request saved.
- Local request failure.
- Fictional staff acknowledgment.

All seeded emergency examples must:

- Remain debug-only.
- Require explicit fixture activation.
- Respect the existing identity isolation rules.
- Never contact real staff.
- Never appear as authoritative emergency records.

Ensure fixture reset and clear operations do not remove unrelated manually created mock data.

## 17.10 — Future Emergency Integration Documentation

Create:

docs/EMERGENCY_RESPONSE_INTEGRATION_DESIGN.md

Document the future architecture:

Flutter emergency request → authorized backend submission → Supabase PostgreSQL → Supabase Realtime → staff web dashboard.

Include:

- Customer identity verification.
- Optional rental association.
- Server-authoritative timestamps.
- Location capture and accuracy.
- Request deduplication.
- Staff notification and acknowledgment.
- Access control.
- Failure and retry handling.
- Privacy and retention.
- Emergency response procedures requiring client approval.

Do not prepare executable SQL against an unknown database schema.

## 17.11 — Task 017 Verification

Add meaningful automated tests covering:

- Emergency screen entry points.
- Assistance category selection.
- Optional description.
- Confirmation and cancellation.
- Available and unavailable location.
- Local request submission.
- Duplicate prevention.
- Failure and retry.
- Clear prototype messaging.
- Debug fixture restrictions.
- Identity isolation.
- Android Back navigation.
- Small-screen and enlarged-text layouts.
- Light and dark themes.

Run Flutter analysis and automated tests.

Create TASK_017_REPORT.md.

Update BATCH_04_PROGRESS.md before proceeding.

---

