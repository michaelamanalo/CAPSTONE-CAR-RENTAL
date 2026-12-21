# G-FLEET Messaging Preview and Demo SOS Design

## Intent

Add a clearly labeled, fictional Messages preview to the staff dashboard and a local-only SOS demonstration that administrators can see in Alerts and the global navbar. This lets the team review the workflows without sending messages or writing emergency records.

## Goals

- Add a responsive Messages route with searchable sample conversations, customer/staff bubbles, timestamps, unread counts, read-on-open behavior, and local demo sends.
- Keep demo conversations in a dedicated module, separate from the existing fleet demo store and all real API calls.
- Add one shared fictional SOS record with a development-only simulator, visible in Alerts and the navbar, persisted only in session storage, with local acknowledge/mute controls and a user-enabled Web Audio alarm.
- Keep demo SOS state and audio lifecycle in a single app-level provider so route changes do not duplicate alarms or split alert state.
- Label every preview/simulated state so it cannot be mistaken for a real message or emergency.

## Non-goals and constraints

- No live messaging, SOS API, Supabase Realtime, migrations, database writes, mobile changes, SMS, email, push, or dispatch.
- Do not change `REACT_APP_DEMO_MODE`, booking switches, auth, or existing real alert data.
- Enable SOS preview only when `NODE_ENV=development` and the separate `REACT_APP_SOS_PREVIEW=true` flag is set. Default to disabled.
- Do not add a Trips page or put SOS into an unrelated Reports placeholder. The repo has no Trips route; the current Reports and Route History pages are placeholders. Keep a clear future integration point and report this gap.
- Do not claim demo sends were delivered to customers or that demo SOS reached emergency services.

## Approaches

1. **Shared app-level SOS provider plus a dedicated message demo provider (recommended).** Keep SOS state, session persistence, audio, acknowledgment, and navbar status in one owner; keep message seed/state behind a demo module with a presentation-only page. This preserves a single SOS across routes and makes the future API boundary explicit.
2. **Reuse the existing fleet demo store for both features.** Rejected because it stores seeded fleet and alert records in `localStorage`, which risks mixing simulated SOS with records consumed as ordinary operational alerts.
3. **Keep alert state inside each page.** Rejected because Alerts, the navbar, and a future Trips page could diverge or create duplicate audio loops.

## Design decisions

- Add `/messages` to the authenticated staff dashboard and a sidebar item labeled `Messages`; mark the page `Demo / Preview`.
- Keep conversations and messages in a dedicated demo data module. Sending adds a fictional staff message locally and updates preview/timestamp state; the UI says it was saved in the preview, not delivered.
- Add the SOS simulator to Alerts only. Render the same `Demo SOS` record in Alerts and the global navbar. Acknowledge or mute changes only the provider's demo state; acknowledgment stops audio but leaves the unresolved demo alert visible.
- Store only the fictional SOS record and its demo lifecycle in a namespaced `sessionStorage` key. Do not insert it into `useFleetSnapshot` or `EMERGENCY_ALERTS`.
- Create audio only after an explicit `Enable SOS Sound` click. Use one provider-owned repeating Web Audio alarm, stop it on mute/acknowledgment/unmount, and do not restart for duplicate state updates. Retain the visual warning if audio is unsupported or blocked.
- Respect `prefers-reduced-motion`; use a non-motion visual state as the default and expose status text and icons in addition to red styling.
- Since there is no Trips interface, do not use the current `/reports` placeholder as a substitute. The eventual Trips page can consume the provider's exported alert state when that route exists.

## Validation

- Add frontend tests for message search/select/read/send behavior, isolated demo provider behavior, simulator flag gating, SOS shared visibility, session restoration, acknowledgment, sound enable/mute and duplicate-loop prevention, and no real API writes.
- Run the requested React tests, production build, and `git diff --check`.
- No live staging calls or database changes are part of this design.
