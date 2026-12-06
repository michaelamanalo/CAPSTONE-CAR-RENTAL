# G-FLEET mobile

Flutter customer prototype for browsing vehicles and creating local mock
bookings for a single rental shop. First-time local customers enter name, email
and Philippine mobile number before Home; returning completed profiles restore
without repeating registration. No customer password or OTP is required.
Visit the shop for payment and vehicle handover. The app collects no online
payments. See [Task 011](TASK_011_REPORT.md) for the workflow and checks, and
[Customer authentication design](docs/CUSTOMER_AUTH_DESIGN.md) for the
proposed production integration.

## Run and verify

Use Flutter with Dart compatible with `sdk: ^3.13.2` in `pubspec.yaml`.
From the repository root:

```sh
cd mobile/g_fleet_mobile
flutter pub get
flutter run
flutter analyze
flutter test
```

For Android, configure the Android SDK and Java 17 as required by the existing
Gradle setup. Use `flutter devices`, then `flutter run -d <device-id>` to select
an Android 12 (API 31) emulator or connected device. Android build settings are
unchanged. The owner reported successful Android testing of the prior booking,
auth UI, navigation and UI quality. The revised Task 011 flow still needs device
verification.

## Architecture

```text
lib/
  main.dart                         # Starts GFleetApp only
  app/
    app.dart                        # MaterialApp configuration
    router/app_router.dart          # Route names and screen builders
    theme/app_theme.dart            # Material 3 themes and temporary tokens
  core/
    widgets/placeholder_page.dart   # Shared temporary screen layout
    development/                   # Debug fixtures and explicit seed controls
    location/                      # Shared phone contract, Geolocator and UI
  features/
    auth/customer_session.dart      # Visit-local identity and session boundary
    auth/demo/
      demo_customer_session.dart    # Debug-only, route-scoped fictional identity
    auth/presentation/
      auth_validators.dart          # Temporary frontend validation rules
      login_screen.dart
      registration_screen.dart
      forgot_password_screen.dart
      widgets/
        auth_layout.dart            # Scrollable layout and informational notice
        password_field.dart         # Independent show/hide control
    home/
      data/sample_vehicles.dart     # Immutable fictional sample collection/model
      presentation/
        landing_screen.dart         # Initial welcome screen
        home_screen.dart            # Customer tabs and demo lifecycle
        widgets/
          vehicle_dashboard.dart    # Local search/category state and results
          vehicle_card.dart         # Interactive sample card and selection callback
    vehicles/presentation/
      vehicle_details_screen.dart   # Selected sample, disclaimer, booking preview
      widgets/vehicle_summary.dart  # Shared card/details illustration and labels
    bookings/
      domain/booking_draft.dart     # Existing immutable form inputs
      domain/rental_pricing.dart    # Temporary started-24-hour billing
      domain/local_booking.dart     # Immutable local confirmation snapshot
      domain/rental_schedule.dart   # Pure schedule phase/countdown calculation
      data/booking_store.dart       # ChangeNotifier, Home-visit records and IDs
      presentation/
        booking_scope.dart          # App-owned store above Navigator
        booking_form_screen.dart    # Pickup and return schedule at one shop
        booking_review_screen.dart  # Edit, confirm locally, success (Task 006)
        my_bookings_screen.dart     # Live local booking list and empty state
        booking_details_screen.dart # ID lookup, stored quote, schedule indicator
        widgets/booking_card.dart   # Stored record summary and Details entry
        widgets/booking_page.dart   # Shared scrolling/themed layout and DEMO
        widgets/booking_summary.dart # Schedule, duration and estimate
    messages/                      # Message model, memory repository and chat
    emergency/                     # Local SOS model, repository and confirmation
    navigation/                    # Interactive OSM map and destination state
    profile/                       # Owner-scoped profile model, storage and entry guard
test/
  auth_ui_test.dart                  # Forms, validation, navigation, keyboard
  demo_customer_test.dart            # Demo entry, cleanup, and preview isolation
  home_screen_test.dart              # Dashboard, filtering, tabs, responsive themes
  vehicle_details_test.dart          # Card destinations, Back/state, demo, layouts
  booking_form_test.dart             # Form validation, pricing display and edit state
  rental_pricing_test.dart           # Temporary billing boundaries and schedules
  booking_store_test.dart            # Stable IDs, deduplication, reset and stale visits
  booking_review_test.dart           # Review/edit/success, navigation and lifecycle
  my_bookings_test.dart              # Live list, sorting, clearing, browsing and layouts
  rental_schedule_test.dart          # Schedule phases and exact boundaries
  booking_details_test.dart          # Details lookup, quote, Back, timer and layouts
  messaging_controller_test.dart    # Local save/retry and async ownership
  messaging_test.dart               # Chat, drafts, fixtures and accessibility
  emergency_controller_test.dart    # SOS lifecycle, retries and location
  emergency_test.dart               # Entries, confirmation and layouts
  navigation_test.dart              # OSM map, route state and SOS return
  phone_location_service_test.dart  # Fake native platform and cancellation
  phone_location_integration_test.dart # Automatic capture, settings and privacy
  customer_registration_domain_test.dart # Normalization, storage, isolation, retry
  customer_registration_test.dart   # Entry, restore, guarded routes and layouts
  widget_test.dart                   # Startup, forward/back, system themes
```

