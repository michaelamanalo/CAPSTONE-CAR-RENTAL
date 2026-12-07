# Task 024.2.4 — Universal SGT reference identifiers

## Initial state and scope

Implementation date: 2026-12-07 (Asia/Manila). Branch: `FLUTTER-FRESH-START`.
The working tree already contained uncommitted Task 024.2.3 lifecycle and
notification implementation, tests and reports, plus the profile debug logout.
Those changes were retained. No applicable `AGENTS.md` was found in the workspace
or its ancestors. Pre-change verification: analyzer clean; all 492 tests passed.
No commits, branch changes, resets, staging, or other Git writes were performed.

This task changes only the mobile Flutter application. Internal IDs, ownership,
authentication, availability checks, receipt associations and lifecycle rules
remain in place. No database, SQL, trigger, sequence, schema, web, administrative
registration, CAPTCHA or live Supabase work was performed.
`SUPABASE_AUTH_APPROVED=false` remains required and unchanged.

## Existing identifier architecture

Customer profiles use a UUID distinct from their auth/local owner UUID. Local
bookings use `MOCK-*` IDs, stable customer IDs and draft request IDs. Sample
vehicles retain their existing make/model keys. Payment receipts remain attached
to the internal booking ID. SOS uses visit-local `LOCAL-SOS-*` IDs, internal
customer/booking associations, and existing development `DEV-*` fixtures.

Optional display references supplement these identifiers. They never replace
primary keys, route keys, foreign keys or authorization checks. References contain
no personal information. The backend profile mapper accepts an optional supplied
reference; missing backend references remain absent. Existing backend select
columns and RPC request payloads were deliberately left unchanged pending a
separately authorized backend contract.

## Reference standards

| Entity | Example | Minimum numeric width |
| --- | --- | --- |
| Administrator (standard only) | SGT-Admin-0001 | 4 |
| Staff (standard only) | SGT-Staff-0001 | 4 |
| Customer | SGT-Customer-00001 | 5 |
| Vehicle | SGT-SUV-00001 / SGT-Sedan-00001 / SGT-MPV-00001 | 5 |
| Booking | SGT-Booking-00001 | 5 |
| Payment | SGT-Payment-00001 | 5 |
| Emergency report | SGT-SOS-00001 | 5 |
| Future alert | SGT-Alert-00001 | 5 |
| Future geofence | SGT-Geofence-00001 | 5 |
| Future report | SGT-Report-00001 | 5 |

Formatting preserves uppercase SGT and approved label capitalization. Positive
numbers are padded to the minimum and never truncated. Vehicle generation uses
only the existing Sedan/SUV/MPV catalogue categories, never model names. Supplied
Van/Pickup/Hatchback reference strings are recognized for future compatibility;
no such vehicle categories or fleet records were added to the current catalogue.
No administrative functionality was introduced.

## Local assignment and stability

`LocalReferenceRegistry` maintains a versioned SharedPreferences ledger at
`g_fleet.local_sgt_references.v1`. One registry owned by the app serializes writes
for default local repositories. Each entity-family/internal-key binding and each
prefix's numeric high-water value is retained. Assignment is persisted before
being returned. It is never derived from record counts or performed in widget
builds. Deleted/ended visits do not remove ledger assignments; skipped numbers
remain skipped. Invalid/conflicting/corrupt ledger data fails closed without
resetting or replacing the ledger.

User roles share a binding family, preserving an existing reference across role
changes. A vehicle's existing assignment survives a category change. Customer
bindings use the profile UUID. Booking/payment bindings include the existing
internal booking ID and persisted draft request ID, preventing a new ephemeral
record reusing an old display reference when a `MOCK-*` ID is used again.

Static sample vehicle references are registered before new vehicle allocation.
Existing debug examples reserve Customer/Payment/SOS 00001 and Booking
00001–00004. New ordinary local examples consequently begin at Customer 00002,
Booking 00005, Payment 00002 and SOS 00002. All local labels explicitly identify
these as demonstration references rather than production identifiers.

