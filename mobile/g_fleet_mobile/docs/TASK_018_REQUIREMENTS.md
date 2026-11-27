# TASK 018 — GOOGLE MAPS NAVIGATION UI PREPARATION

## 18.1 — Objective

Prepare the customer navigation feature described in the manuscript without requiring an active Google Maps API configuration.

The production navigation feature will eventually display the customer's current location and provide route navigation during vehicle use.

During this task, implement the navigation interface, state management and integration contracts.

Do not claim that functional turn-by-turn navigation is available.

## 18.2 — Navigation Architecture

Create or extend the navigation feature directory.

Separate:

- Navigation domain models.
- Map presentation abstraction where justified.
- Destination and route preview state.
- Navigation repository contracts.
- Local/mock implementations.
- Navigation presentation widgets.

Reuse the shared location contract prepared during Task 017.

Do not create a second independent phone location system.

Keep map rendering replaceable so the local placeholder can later be replaced with Google Maps.

Do not add Google Maps SDK dependencies merely to create unused scaffolding.

## 18.3 — Navigation Entry Points

Provide appropriate navigation entry points from:

- Customer Home.
- Relevant Booking Details actions.

Use existing routes and navigation architecture.

Preserve the existing four bottom navigation tabs:

- Home.
- Bookings.
- Messages.
- Profile.

Do not add permanent navigation tabs unless required by the current design.

Do not change booking status semantics.

## 18.4 — Navigation Screen

Create a responsive navigation screen containing:

- Map presentation area.
- Current location indicator when coordinates are available.
- Destination search/input.
- Recenter action.
- Route preview controls.
- Navigation availability status.
- Emergency assistance shortcut.
- Clear indication that live map services are not configured.

Use the existing G-FLEET Material 3 theme.

The interface must be usable without an API key.

## 18.5 — Local Map Placeholder

Implement a local, deterministic map placeholder suitable for frontend development.

It may contain:

- Illustrative road lines.
- Sample current-position marker.
- Sample destination marker.
- Clearly labeled simulated route line.

Do not imitate actual geographic accuracy.

Do not download unauthorized map tiles.

Do not fabricate real road networks, actual routes, travel distances or travel times.

The placeholder must be visibly identified as illustrative.

Real phone coordinates may be displayed as text after Task 019, but the placeholder must not imply that it represents those coordinates geographically.

## 18.6 — Destination Input

Prepare destination input behavior.

Support:

- Entering destination text.
- Clearing the destination.
- Empty-input validation.
- Selecting explicitly fictional development destinations.
- Unavailable real-search state.

Do not implement fake geocoding that converts arbitrary real addresses into invented coordinates.

Do not implement undocumented Google Maps endpoints.

Do not claim that actual destination search is available without a configured provider.

## 18.7 — Route Preview

Prepare a route preview panel supporting future information such as:

- Destination.
- Route distance.
- Estimated travel duration.
- Route availability.
- Navigation readiness.

In normal prototype mode, unavailable real route data must remain unavailable.

For debug demonstrations, use clearly marked fictional route fixtures.

Do not calculate or present fictional travel instructions as suitable for real driving.

Any simulated navigation controls must be clearly labeled and must not suggest that real navigation is active.

## 18.8 — Navigation States

Support meaningful states including:

- Initializing.
- Waiting for location.
- Location permission required.
- Location unavailable.
- Location available.
- Destination not selected.
- Route service unavailable.
- Development route preview.
- Integration error.

Ensure the interface can distinguish phone GPS functionality from map-provider functionality.

A valid GPS coordinate does not imply that a valid driving route exists.

## 18.9 — Emergency Assistance Integration

Connect the navigation screen's emergency assistance action to Task 017.

Requirements:

- Reuse the existing emergency screen.
- Avoid duplicate SOS implementations.
- Preserve navigation state when returning.
- Do not automatically submit emergency requests.
- Do not automatically transmit the customer's location.

If a previously obtained location is used, validate its freshness before presenting it as current.

## 18.10 — Navigation Development Fixtures

Extend the existing development data architecture with isolated examples for:

- Location available.
- Location unavailable.
- Mock destination selection.
- Mock route preview.
- Route service unavailable.
- Navigation error.

Fixtures must remain deterministic and debug-only.

Do not introduce persistent customer location history.

## 18.11 — Future Google Maps Integration Documentation

Create:

docs/MOBILE_NAVIGATION_INTEGRATION_DESIGN.md

Document the future requirements for:

- Google Maps SDK for Flutter.
- Android Maps SDK configuration.
- Restricted mobile API credentials.
- Android package name and signing certificate restrictions.
- Destination search or geocoding service.
- Route calculation service.
- Route rendering.
- Actual turn-by-turn navigation approach.
- Location updates.
- Network failure handling.
- API usage quotas and billing.
- Map provider attribution.

Distinguish the following:

- Phone GPS.
- Map rendering.
- Destination search.
- Route calculation.
- Turn-by-turn navigation.

Do not assume that installing the Google Maps Flutter plugin automatically provides all these capabilities.

Do not enable paid services or configure an external cloud project.

## 18.12 — Task 018 Verification

Add automated tests covering:

- Navigation screen access.
- Destination input.
- Input clearing and validation.
- Map placeholder rendering.
- Location availability states.
- Mock route preview.
- Unavailable real route state.
- Recenter behavior.
- Emergency assistance navigation.
- State preservation.
- Theme support.
- Small-screen layouts.
- Identity and lifecycle compatibility.
- Debug-only navigation fixtures.

Run Flutter analysis and automated tests.

Create TASK_018_REPORT.md.

Update BATCH_04_PROGRESS.md before proceeding.

---