The app follows system light/dark mode. Update the temporary blue seed color,
spacing, and rounded control styles in `AppTheme` when branding is finalized;
widgets use the theme for typography and colors. Landing remains the welcome
screen; Home displays a sample vehicle dashboard. Auth screens are frontend-only
forms.

Navigation uses Flutter's built-in Navigator and a centralized route table.
`Continue` pushes `/home`; the app-bar or Android Back action returns to `/`.
Add route names and builders in `AppRouter`. There are no authentication redirects
or role checks. No routing or state-management dependency is needed for this
small mobile-only flow. Reconsider `MaterialApp.router` with `go_router` when
nested navigation or URL/deep-link requirements arrive.

## Development authentication UI (Task 002)

In debug builds, Landing shows Development Login for credential-free demo access.
Legacy Login and Forgot Password remain informational development forms.
Task 022.3 replaces customer Registration with the passwordless flow below.

| Route | Screen | Navigation |
| --- | --- | --- |
| `/` | Landing | Customer entry gate; Development Login in debug |
| `/home` | Customer dashboard | Back to Landing (preview) or Login (demo) |
| `/vehicle-details` | Selected sample vehicle | Back to the existing dashboard state |
| `/booking-form` | Local booking inputs | Continue to Review; Back to Details |
| `/booking-review` | Review/local success | Edit to Form; success returns to My Bookings tab |
| `/booking-details` | Local booking by stable ID | Back to the same My Bookings tab/scroll |
| `/chat` | Local single-shop conversation | Back preserves visit-owned draft |
| `/emergency` | Local assistance preparation | Confirmation only; no staff delivery |
| `/navigation` | OpenStreetMap and foreground phone snapshot | Shared SOS, location settings and recenter |
| `/login` | Login | Registration, Forgot Password, Back to Landing |
| `/register` | Passwordless registration | Required profile gate before customer routes |
| `/forgot-password` | Password recovery | Back to Login |

Development Login requires a basic email and nonblank password and retains its
visibility control. Valid Login submissions only show:
“Authentication will be available after backend integration.” Valid recovery
submissions show: “Password recovery is not connected yet. No reset email has
been sent.” Neither form creates an account, sends mail or stores credentials.
The separate debug Demo Customer action still requires no credentials.

## Passwordless customer registration (Task 022.3)

Registration collects Full name, Email address and Phone number only. It trims
input, validates basic email/mobile syntax and normalizes Philippine `09`/`+63`
mobile numbers to `+639xxxxxxxxx`. Formatting does not verify contact ownership.
Owner-scoped lookup and idempotent creation sit behind an injectable repository;
pending operations are bounded, repeated submission is guarded, and errors retain
input. Customer routes require a completed active profile, with a separate
debug-only demo exception. Returning completed profiles enter Home automatically.