SOS retains the existing visit-owned, memory-only history. Its supplemental
opaque local instance key distinguishes separate reports that reuse the same
visit-local internal ID. The durable ledger never reuses their reference values;
a serialized SOS record includes its assigned reference and instance key, so
rehydrating that same record preserves the binding. This task does not introduce
persistent SOS/GPS history. SOS notifications keep internal record associations
and an optional instance key so old visit notifications cannot open an unrelated
new request. Repository retries share the original saved result; backend requests
are rejected before local cache/in-flight lookup.

## Compatibility and presentation

Optional model/codec fields preserve old profiles, bookings, payment snapshots
and notification records. Existing storage version keys are retained. Legacy
local profiles and local booking/submitted-payment records are enriched at
repository restoration and saved without resetting IDs, contact fields, owners,
drafts, dates, quotes, receipts, states or event timestamps. A backend visit does
not allocate local references; a subsequent local visit can still enrich legacy
local records. Backend-marked records are never enriched by the local registry.

Profile, vehicle details, booking cards/details, payment instructions/details,
SOS details and confirmation/notification text display reference values. Missing
values use `Not assigned`, with no copy action. Assigned operational references
have clipboard controls. Profile UUIDs and technical booking IDs are no longer
used as customer-facing reference labels. Existing profile debug logout remains.

## Files created

- `lib/core/references/sgt_reference.dart`: standards, validation, optional parsing.
- `lib/core/references/local_reference_registry.dart`: durable local ledger.
- `lib/core/references/local_fixture_references.dart`: reserved demo values.
- `lib/core/references/local_reference_scope.dart`: app registry injection.
- `lib/core/references/reference_label.dart`: reference display and clipboard UI.
- `test/sgt_reference_test.dart`: provenance/restoration/storage edge cases.
- `test/sgt_reference_registry_test.dart`: formats, sequencing and conflicts.
- `test/sgt_reference_models_test.dart`: codecs, repositories, UI and clipboard.
- `TASK_024_2_4_PROGRESS.md` and this report.

## Files extended for this task

- `lib/app/app.dart`: shared local registry ownership and injection.
- `lib/core/development/development_fixtures.dart`: fixed demo booking/payment refs.
- `lib/features/profile/{customer_profile.dart,customer_profile_repository.dart,supabase_customer_profile_repository.dart,presentation/customer_profile_screen.dart}`.
- `lib/features/home/{data/sample_vehicles.dart,presentation/home_screen.dart}`.
- `lib/features/vehicles/presentation/widgets/vehicle_summary.dart`.
- `lib/features/bookings/{domain/local_booking.dart,data/booking_persistence.dart,data/booking_store.dart,presentation/booking_details_screen.dart,presentation/payment_instructions_screen.dart,presentation/widgets/booking_card.dart}`.
- `lib/features/emergency/{domain/emergency_request.dart,data/emergency_repository.dart,presentation/emergency_controller.dart,presentation/emergency_screen.dart}`.
- `lib/features/notifications/{domain/customer_notification.dart,data/preferences_notification_repository.dart,domain/booking_notification_events.dart}`.
- Existing tests: `booking_details_test.dart`, `booking_review_test.dart`,
  `customer_profile_test.dart`, `my_bookings_test.dart`,
  `notification_integration_test.dart`, `payment_screen_test.dart`,
  `reservation_countdown_test.dart`, `emergency_test.dart`,
  `vehicle_details_test.dart`. Visible-label assertions now use display refs;
  technical route/association assertions retain internal IDs.

Other dirty files/new files in Git status belong to the preserved prior task.

## Verification

Final requested commands and automated checks passed; see the results below.
Baseline: analyzer clean, 492 tests passed. Focused edge-case/SOS run: 10 passed.
New tests cover all required entity formats, width overflow, current category
restrictions, duplicate prevention, restart/high-water gaps, role/category
stability, corrupt-ledger recovery behavior, internal identity/association
preservation, old data, serialization, optional backend values, display and copy.
Backend adapter tests use an intercepted HTTP client at `unused.invalid`; no live
Supabase service is contacted.

## Manual Android checklist (not executed)

- [ ] Install the debug APK; open profile, vehicle, booking, payment and SOS
      details; verify readable labels and local demonstration captions.
