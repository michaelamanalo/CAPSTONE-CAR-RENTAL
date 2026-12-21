# G-FLEET Messaging Preview and Demo SOS Implementation Plan

> **For agentic workers:** Implement natively in this session. Follow the approved design and use test-driven development for each behavior.

**Goal:** Add a fictional Messages preview and a local-only, user-triggered SOS simulation shared by Alerts and the global navbar.

**Architecture:** A dedicated message demo module owns fictional conversation data and pure search/read/send updates; the Messages page presents it without importing or calling the API layer. One app-level SOS context owns the gated simulator, session-only alert state, and one Web Audio alarm lifecycle. Alerts and Navbar read that same context; real alert snapshots remain untouched.

**Tech Stack:** React 19, React Router, CRA, React Testing Library, sessionStorage, Web Audio API.

**Spec:** `docs/superpowers/specs/2026-12-03-gfleet-messaging-demo-sos-design.md`

## Global Constraints

- Do not add live messaging/SOS delivery, API routes, Supabase Realtime, migrations, database writes, mobile changes, SMS, email, push, or dispatch.
- Keep `REACT_APP_DEMO_MODE`, auth, booking switches, and existing real alert data unchanged.
- SOS preview is enabled only when `NODE_ENV=development` and `REACT_APP_SOS_PREVIEW=true`; otherwise simulator controls and demo state are absent.
- Do not add a Trips route or use the Reports/Route History placeholders as Trips pages.
- Use fictional identities, label all preview events, and never claim delivery.
- Use an explicit user interaction before Web Audio; acknowledge/mute stops the single alarm while leaving the unresolved SOS visible.

## Review Focus

- Feature flag is unset, false, or production: simulator and persisted demo state stay unavailable. Pin in `sosDemo.test.js`.
- Session data is malformed, storage is blocked, or a prior value is from another schema: state safely starts empty and stays in memory. Pin in `SosDemoContext.test.jsx`.
- Message input is blank/whitespace or search differs by case: no blank outgoing message; search remains predictable. Pin in `messagesDemo.test.js` and `Messages.test.jsx`.
- Audio is unsupported or `resume()` rejects: visible SOS works, an accessible sound error is shown, and no timer/oscillator leaks. Pin in `SosDemoContext.test.jsx`.
- React rerenders or navigation repeat an SOS ID: at most one alarm loop exists; acknowledgment/mute stops it without resolving the alert. Pin in `SosDemoContext.test.jsx`.

---

### Task 1: Message demo data and state operations

**Files:**
- Create: `src/services/messagesDemo.js`
- Test: `src/services/messagesDemo.test.js`

**Interfaces:**
- `createSeedConversations() -> Conversation[]` returns fresh copies of fictional conversations.
- `searchConversations(conversations, query) -> Conversation[]` matches customer name and latest message preview case-insensitively.
- `markConversationRead(conversations, conversationId) -> Conversation[]` clears that conversation's unread count and incoming unread markers.
- `addDemoMessage(conversations, conversationId, text, timestamp) -> Conversation[]` rejects empty/whitespace input, appends a local staff message, and updates preview/time without any delivery state.

- [x] Write focused tests for seed isolation, search, read state, valid local send, and empty send.
- [x] Run `npm test -- --watchAll=false --runTestsByPath src/services/messagesDemo.test.js` and confirm expected failures.
- [x] Implement the pure demo operations with fictional customer/booking/vehicle labels.
- [x] Re-run the focused test and confirm it passes.

### Task 2: Messages route, page, and navigation

**Files:**
- Create: `src/pages/Messages.jsx`, `src/pages/Messages.css`, `src/pages/Messages.test.jsx`
- Modify: `src/App.js`, `src/components/Sidebar/Sidebar.jsx`, `src/components/Sidebar/Sidebar.test.jsx`

**Interfaces:**
- Route: `/messages` under existing staff authentication.
- Page state: selected conversation, search query, mobile list/detail mode, and demo conversation array initialized from Task 1.

- [ ] Add failing tests for route rendering, initial preview labeling, selection/read state, search, mobile back/list navigation, send preview text, and no `fetch`/API call.
- [ ] Run the focused Messages and Sidebar tests; confirm feature-specific failures.
- [ ] Add the route and navigation item and implement the responsive two-panel/one-panel UI with accessible labels and explicit â€œDemo / Previewâ€ and â€œSaved in this previewâ€ copy.
- [ ] Re-run focused tests and confirm they pass.

### Task 3: Gated SOS state, session storage, and audio lifecycle

**Files:**
- Create: `src/services/sosDemo.js`, `src/services/sosDemo.test.js`
- Create: `src/services/sosDemoAudio.js`, `src/services/sosDemoAudio.test.js`
- Create: `src/context/SosDemoContext.jsx`, `src/context/SosDemoContext.test.jsx`
- Modify: `src/App.js`

**Interfaces:**
- `isSosPreviewEnabled({ nodeEnv, flag }) -> boolean` permits only development plus exact `true`.
- `SosDemoProvider` exposes `{ enabled, alerts, latestAlert, simulateSos, acknowledgeSos, soundEnabled, soundMuted, soundStatus, enableSound, toggleMute }`.
- Persist only fictional alert lifecycle data under a dedicated versioned sessionStorage key; never persist sound permission or merge into fleet demo rows.
- `startSosAlarm(audioContext) -> stop()` owns one repeating oscillator/timer and cleans both on stop/error.

- [ ] Add failing tests for flag combinations, seed/restoration/corrupt-storage fallback, simulated event shape, acknowledgment persistence, explicit sound enable, unsupported/rejected audio, duplicate SOS delivery, mute, and acknowledge stopping sound while leaving the event unresolved.
- [ ] Run the focused service/context tests and confirm expected failures.
- [ ] Implement pure state helpers, one context provider, and one audio controller with cleanup and deduplication.
- [ ] Mount the provider once inside the authenticated router tree; do not change demo-mode or backend settings.
- [ ] Re-run focused tests and confirm they pass.

### Task 4: Alerts and navbar SOS surfaces

**Files:**
- Create: `src/components/SosDemoAlert.jsx`, `src/components/SosDemoAlert.css`, `src/pages/Alerts.test.jsx`
- Modify: `src/pages/Alerts.jsx`, `src/components/Navbar/Navbar.jsx`, `src/components/Navbar/Navbar.css`, `src/components/Layout/MainLayout.jsx`

- [ ] Add failing tests for the development-only simulator, DEMO/critical text, consistent alert ID/state across Alerts and navbar, count/status after acknowledge, sound controls, and unchanged real alert API/snapshot data.
- [ ] Run focused integration tests and confirm expected failures.
- [ ] Render the demo alert separately from `snapshot.alerts`; add an accessible red SOS indicator in Navbar that links to Alerts and reflects the shared context state.
- [ ] Add â€œSimulate SOS (Demo),â€ â€œEnable SOS Sound,â€ and mute controls only when the preview flag is enabled; keep the visible alert without sound.
- [ ] Re-run focused tests and confirm they pass.

### Task 5: Full verification and handoff

**Files:**
- Modify only the files above unless a test reveals a direct integration need.

- [ ] Run the full React suite: `npm test -- --watchAll=false`.
- [ ] Run `npm.cmd run build`.
- [ ] Run `git diff --check`.
- [ ] Review the diff for unintended changes to Auth, APIs, booking flags, real alert data, and existing demo storage.
- [ ] Report the missing Trips route, exact SOS preview flag, test/build results, and that live messaging/SOS remain unimplemented.