Default development storage reuses SharedPreferences for a stable random local
identity and that owner's profile. It contains unencrypted prototype contact PII,
separate from SDK credentials, and never authenticates a backend customer. Local
role is labeled explicitly; business/customer ID and authentication ID are
distinct. Unverified contacts cannot recover a lost anonymous account. Clearing
app data removes local registration; visit-owned bookings/messages retain their
existing cleanup behavior.

Configured production authentication still uses the existing SDK/controller and
recovery protections. Batch 06 prepares an SDK-backed profile adapter and proposed
registration RPC; deployment and live authentication approval remain pending.
The backend path never falls back to a local completed profile. No live
signup, USERS insertion, SQL, RLS/configuration or staff-auth change was performed.
See [registration design](docs/CUSTOMER_REGISTRATION_DESIGN.md) and
[Task 022.3 report](TASK_022_3_REPORT.md) for exact behavior and verification.

## Development-only demo customer (Task 002.1)

In Flutter **debug builds only**, Login offers a secondary **Continue as Demo
Customer** button. It needs no email/password and opens the existing `/home`
screen with a route-scoped `DemoCustomerSession`. A compact **DEMO** chip stays
visible in the app bar on every customer tab. Only **Profile** displays the
fictional name Alex Demo, `customer@example.invalid`, the no-backend-access
notice, and **Exit Demo**. Vehicle Details also displays the compact DEMO chip
during a demo visit; it receives a display flag, without owning the session.

Exit Demo returns to Login and clears the identity. App-bar/Android Back also
clears it; Home disposal clears it if the route or app is removed. Every new demo
visit gets its own in-memory identity. Landing's Continue flow still opens Home
without demo data or an Exit demo action. Demo state stays route-scoped.
Configured anonymous customer identity persists independently through the SDK.

The button, entry handler, route handling, and Home demo display use `kDebugMode`.
Creating a demo identity outside debug mode throws `UnsupportedError`; profile
and release builds cannot start a demo session. This helper grants no backend
permissions and must never satisfy a future production authentication check.
Real Login/Registration submissions remain informational only. No real account,
token, backend session, privileged role, or stored credential is created.

To verify on the owner's Android device, run `flutter run -d 35a01127`, then
Landing > Development Login > Continue as Demo Customer. Check DEMO across all tabs and
Profile's identity details and Exit Demo,
repeat using Android Back, then verify Landing > Continue has no DEMO indicator.
If testing build modes manually, `flutter run --profile -d 35a01127` and
`flutter run --release -d 35a01127` should show no demo entry on Login. Automated
widget tests run in debug mode; profile/release APKs were not built for this task.

## Customer Home (Task 003)

Home provides local make/model search, category filters, sample cards, and a
persistent Home / Bookings / Messages / Profile navigation bar. Bookings now
displays the Task 007 local list; Profile provides the Task 009 guest/demo UI.
Messages provides a local rental-shop conversation prototype (Task 016).
Search, category, and scroll state
survive tab switching within the visit; they reset when the Home route is removed.
Tab changes dismiss the keyboard. Back leaves Home for its entry screen.

`home/data/sample_vehicles.dart` holds four immutable examples with make, model,
category, and whole-peso illustrative daily rate. No approved taxonomy or fleet
specifications were found, so Sedan, SUV, and MPV are temporary categories.
The examples are Toyota Vios (PHP 1,800), Honda City (PHP 2,000), Toyota Innova
(PHP 3,000), and Mitsubishi Montero Sport (PHP 3,500) per day. None are business
fleet records, real quotes, or availability claims. Cards and the dashboard label
this explicitly. Local Material icons serve as image placeholders; no external
images, assets, or network calls were added. Unapproved specifications such as
seating and transmission are omitted.

Search ignores case and surrounding whitespace and matches the combined make
and model. Category and search apply together. Clear search retains the current
category. Empty results offer guidance. Card selection now opens Vehicle Details
(Task 004). Tasks 005/006 now provide local form, review, and mock confirmation.

Layout uses a scrollable single column constrained to 720 logical pixels, wrapping
chips, and existing Material theme tokens. Automated tests exercise a 360x640
phone, 280-pixel keyboard inset, and 1.5x text in both themes. No repositories,
services, routing packages, state-management packages, or dependencies were added.
See `TASK_003_REPORT.md` for verification and device checks.

