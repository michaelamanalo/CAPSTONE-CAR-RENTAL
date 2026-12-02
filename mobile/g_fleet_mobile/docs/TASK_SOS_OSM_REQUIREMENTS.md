# Task — Simplified SOS flow + OpenStreetMap navigation + automatic phone location

Project: G-FLEET
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/ only

## Objective

Improve the customer mobile experience in two connected areas:

1. Simplify the SOS feature so the customer can request help faster.
2. Replace the illustrative Navigation screen with a real OpenStreetMap-based map.
3. Automatically use the phone’s current location for both SOS and Navigation.
4. Preserve or prepare structured incident/log data for later backend/web visibility.

This task should focus on the Flutter mobile app only.

## Important clarification

Android cannot request location permission at install time.
Implement the closest correct behavior:

- request foreground location permission at first app launch, first customer session, or first feature use,
- then reuse the granted permission for SOS and Navigation,
- handle denied, permanently denied, and unavailable GPS states clearly.

Do not fake install-time permission behavior.

## Initial inspection

Before making changes:

1. Read AGENTS.md and nested instructions if present.
2. Verify the current branch is FLUTTER-FRESH-START. Stop if different.
3. Inspect existing SOS, Navigation, location, permission, auth, and routing code.
4. Review current reports and preserve all existing working behavior.
5. Do not commit, push, merge, or switch branches.

## Part 1 — SOS redesign and flow simplification

The current SOS flow requires too much manual input.

Replace the current form-first interaction with a simpler action-first flow.

### New UX

#### SOS main screen
Show:

- a clear emergency assistance title
- a short warning/disclaimer
- one large prominent red button labeled clearly, for example:
  - "SOS"
  - or "Request Emergency Assistance"

This button should be the main focus of the screen.

Do not make the customer fill the incident category first on the main screen.

#### On pressing the big SOS button
Automatically do the following:

1. attempt to use the customer’s current phone location
2. use the latest available foreground location snapshot
3. if permission has not been granted, request it
4. if GPS/location is unavailable or permission is denied, continue with a clear fallback message

After the button press, show the next step asking the customer for the incident type.

### Incident type selection
After SOS is pressed, show a customer-friendly incident-type picker using plain language.

Use understandable labels such as examples below:
- Vehicle breakdown
- Flat tire
- Battery issue
- Accident
- Out of fuel
- Medical emergency
- Other

Keep the technical/internal category hidden from the customer UI.

### Hidden/internal logging requirement
Even though the customer sees plain-language categories, preserve structured internal data suitable for backend/web logging.

Include internal fields such as:
- internal_request_type or internal_category
- incident_label_customer
- phone_latitude
- phone_longitude
- location_accuracy_meters
- location_captured_at
- location_source = phone
- optional incident description
- current booking reference if available
- current authenticated / anonymous customer identity if available
- created_at
- status

If the current architecture already has a better naming pattern, follow it.

The phrase “local assistance request” should remain available as an internal/backend-facing concept, but should not be the main customer-facing wording.

### Incident description
Keep incident description optional and secondary.
Do not force the user to type before proceeding.

### Confirmation
After selecting the incident type, show a short confirmation/review dialog or screen.

Show:
- selected incident type
- whether location snapshot was captured
- coordinates/accuracy if available
- clear note that this is local/prototype behavior unless real backend sending is already authorized

### Save/send behavior
If a real backend logging path is already available and authorized in this project, use it safely.
If backend logging is not yet available, preserve the request locally using the existing local/mock pattern and document exactly what is pending.

Do not invent fake successful staff dispatch if no backend exists.

## Part 2 — Navigation screen using OpenStreetMap

Replace the current illustrative map with a real OpenStreetMap-based map.

Use a free map approach suitable for Flutter, such as the existing recommended OpenStreetMap Flutter stack if appropriate for the project architecture.

### Navigation requirements

Implement:

- a real interactive map widget
- map centered on the customer’s current location when available
- automatic location use on screen open
- a visible marker for the current user location
- below the map, display the current location status/summary automatically
- keep a recenter action
- clear empty/error states when permission is denied or location is unavailable

Do not require the customer to press “Use my location” just to populate the normal location state if automatic retrieval is possible.

You may keep a refresh/recenter control, but the default behavior should be automatic.

### Scope limits for Navigation
For this task:
- focus on map display and customer current location
- do not add paid Google Maps
- do not require Supabase just to display the map
- do not implement tracker hardware integration yet unless it is already safely scaffolded
- do not fabricate turn-by-turn routing if it is not actually implemented

If route rendering already exists or is easy to preserve, keep it only if accurate.
Otherwise keep the screen honest and clearly limited.

## Part 3 — Shared location behavior

Unify location handling where practical.

Goal:
- SOS and Navigation should both rely on the same correct foreground phone-location handling pattern
- avoid duplicated permission logic where possible
- preserve user privacy wording
- do not start hidden background tracking
- do not upload coordinates automatically beyond the feature action being performed

Use foreground / in-use location only unless the project already explicitly supports background use and it is approved.

## Preserve existing functionality

Do not break:
- authentication / anonymous identity behavior
- booking workflow
- messaging
- profile/demo behavior
- notifications
- light/dark themes
- navigation shell
- automated tests unrelated to this task

Do not modify web code.

Do not add unnecessary dependencies.
If a dependency is required for OpenStreetMap support, keep it minimal and document why it is needed.

## Testing and verification

Run relevant focused tests during development, then final checks:

- flutter pub get
- dart format lib test
- flutter analyze
- flutter test
- git diff --check

If there are Android permission or manifest changes required for correct foreground location behavior, apply them carefully and document them.

## Documentation and progress safety

Create or update:
- TASK_SOS_OSM_REPORT.md
- TASK_SOS_OSM_PROGRESS.md

The report must include:
1. completed changes
2. files created/modified
3. SOS flow before vs after
4. OpenStreetMap integration details
5. how automatic location now works
6. whether backend/web logging was fully implemented or only prepared
7. actual test results
8. known limitations
9. Android manual test checklist

### Interruption handling
If you run out of tokens, stop safely and write/update TASK_SOS_OSM_PROGRESS.md with:
- what was completed
- what remains
- last verified test results
- which file(s) were in progress
- exact next step to resume

Do not start unrelated tasks.
Complete this task only.