- [ ] Copy customer, vehicle, booking, payment and SOS references; paste elsewhere
      and verify the exact reference, including capitalization and zero padding.
- [ ] Force-stop/relaunch with an existing local profile and saved booking/payment;
      verify references, owners, deadlines and receipts remain unchanged.
- [ ] Restore legacy data without optional fields; verify enrichment preserves the
      original internal IDs and lifecycle/payment state.
- [ ] Navigate/rebuild repeatedly, retry a save and end/start visits; verify stable
      assignments and no reuse for newly created records.
- [ ] Verify missing supplied backend references show an absent value and never
      allocate a local reference (use test doubles; backend approval remains off).
- [ ] Check light/dark themes, narrow screens, large text, clipboard failure and
      accessibility/native Android behavior.
- [ ] Confirm debug logout still returns to the appropriate app entry state.

## Future backend requirements and limitations

Production must return authoritative immutable reference columns while retaining
its UUID primary/foreign keys. Server allocation must provide atomic uniqueness,
monotonic non-reuse, role/category-change stability, retry idempotency and durable
transactional bindings under concurrent clients. Agree and authorize the API
contract, legacy backfill, schema changes, sequences and constraints separately.
References must never establish ownership or permissions. Never upload or treat
local SGT allocations as globally authoritative production values.

The current ledger is unencrypted device-local prototype storage with one
app-owned writer, not a distributed database lock or cross-device sequence.
Clearing application storage/uninstalling also clears local history; this task
adds no reset operation. Booking/profile writes and ledger writes are separate,
so failed operations can leave unused reserved numbers; numbers are not recycled.
SOS history remains visit-owned as described above. Backend profile retrieval
will need the separately approved reference column added to its select contract
when available; the current mapper already handles optional supplied values.
Native Android and physical-device clipboard/force-stop verification remain
manual. No production readiness or live backend verification is claimed.


## Final automated results

| Check | Actual result |
| --- | --- |
| Pre-change analyzer / full suite | PASS; no issues, 492 tests. |
| `flutter pub get` | PASS, exit 0; dependency files unchanged. |
| Focused SOS/edge-case run | PASS; 10 tests. |
| Phone-location/SOS regression rerun | PASS; all 10 tests. |
| `flutter analyze` on final source | PASS, exit 0; no issues, 55.7s. |
| `flutter test --reporter expanded` on final source | PASS, exit 0; all 514 tests in 3m21s (492 existing + 22 new). |
| Format verification | PASS, exit 0; 110 files checked, zero changes required. |
| `git diff --check` | PASS, exit 0. |
| `flutter build apk --debug` on final source | PASS, exit 0; Gradle 87.3s. |
| Independent reference review | Both concrete findings fixed; follow-up found no remaining reference blockers. |
| Actual Android/device installation, clipboard and force-stop | NOT PERFORMED; manual checklist above. |

APK: `build/app/outputs/flutter-apk/app-debug.apk` (189,371,067 bytes).
Its final write occurred after the final SOS source correction. Build used the
existing Windows C:/D: Kotlin-cache workaround as process-only environment values:

```powershell
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_OPTS='-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process'
flutter build apk --debug
```

No Gradle/project configuration changes were made for that workaround. Ignored
verification logs/exit markers are in `.dart_tool/task02424_*`. The first full
run caught the SOS snapshot-copy regression; it was corrected, the affected tests
passed, and the complete suite/analyzer/APK were rerun successfully on final code.

## Final status

COMPLETE for Task 024.2.4's local/mock mobile implementation and automated
verification. All required reference formats, optional display fields, durable
local allocation, old-data compatibility, visible labels and operational copy
controls are implemented. All internal IDs and relationships are preserved.
The profile debug logout and prior uncommitted Task 024.2.3 work remain intact.
Manual Android/device verification remains explicitly unperformed.
`SUPABASE_AUTH_APPROVED=false` remains unchanged. No production backend, auth,
database, SQL, web or Git history/branch changes were made. No subsequent task
was started; all work remains uncommitted on `FLUTTER-FRESH-START`.