## Vehicle Details (Task 004)

Tapping a card pushes the centralized `/vehicle-details` named route with a
typed record `({SampleVehicle vehicle, bool isDemo})`. The original vehicle object
comes from the existing Home dataset; no records or sample collection are copied.
Missing or malformed arguments display a recoverable No vehicle selected notice.

The screen shows make/model, temporary sample category, illustrative PHP daily
price, the shared Material vehicle placeholder, and a clear sample-data disclaimer.
No seating, fuel, transmission, mileage, or availability specifications are added.
Cards and Details share `VehicleSummary` to keep prices and illustration consistent.

Book This Vehicle now opens the local booking form (Task 005). Review and
confirmation (Task 006) create only an in-memory mock record, with no actual
reservation, backend, availability, or payment operation.

Details is pushed above Home, leaving its query, category, scroll, selected tab,
and demo session intact. Both app-bar Back and Android Back pop Details to the
same dashboard. The focused search field is unfocused before navigation so it
does not scroll itself into view on return. Identity and Exit Demo stay in Profile;
Home retains responsibility for demo cleanup. All debug-only gates remain.

The screen uses existing theme tokens, a 720-pixel content limit, and a scrollable
layout. Tests exercise 320x568 with 2x text in both themes, including DEMO and the
booking entry. A Login branding-row overflow found during Task 004 stress testing
was corrected in Task 009 by making the brand text flexible. Details layout tests
enter demo first, then apply these display settings on Details. See
`TASK_004_REPORT.md` for results, known limitations, and Android 12 checks.

## Booking form and confirmation (Tasks 005/006)

The form collects pickup and return dates and times. Both take place at the
single Rental Shop. The shop name is temporary, and there are no location
selectors. Pickup must be in the future and return later than pickup.
Pricing remains centralized in RentalPricing: each started elapsed 24-hour period
uses the sample daily rate, without extra fees. These are temporary assumptions,
not approved business policies. Review reuses BookingSummary for the selected
vehicle, schedule, elapsed duration, billed days and estimated PHP cost.
Review and confirmation explain the required shop visit and in-person payment
and handover.
Edit Booking or Back before confirming preserves the mounted form's values.

GFleetApp owns BookingStore (ChangeNotifier), exposed by BookingScope above the
Navigator. Home starts a visit and clears its records on Back, removal, or Exit
Demo; app disposal also clears the store. No data goes to device storage or a
backend. There are no seeded reservations or customer credentials in the store.

Confirm Mock Booking validates the schedule again and saves an immutable
LocalBooking snapshot with a stable MOCK-000001-style reference and Local mock
status. Confirming the same draft object again returns its existing record without
another notification. References increment during the app instance and are not
global identifiers. A visit token rejects confirmations from an ended visit.

Success shows the reference and a View My Bookings action. Success button/Back
actions return true through the existing Review → Form → Details → Home stack;
Home selects the Task 007 live Bookings list. Task 008 adds ID-based Details.
Task 009 provides guest/demo Profile. Cancellation, staff approval, and actual
reservations remain unavailable.

Only Profile shows the fictional demo identity and Exit Demo. Existing debug
restrictions remain; Review/success use the shared compact DEMO chip. Guest
preview can create local examples without implying authentication. See
`TASK_006_REPORT.md` for checks/manual instructions and `BATCH_01_PROGRESS.md`
for the historical completion checkpoint.

## My Bookings (Task 007)

The Bookings tab listens to the existing BookingStore via ListenableBuilder and
shows its confirmed LocalBooking records immediately. Cards show reference,
vehicle make/model, pickup and return schedule, stored estimated PHP quote,
Local mock status, and Not a real reservation. There is no separate collection,
seeded data, new booking status, status filter, or pricing change.

A derived presentation snapshot sorts creation time descending, with descending
stable ID as a tie-break. Cards use their booking IDs as widget keys. A lazy list
supports multiple records and retains the existing bottom navigation. Empty state
provides Browse Sample Vehicles, which selects the existing Home tab without a
route push or losing the dashboard's query/category/scroll state.

