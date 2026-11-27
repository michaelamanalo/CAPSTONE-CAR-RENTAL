# Task 015 — centralized development seeders and mock data

Implemented 2026-11-27. No backend records, credentials, migrations, accounts,
tracking integration, or network service calls were introduced.

## Delivered

- `lib/core/development/development_fixtures.dart`: deterministic bookings,
  message scenario definitions, and tracker examples, all using caller-supplied
  `referenceTime`. Bookings cover upcoming, during-schedule and passed-return
  schedules without inventing authoritative rental statuses.
- Reused existing Sedan, SUV and MPV sample vehicles and rates. The current
  vehicle model has no stable ID, seats, transmission, fuel or image fields;
  none were fabricated. The public prototype catalog remains independent.
- Existing LocalPreviewSession and fictional Alex Demo/example.invalid identity
  are retained; no authentication changes or fake tokens were added.
- `development_seed_controller.dart`: Home-visit-owned, opt-in load/reset/clear,
  stable reference time, idempotent load, and read-only active/revision/scenario
  state. Every operation checks debug mode, current local identity and active
  visit. Default message fixtures are empty until explicitly loaded.
- `development_tools.dart`: Profile-only debug controls with an active indicator
  and a precise explanation of affected records. Backend identities cannot see
  controls, including while their verified status is temporarily unavailable.
- BookingStore keeps seeded provenance separately from manual confirmations.
  `DEV-BOOKING-*` IDs cannot collide with `MOCK-*`. Install validates unique DEV
  references and stored quote snapshots before mutation. Existing manual
  validation and duplicate-safe confirmation remain unchanged.
- Home disposes the seed controller and clears the store on visit end. Stale
  controllers cannot change a later visit. Existing app-level backend owner
  transitions clear local routes and records.

## Exact Reset/Clear behavior

Load installs three deterministic seeded bookings once. Repeated Load is a
no-op and does not notify consumers or duplicate records. Reset replaces only
the seeded booking collection with those same reference-time fixtures. Clear
removes only that collection. Both preserve all manually confirmed mock
bookings, authentication state and public catalog. Ending Home clears both
seeded and manual visit data, retaining existing memory-only semantics.

## Task 016 contract

`DevelopmentSeedController` constructor accepts `bookings`, `visitId`,
`referenceTime`, and dynamic `canSeed`. Consumers can observe `active`,
`available`, `revision`, `messageScenario`, and `messageFixtures` through the
existing ChangeNotifier API. Load, Reset, Clear and active scenario changes
notify; every Reset/Clear increments revision, while repeated Load does not.
`selectMessageScenario` changes the selected fixture scenario without loading
an inactive visit. Reset keeps the selected scenario.

`DevelopmentMessageScenario`: empty, conversation, unread, longConversation,
longText, sendFailure. `DevelopmentMessageFixture`: id, isStaff, text, sentAt,
unread and simulateFailure. These are definitions for adaptation into Task 016
models, with no messaging product UI or backend assumptions. Staff text is
clearly fictional and makes no booking approval or pricing promises.

BookingStore `startVisit({bool Function()? developmentAllowed})` defaults to
seed access denied. Home explicitly supplies a live debug/local-identity gate.
`installDevelopmentBookings(records, visitId:)` and
`clearDevelopmentBookings(visitId:)` independently check that gate.
`isActiveVisit(int)` supports lifecycle checks. Production confirmation does
not require development access.

## Verification

Baseline reported by root: clean Flutter analysis and all 153 existing tests.

Executed after implementation:

- `flutter test --no-pub test/development_seed_test.dart test/booking_store_test.dart test/customer_profile_test.dart test/customer_auth_navigation_test.dart`
  — all 28 tests passed.
- `flutter analyze --no-pub` — no issues found (42.3 seconds).
- Final controller accessor/guard refinement checked with
  `flutter test --no-pub test/development_seed_test.dart` — all 6 tests passed.

New tests cover stable deterministic fixtures, schedule conditions, quote
snapshots, tracking freshness, message scenarios, idempotency, reset/clear
preserving manual data, collision separation, stale visit isolation, invalid
seed rejection, explicit Profile controls, denied controls, and backend
identity gating during a transient network failure. Existing Profile tests
also cover narrow layouts, large text and both themes.

Release/profile exclusion is enforced with compile-time `kDebugMode` checks in
presentation, controller and store; no release/profile artifact was built in
this task. Parent will perform final batch-wide verification after Task 016.

## Deliberate deferrals

Tracker fixtures retain existing tracker domain semantics for not configured,
unavailable, last-known, stale and integration-error cases. No customer fleet
screen or provider secrets were added. There is no emergency domain model;
Task 017 should define isolated alert scenarios, acknowledgement and error
fixtures after its model is approved.

The existing app compares backend owner changes only. Root identified the
additional mock-local A-to-B identity transition case and will update the
app-level owner comparison during Task 016 integration (app.dart is outside
this task's ownership). Store visit-boundary A-to-B isolation is already tested.
