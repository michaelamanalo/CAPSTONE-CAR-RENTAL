# TASK 021 — OFFLINE AND CONNECTIVITY HANDLING

## 21.1 — Objective

Improve application reliability when internet connectivity or external services are unavailable.

The application must provide honest service availability information, bounded loading states and appropriate recovery actions.

This task must not implement real database synchronization.

## 21.2 — Inspect Existing Error Handling

Review:

- Anonymous authentication initialization.
- Session restoration.
- Authentication retry behavior.
- Identity-loss protection.
- Local booking workflow.
- Messaging availability and local save failures.
- Emergency request preparation.
- Navigation availability.
- Geolocator location requests.
- Notification Center.
- Application lifecycle handling.

Identify duplicated or inconsistent error handling.

Preserve the security corrections introduced in Batch 02.

## 21.3 — Connectivity Architecture

Prepare a small, reusable connectivity abstraction where appropriate.

Distinguish:

- Network interface available.
- Network interface unavailable.
- Connectivity unknown.
- Backend unavailable.
- External service unconfigured.
- Authentication unavailable.

A Wi-Fi or mobile network connection does not guarantee internet access or backend availability.

Do not treat connectivity indicators as proof that Supabase or Google Maps is operational.

Inspect existing dependencies before adding anything.

If a connectivity package is justified, use a compatible stable dependency and document the reason.

Avoid unnecessary dependencies and unrelated package upgrades.

Use injectable fake connectivity implementations for automated tests.

Do not probe arbitrary external servers merely to determine internet availability.

## 21.4 — Shared Service Availability States

Standardize service availability and error presentation where practical.

Support meaningful distinctions between:

- Available local prototype.
- Offline.
- Temporarily unavailable.
- Not configured.
- Authentication required.
- Request timed out.
- Permission denied.
- Unknown availability.

Provide appropriate recovery actions.

Avoid a generic offline message that incorrectly describes a permanently unconfigured feature.

## 21.5 — Offline Indicators

Introduce a nonintrusive connectivity indicator where useful.

Possible behavior:

- Show an offline banner when network unavailability is established.
- Explain which functions remain available.
- Explain which functions require external services.
- Allow explicit retry where appropriate.
- Remove or update the indicator when conditions change.

Requirements:

- Do not obscure important controls.
- Do not block local vehicle browsing.
- Do not interrupt emergency assistance preparation.
- Do not repeatedly display unnecessary dialogs.
- Do not falsely claim reconnection to Supabase.

Integrate with the existing theme and accessibility patterns.

## 21.6 — Authentication Recovery

Preserve and verify the existing anonymous authentication architecture.

Ensure:

- Temporary connectivity loss does not create another anonymous identity.
- Existing recoverable identity information is retained appropriately.
- Retry remains bounded.
- Multiple retry taps do not cause duplicate requests.
- Authentication listeners remain correctly managed.
- Local preview is never represented as real authentication.
- The existing nonsecret project identity marker remains effective.
- Identity-loss recovery protections are not weakened.

Do not introduce an insecure offline authentication bypass.

Do not connect to live Supabase to test these behaviors.

## 21.7 — Booking Behavior Without Internet

Preserve the current local booking prototype.

Requirements:

- Sample vehicle browsing remains usable.
- Local booking forms remain usable.
- Existing local pricing calculations remain usable.
- Mock booking creation remains clearly identified.
- Local booking details and countdown remain usable.

Document future production limitations:

- Cached vehicle availability is not authoritative.
- A booking request cannot be represented as accepted without backend confirmation.
- Authoritative pricing must be validated by the backend.
- Reservation conflicts require backend validation.

Do not implement real offline booking queues.

Do not automatically submit local bookings when connectivity returns.

Do not introduce persistent booking storage.

## 21.8 — Messaging Behavior Without Internet

Ensure:

- Existing local message behavior remains functional in approved preview modes.
- Unsent drafts remain available during ordinary same-owner navigation.
- Failed saves retain recoverable text.
- Retry behavior remains duplicate-safe.
- Real backend identities see honest service unavailability.
- No local message is represented as actually transmitted.

Do not implement an automatic outbound messaging queue.

Do not send messages on reconnection.

Do not introduce background synchronization.

## 21.9 — Emergency Behavior Without Internet

Ensure that emergency assistance preparation remains accessible during connectivity loss.

Requirements:

- Customers can view the SOS interface.
- Phone GPS acquisition may still be attempted when explicitly requested.
- Location availability must remain distinct from network availability.
- Assistance information may be prepared locally.
- The interface clearly states that actual staff notification is unavailable.
- No emergency delivery or acknowledgment is falsely displayed.
- Real emergency guidance must not encourage reliance on an unavailable prototype.

Do not automatically queue or transmit emergency alerts when connectivity returns.

Do not implement actual emergency service contact.

## 21.10 — Navigation Behavior Without Internet

Preserve the existing navigation interface.

Distinguish:

- Phone location available.
- Map provider unavailable.
- Destination search unavailable.
- Routing unavailable.
- Development-only route simulation.

Do not claim that GPS acquisition alone enables navigation.

Do not fabricate map data or driving directions.

Do not download map tiles or implement offline map storage during this task.

## 21.11 — Lifecycle and Recovery

Verify behavior during:

- App startup without connectivity.
- Network interface loss.
- Network interface restoration.
- App backgrounding.
- App resuming.
- Returning from Android Settings.
- Authentication state changes.
- Navigation away from pending requests.
- Repeated retry actions.

Ensure stale asynchronous results cannot expose previous customer state.

Avoid retry storms and duplicate subscriptions.

Do not introduce continuous background connectivity monitoring.

## 21.12 — Offline Architecture Documentation

Create:

docs/OFFLINE_AND_CONNECTIVITY_DESIGN.md

Document:

- Connectivity detection limitations.
- Local feature availability.
- External service availability.
- Authentication recovery.
- Future booking synchronization requirements.
- Future messaging synchronization requirements.
- Emergency delivery limitations.
- Navigation availability.
- Retry and timeout strategy.
- Customer data privacy.
- Unsupported offline functionality.

Explain the distinction between local prototype functionality and genuine production offline capabilities.

## 21.13 — Testing

Add automated tests covering:

- Available, unavailable and unknown connectivity.
- Connectivity indicator behavior.
- Startup without connectivity.
- Authentication retry and identity preservation.
- Local booking compatibility.
- Messaging draft retention.
- Failed message retry.
- Emergency preparation without internet.
- Location and network availability independence.
- Navigation provider unavailability.
- Notification service unavailability.
- Connectivity restoration.
- Lifecycle safety.
- Identity isolation.
- Absence of automatic outbound synchronization.

Run Flutter analysis and automated tests.

Create TASK_021_REPORT.md.

Update BATCH_05_PROGRESS.md before proceeding.

---