Cards now open the Task 008 Booking Details route by stable ID. No booking
operations exist. Store clearing updates both the list and open Details,
removing stale records/references. Existing Home-visit and demo-exit
cleanup remain unchanged; re-entry is empty. Guest preview invents no identity,
and demo identity stays Profile-only with the existing DEMO chip/debug gates.

See TASK_007_REPORT.md for the original results. The current Android checklist
is in TASK_011_REPORT.md.

## Booking Details (Task 008)

Cards push `/booking-details` with `({String bookingId, bool isDemo})`. Details
looks up the current LocalBooking with BookingStore.findById and listens to store
changes; it never owns a second booking snapshot/store. Missing or malformed IDs
and cleared records display Booking Unavailable with a safe Back action. Both
app-bar and Android Back preserve the existing Bookings tab, records and scroll.

Details shows reference, make/model/category, Local mock status, both schedules
and the single shop arrangement, stored elapsed duration/billed days/total, illustrative
daily rate, and a non-reservation disclaimer. BookingSummary now accepts an
optional stored RentalQuote; Details and saved Review success pass that snapshot,
while the existing form retains its original pricing behavior.

RentalSchedule computes only before-pickup, scheduled-window, and return-time-
passed phases. At pickup it switches to time until scheduled return; at return
it shows that the scheduled time has passed. No booking status or real handover
is inferred. Remaining time is shown in days/hours/rounded-up minutes. The UI
refreshes once per minute while relevant, pauses when the app is not resumed,
refreshes on resume, and cancels its timer/listener on disposal. Missing records
and past-return schedules stop the timer. Boundary display may lag up to one
refresh interval; all timing uses the device clock/local schedule.

DEMO stays debug-only on Details; name/email/Exit Demo remain Profile-only. No
pricing rules, real status transitions, backend calls or dependencies were added.
See TASK_008_REPORT.md for results, limits and the deferred Android checklist.

## Customer Profile (Tasks 009, 011 and 022.3)

Normal Profile shows the current owner's name, email, normalized phone, customer
reference and clearly identified local customer role. It retains My Bookings,
shop support and development fixture controls. No profile editing, verified
contact recovery or role selection is implemented.

Demo Profile retains the established fictional identity and Exit Demo. Exit
clears identity and local bookings and returns to Login. The existing DEMO
indicator stays visible during the demo visit. My Bookings switches tabs
without losing the catalog query, category or scroll position.

Profile and the development auth entry retain 320x568 and 2x-text coverage in
both themes. See TASK_011_REPORT.md for current results.

## Adding future features

Organize `vehicles`, `bookings`, `tracking`, `messages`, `sos`, and `profile`
under `lib/features/` alongside `auth` and `home`. Create directories when implementation
starts, rather than checking in empty scaffolding:

- `presentation/`: screens, feature widgets, and presentation state.
- `domain/`: business rules and repository contracts, independent of widgets.
- `data/`: repository implementations, data sources, and feature-specific models.

Keep business rules and data access out of widgets. Introduce repository
abstractions when a feature actually depends on data, then inject implementations
at the app composition boundary. Add state management only when real state needs
justify it.

Shared code belongs in `core/widgets`, `core/constants`, `core/errors`, or
`core/utils` when there is an actual reusable implementation. Keep visual tokens
in the app theme. Reserve top-level `data/models`, `data/repositories`, and
`data/mock` for data genuinely shared across features; prefer feature-local data
otherwise. These unused locations are documented, not populated with placeholder
classes or files.

Live rental database operations, driving routes, backend messaging,
emergency delivery and notifications remain future work. Phone location and local
SOS preparation are implemented below. Configured anonymous authentication uses the SDK. The
debug-only demo identity is fictional UI data with no backend access.

## Manual smoke check

1. On a fresh local installation, confirm Landing opens. Tap Continue and complete
   the three-field registration with fictional contacts; no password/OTP is required.
2. Confirm Home and Profile show the saved local customer without DEMO. Restart
   without clearing app data: Home should open without repeated registration.
3. Use Android Back from Home to return to Landing; secondary screens retain their
   app-bar Back actions. Re-enter and confirm bookings reset but the profile remains.
4. Change the device between light and dark mode and confirm both screens follow.
5. From debug Landing, tap Development Login. Submit empty fields, then an invalid email. Check
   field errors and toggle password visibility.
6. With no completed profile, open registration. Check required fields, malformed
   email and invalid mobile numbers; valid `09` and `+63` formats normalize alike.
7. Legacy valid Login remains informational. Debug Continue as Demo Customer
   requires no credentials; identity and Exit Demo remain Profile-only.
8. Open Forgot password? and test empty, invalid, and valid email input. Confirm
   the valid notice explicitly says no reset email was sent.
9. Test Back to Login links, app-bar Back, and Android Back. Open the keyboard
   and scroll each form to its action button, including with validation errors.
10. Repeat auth checks in dark mode. On the owner's connected device, use
    `flutter run -d 35a01127` from this directory.

Widget tests cover startup, forward/back navigation, both system themes, auth
rendering and validation, informational submissions, password visibility, and
360x640 keyboard layouts in both themes.
Task 003 adds sample-card rendering/prices, filtering/clear/empty results,
informational selection, tab/scroll state retention, Profile-only demo identity,
persistent DEMO, and system Back cleanup. Task 004 adds card-to-details mapping,
Back/state retention, booking preview, invalid route input, details layouts, and
demo lifecycle regression coverage. Tasks 005/006 add pricing/form tests and
review/store/cleanup regressions. Task 007 adds 11 list/browse/order/notification/
selection/clearing/isolation/layout tests. Task 008 adds 8 schedule and 15 Details
tests. Task 011 updates Profile, auth-entry and booking regressions for the
client workflow. See TASK_011_REPORT.md for current automated results and
Android verification steps.

## Tracking integration preparation (Task 012)

TrackingRepository defines a future authorized backend data boundary. The
feature-local domain types represent tracker associations, normalized positions,
explicit retrieval availability and provider-reported connectivity. Deterministic
mock fixtures support automated testing. Freshness uses a caller-supplied time
and threshold. Older data retains its timestamp and never implies offline status.
See TASK_012_REPORT.md, docs/GPS_TRACKER_INTEGRATION_DESIGN.md and
docs/GPS_PROVIDER_REQUIREMENTS.md for security decisions and live prerequisites.

Development Login now presents only credential-free demo continuation. The
historical auth forms remain preserved separately for regression/development
use. Normal customer entry continues through Landing > Continue.

## Supabase anonymous authentication (Batch 02)

Startup restores a configured customer session or establishes an anonymous
identity once. Landing and Profile show status and controlled retry. Local
registration is available in unconfigured development mode; failed/recovering
backend authentication does not unlock local profile access. Normal
Continue needs no email/password. Auth identity changes clear all local mock
booking data and return navigation to Landing. Returning from Home clears
visit-local bookings while preserving the SDK identity for later app launches.

The default build makes no auth requests. Backend schema and web sources were
unavailable on this branch, so public configuration plus explicit rollout
approval must follow backend security review. See docs/SUPABASE_CONFIGURATION.md,
docs/SUPABASE_SECURITY_AUDIT.md and docs/SUPABASE_BACKEND_HANDOFF.md.
Supabase SDK persistence uses SharedPreferences. A separate nonsecret boolean
prevents silent identity replacement, without storing credentials in app tables.
The build adds the official supabase_flutter dependency, shared_preferences for
this marker and http only for mocked SDK transport tests. Android INTERNET and
generated native plugin registrations support the new dependency.

Batch 02 verification passed 153 tests and clean analysis. Android debug
compilation passed through direct Gradle with non-incremental/in-process Kotlin
properties after default cross-drive cache failures. See BATCH_02_REPORT.md for
the exact command, configuration limitations and pending device/live checks.

## Development fixtures and local messaging (Batch 03)

Debug Profile contains Developer Tools for explicit Load, Reset and Clear.
Nothing private is seeded on entry. Public sample vehicles remain the prototype
catalog. Seeded DEV booking references cover upcoming, within-schedule and passed
return windows, using the existing rates, shop arrangement and Local mock status.
Loading twice is idempotent. Reset reinstalls the selected seed scenario using the
visit's fixed reference time. Clear removes seeded records. Both preserve manual
mock bookings, manually saved local messages and unsent message drafts. Leaving
Home clears the entire visit, retaining the existing memory-only lifecycle.

Choose Message sample scenario for empty, conversation, unread, long history,
long text and failed-save examples. Load must be active before debug incoming
samples or fail-next-save simulation work. All examples are fictional, and the
store/controller APIs also check debug mode and local-identity ownership.
Backend identities remain ineligible even during temporary connectivity errors.
Tracker fixtures stay isolated data without customer fleet-location UI. Task017
adds explicitly fictional emergency scenarios using its provisional local model.

Messages opens SGT Car Rentals through the existing named /chat route. Local
preview and demo sessions can save customer text in memory with explicit
Saved locally/Failed locally feedback. No message reaches staff. Empty sessions
contain no fabricated shop replies. Unread shop samples appear only through
active development scenarios, and opening chat marks the local samples read.
Drafts survive same-visit tab/Back navigation. Identity changes or Home disposal
remove private messages and drafts. Same-owner auth refresh retains them.
Backend-authenticated customers see a service-unavailable state until a verified
production messaging integration exists. Debug simulations are disabled outside
debug builds.

The feature-local LocalMessage, MessagingRepository, LocalMessagingRepository
and MessagingController separate data, storage contract, memory implementation
and state. Home owns the controller for one visit. The seed listener replaces
only seeded message provenance. Existing auth remains app-owned.
See TASK_015_REPORT.md, TASK_016_REPORT.md and BATCH_03_REPORT.md for actual
verification, limitations and Android checks. The future Realtime design is in
docs/MESSAGING_INTEGRATION_DESIGN.md.

## Emergency assistance and OpenStreetMap

Home and Booking Details share the visit-owned emergency controller. The main
screen has one prominent red SOS button. Pressing it attempts one foreground
phone snapshot, then shows plain incident choices (Vehicle breakdown, Flat tire,
Battery issue, Accident, Out of fuel, Medical emergency, Other). Description is
optional. Confirmation shows the selected incident, original capture time,
coordinates/accuracy or clear GPS fallback, and the prototype disclaimer.
Save locally creates an in-memory request; no staff/emergency service is contacted.
Backend identities retain the existing unavailable-submission restriction.

Internal categories stay out of customer copy. `EmergencyRequest.toLogPayload()`
prepares immutable structured incident/identity/booking/location/status data for a
future authorized backend; it sends nothing. Fixture coordinates are never
exported as phone coordinates. Normal retries retain reference IDs; an uncertain
timed-out save freezes its payload through later errors until success or an
explicit New request. Home ownership/disposal gates reject late callbacks.

Navigation now renders a real interactive OpenStreetMap with flutter_map 8.4.0
and latlong2 0.9.1. Opening Map automatically attempts location once; a fresh phone
snapshot centers the camera and places a marker. Recenter restores it. Denied,
blocked, services-off, timeout and error states offer settings/explicit retry.
Without a fresh phone fix the map uses a clearly labeled default world view.
Fictional fixtures remain textual examples and never draw a geographic route or
pretend to be the customer's phone location. Destination search and driving
routes remain unavailable. SOS preserves navigation context on return.

Geolocator 14.1.2 is shared per Home visit. Startup, ordinary browsing, resume and
return from Settings do not initiate capture; Map entry and the SOS button do.
Granted permission is reused. A recent snapshot (within two minutes) is reused
only after current service/permission/precision checks, preserving its native
capture timestamp and accuracy. A precision downgrade requires a new reading.
A permission denial does not repeatedly prompt in the visit. Acquisition is
bounded and stops after one result; Back, background and owner changes cancel it.
Only existing Android coarse/fine location permissions are used; no background
tracking, foreground-service mode, tracker hardware or Google Maps is enabled.

OSM tiles use `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, application-specific
User-Agent `G-FLEET/1.0 (com.example.g_fleet_mobile)`, visible copyright/legal link,
normal HTTP-aware caching, and no bulk/offline prefetch. Viewed tile area and IP
are necessarily exposed to OpenStreetMap; a map centered on a phone snapshot
therefore reveals its approximate area. Tile images may remain in device cache.
GPS snapshots and SOS logs remain in visit memory; there is no location-history
upload, backend synchronization or dispatch. Tiles stop immediately on background
and are detached while SOS covers Map; resume creates a fresh tile provider
without automatically acquiring GPS.

See [current SOS/OSM report](TASK_SOS_OSM_REPORT.md),
[phone location architecture](docs/PHONE_LOCATION_SERVICE.md), and
[navigation integration design](docs/MOBILE_NAVIGATION_INTEGRATION_DESIGN.md).
Earlier TASK_017 through TASK_019 and Batch reports describe historical checks.
Physical Android GPS, permission dialogs, tile networking/cache, licensing link,
accessibility and background cancellation remain manual verification items.
## Local Notification Center

Home's dashboard bell opens visit-local notices with unread filters and read
actions. Saved mock bookings and assistance examples generate local notices;
backend notification history and push delivery are unavailable. Profile's debug
Developer Tools require explicit sample loading and include notification scenarios.
Reset/Clear affect fictional samples and preserve manually generated local notices.
See [Task020 report](TASK_020_REPORT.md) and
[future notification design](docs/NOTIFICATION_INTEGRATION_DESIGN.md).

## Connectivity and local recovery

The app observes network interfaces only while foregrounded. Offline/unknown
indicators leave local browsing, bookings, messages and SOS preparation usable;
an available interface does not verify internet, authentication or map services.
Connectivity changes trigger no auth retry, synchronization, sending or GPS capture.
Message load/save and local SOS saves time out after15seconds with retained text
and explicit duplicate-safe retry. Staff messaging/notification history/
emergency delivery remain unconfigured. See
[offline architecture](docs/OFFLINE_AND_CONNECTIVITY_DESIGN.md) and
[Task021 report](TASK_021_REPORT.md). Physical Android verification remains pending.

## Frontend refinement and integration readiness

Queued entry actions now preserve a single destination and local booking visit.
Auth/message/SOS statuses have meaningful announcements; GPS and saved-assistance
states use readable labels. Developer Tools scenario menus support enlarged text.
The existing theme and four tabs remain. See [Task022 report](TASK_022_REPORT.md)
and the [eleven-feature readiness matrix](docs/MOBILE_INTEGRATION_READINESS.md).
Production backend/guidance and physical Android accessibility/GPS checks
remain pending; local examples do not synchronize automatically.

Batch05 final verification:288 tests passed; final analysis clean; formatting110
files/0 changes; Android debug APK compiled with the documented process-local
Gradle workaround. Normal network-state access is the only new Android permission;
no push/background-location/foreground-service permission was added. See
BATCH_05_REPORT.md for the pending owner Android/GPS/accessibility checklist and
docs/MOBILE_INTEGRATION_READINESS.md for the eleven-feature production prerequisites.

## Batch06 verification/preparation
See BATCH_06_REPORT.md and TASK_024_1_REPORT.md for final test/build results and
unexecuted SQL review paths. Default approval=false keeps local profiles/demo
working. Do not activate staging from config in this batch. No prototype contacts
are uploaded automatically. Booking/pricing/messaging/notification/SOS/OSM behavior
remains local as before; documented database booking rules are not wired into the
mock booking engine. The Flutter CAPTCHA integration from Task024.2 has been
removed. Anonymous sign-in uses the existing Supabase SDK flow without a client
CAPTCHA token; restored sessions and refreshes remain handled by SDK storage.
Backend auth remains fail-closed unless the HTTPS URL, public key, and explicit
`SUPABASE_AUTH_APPROVED=true` configuration are present. The staging approval
flag remains false. No service-role or secret key is included in Flutter. See
`TASK_024_2_REMOVAL_REPORT.md`; the old Task024.2 report is historical.
Staging activation/registration remains pending backend owner review and setup.

Task024.1.1 corrects the registration SQL for confirmed unrestricted varchar.
Shared registration validation now uses trimmed name1–150/emailmax254 Unicode
codepoints, basic email syntax and canonical PH mobileexact13. Future bounded
columns additionally constrain server inputs. Contacts remain unverified. See
TASK_024_1_1_REPORT.md for actual verification and pending SQL runtime checks.
