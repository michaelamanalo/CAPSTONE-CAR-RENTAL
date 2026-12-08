# Task 024.3.1A — Mobile backend integration readiness audit

Date: 2026-12-08 (Asia/Manila). Documentation-only inspection.
Paths below are relative to `mobile/g_fleet_mobile/` unless stated.

## 1. Executive summary

The app has implemented, conditionally wired Supabase **authentication and
customer-profile adapters**. Vehicle catalogue, availability/pricing, reservations,
payment proof, lifecycle simulation, reference allocation, messaging, notifications
and SOS remain local; remote feature connectors are absent from this checkout.
Maps use external OpenStreetMap tiles and phone GPS, independently of Supabase.

The inspected staging JSON exists, matches the expected main-staging URL, contains
an apparent legacy anonymous public-key type, is ignored/untracked, and retains
`SUPABASE_AUTH_APPROVED=false`. These observations do not validate the key or
deployment. **Actual network connectivity: NOT VERIFIED.** Main staging,
disposable and production databases were not contacted.

Principal readiness blockers:

1. Enabling authentication does not replace the app's local BookingStore,
   persistence, availability checks or receipt submission with backend operations.
2. The exact executable registration RPC is `gfleet_customer_register`, with
   three contact inputs. Latest staging signature, deployment, grants, triggers
   and policies are UNVERIFIED. Other supplied historical names are not aliases
   established by this repository.
3. Historical database rules may differ from new mobile timed holds, statuses,
   categories, durations and timestamps. Compare the latest main-staging snapshot
   before proposing implementation changes.
4. SDK packages are not feature connectors: there are no application Supabase
   Storage operations or Realtime subscriptions.

This is an audit-completion assessment, not permission to enable authentication
or a claim that backend integration is ready. No mock records or synthetic
receipts may be migrated/uploaded into staging.

## 2. Repository state and evidence boundaries

Confirmed repository: `D:/Codestuuf/CAPSTONE-CAR-RENTAL`; branch
`FLUTTER-FRESH-START`. The checkout contains the mobile project/platform folders,
not a separate web/backend application or current deployed-schema export.
Relevant documentation is under the Flutter project's `docs/`; repository-root
`docs/` is absent. No AGENTS.md found in the repository or inspected ancestors.

Initial Git state had no modified tracked files. Preserved existing untracked
work: `TASK_024_2_5_REPORT.md`, `TASK_024_2_5_PROGRESS.md`, and
`test/booking_workflow_integration_test.dart`. Only this report and
`TASK_024_3_1A_PROGRESS.md` are audit deliverables. No Git writes, branch changes,
SQL execution, application/configuration changes, live service calls, package
installation/upgrades, data deletion or uploads were performed.

Evidence categories:

- **Current source:** inspected executable Dart, local codecs and configuration
  metadata. Static composition does not establish an installed APK's defines.
- **Historical documentation/proposal:** older owner-supplied database summaries,
  task reports and unexecuted SQL. Not current database evidence.
- **UNVERIFIED:** actual connectivity, credentials, deployed schema/function/
  policy/settings compatibility and effective privileges.

Status vocabulary: **IMPLEMENTED** means a connector exists and is wired in
executable source, even when runtime selection is gated. **PARTIAL** means
incomplete infrastructure; **LOCAL ONLY** means local/mock operation;
**MISSING** identifies a required mobile connector absent from the checkout;
**UNVERIFIED** identifies unestablished deployed compatibility. Implementation
status and compatibility are separate axes. A backend function is never deemed
missing simply because Flutter does not call it.

## 3. Inspected files and historical evidence

Current inspection covered:

- `pubspec.yaml`, `pubspec.lock`, `.gitignore`, redacted staging-config metadata;
  `lib/main.dart`, `lib/app/app.dart`, `lib/app/router/app_router.dart`.
- Auth interfaces/controller/scopes/session/demo/mock adapters,
  `lib/features/auth/data/supabase_customer_auth_repository.dart` and
  `data/customer_identity_history.dart`.
- Profile model/controller/local/Supabase/routed repositories, entry gate and
  profile presentation.
- Booking draft/price/schedule/lifecycle models, store/persistence/receipt files,
  form/review/list/details/payment screens and countdown widgets.
- Home composition, sample vehicles/dashboard/vehicle summary; all files in
  `lib/core/references/` and development fixture/controller/tools.
- Message, notification and emergency repositories/models/controllers;
  notification event projection/preferences; SOS presentation and codec.
- Navigation repository/models/controller/map widget, phone-location interface/
  geolocator implementation, connectivity service/controller, tracker models,
  Android main manifest and relevant test/historical-verification evidence.

Historical reports read: `TASK_024_1_REPORT.md`, `TASK_024_1_1_REPORT.md`, and
`TASK_024_2_1_REPORT.md` through `TASK_024_2_5_REPORT.md`. Their progression is
prepared profile RPC → varchar compatibility correction → local holds → receipt
recovery → lifecycle/payment separation → optional references → integrated local
verification. Current source supersedes earlier deferred-feature statements.

Read `docs/SUPABASE_SECURITY_AUDIT.md`, `SUPABASE_BACKEND_HANDOFF.md`,
`SUPABASE_CONFIGURATION.md`, `CUSTOMER_REGISTRATION_DESIGN.md` and all four
registration proposal/rollback/verification/security-specification files in
`docs/backend_proposals/`. SQL was inspected as text only. Old CAPTCHA preparation
and old deployment statements are historical, not current executable requirements
or independently verified settings. No external documentation was fetched.

## 4. Integration architecture and Supabase infrastructure

Entry: `main()` → `GFleetApp` (`lib/main.dart:5`). The app owns auth/profile,
booking, connectivity, local-notification and reference state. Constructor
injection accepts auth/profile repositories, connectivity service and BookingStore;
scopes expose these to routes. CustomerEntryGate protects customer routes
(`lib/app/router/app_router.dart:39`).

| File / component | Responsibility and implementation | Application use / source mode | Limitation / missing requirement |
| --- | --- | --- | --- |
| `pubspec.yaml:34`, `pubspec.lock:896` / supabase_flutter | IMPLEMENTED dependency, locked 2.18.3 | Auth/profile imports | SDK presence does not establish feature or deployment readiness. |
| `lib/features/auth/data/supabase_customer_auth_repository.dart:10` / SupabaseAuthConfiguration | IMPLEMENTED compile-time URL/key/approval screening and repository selection | Used at `lib/app/app.dart:73`; checked approval false selects unconfigured mode | No live readiness probe, project allowlist, signature check or runtime JSON loader. |
| Same file `:76`, `:147` / SupabaseCustomerAuthRepository.initialize | IMPLEMENTED lazy SDK initialization, debug logging false, URI session detection false | Conditional backend path; not selected by checked/default false approval | Actual Auth settings and session/device behavior UNVERIFIED. |
| Same file `:98` / customerProfileClient | IMPLEMENTED lazy shared client getter | Profile adapter receives it at `app.dart:79` after auth composition | No common remote feature API layer for bookings/communications. |
| Same file `:106`, `:188`, `:214`, `:240` / changes, restore, establish, signOut | IMPLEMENTED Auth stream/refresh/anonymous sign-in/logout | Conditional backend-backed; unconfigured/mock alternatives | Not business-row registration; live rate limits/settings/refresh UNVERIFIED. |
| Same file `:58`; `data/customer_identity_history.dart:4` / observed storage/history | IMPLEMENTED SDK persistence and project-scoped nonsecret attempt marker | Backend initialization; local identities use separate keys | SDK SharedPreferences is not encrypted hardware-backed storage; identity-loss recovery absent. |
| `lib/features/auth/customer_auth_controller.dart:7` / CustomerAuthController | IMPLEMENTED single-flight lifecycle, bounded operations, status/owner epochs | App-owned all modes | SDK authentication is not server-enforced business authorization. |
| `lib/features/profile/supabase_customer_profile_repository.dart:11` / SupabaseCustomerProfileRepository | IMPLEMENTED USERS SELECT and registration RPC | Conditional backend source; deployed compatibility UNVERIFIED | No update operation; strict timestamp/contact mapping; reference SELECT omission. |
| Same file `:172` / RoutedCustomerProfileRepository | IMPLEMENTED local/backend owner routing | Default composition | Backend failure never falls back to local profile; absent backend throws. |
| `lib/features/profile/customer_profile_controller.dart:12` / controller/entry gate | IMPLEMENTED load/create/retry/loading/stale-owner guards | Local or backend according to owner | Contacts unverified; incompatible older profiles fail closed. |
| `lib/features/bookings/data/booking_store.dart:16` / BookingStore | LOCAL ONLY admission, queue, availability, expiry, receipt operations | Always composed at `app.dart:56` with local preferences | Remote command/query abstraction, server clock, UUID/fleet and conflict mapping MISSING. |
| `lib/features/bookings/data/receipt_files.dart:98` / PrivateReceiptFiles | LOCAL ONLY validated private image copy/read/delete | Default store implementation | No bucket/upload/download/signed-access or remote receipt metadata adapter. |
| `lib/features/notifications/data/preferences_notification_repository.dart:9` | LOCAL ONLY durable events/read flags; demo uses memory | App-owned writer; backend-owner controller unavailable | No server event/read adapter; void replaceLocal does not acknowledge remote writes. |
| `lib/core/references/local_reference_registry.dart:15` | LOCAL ONLY durable assignment/high-water ledger | App-owned local repository dependency | Not global/server allocation; bindings must not be imported as production references. |
| `lib/core/connectivity/connectivity_service.dart:5` / ConnectivityService | IMPLEMENTED platform interface-state observation | App ConnectivityController | Not internet, key validity or Supabase health/reachability. |
| `lib/features/navigation/presentation/widgets/current_phone_map.dart:22` / NetworkTileProvider | IMPLEMENTED third-party tile transport | Map widget, independent of Supabase | OSM service/network dependency; no request made during audit. |
| `lib/core/location/geolocator_phone_location_service.dart:8` | IMPLEMENTED phone permission/fix/timeout/cancel service | Shared SOS/navigation service | Phone GPS only; not tracker telemetry or database upload. |
| SDK Auth/PostgREST HTTP | IMPLEMENTED transport underlying the two adapters | Conditional backend path; tests inject HTTP | No custom generic booking/payment HTTP layer found. |
| Application Realtime / Supabase Storage | MISSING feature integrations; SDK dependencies exist | No application subscription or storage operation found | Require feature contracts, policies, reconnect/access behavior and deployment evidence. |

Locked related packages: supabase 2.16.5, supabase_common 0.1.2, gotrue 2.27.3,
postgrest 2.9.1, realtime_client 2.13.2, storage_client 2.8.1, http 1.6.0 (direct
dev), SharedPreferences 2.5.6, flutter_map 8.4.0, geolocator 14.1.2,
connectivity_plus 7.3.1, image_picker 1.2.4 and path_provider 2.1.6.
No dependency versions changed. Installed SDK cache source was inspected for
lifecycle-refresh handling; SDK initialization was not executed.

## 5. Configuration readiness

| Check | Local observation |
| --- | --- |
| `config/staging.local.json` exists | Yes; inspected through a redacted metadata summary only. |
| Configured URL | HTTPS root matching `aoeyobbowvqcqaspeskj.supabase.co`, the expected main-staging project. |
| Key type | Present; local payload decoding indicates a legacy JWT with role anon. No raw key printed. Signature, expiry, key/project binding and acceptance NOT VERIFIED. |
| Approval | SUPABASE_AUTH_APPROVED remains false; unchanged. |
| Ignore/tracking | `.gitignore:52` ignores `/config/*.local.json`; check-ignore confirms; config is not tracked. |
| Actual network/auth settings | NOT VERIFIED; no connection or credential-validation request. |
| Disposable project `nizsdtcedfzxkbllipzl` | Not used/contacted; not substituted into configuration. |
| Debug/release | Auth gate is based on compile-time defines in both modes, not kDebugMode. Demo/tools have separate debug guards. |
| Config JSON / installed binary | JSON is not auto-loaded by Dart. Future authorized builds must pass defines explicitly; file existence does not prove an installed APK's configuration. |

`SupabaseAuthConfiguration.usable` (`...supabase_customer_auth_repository.dart:25`)
requires approval, HTTPS/nonempty host, no URL userinfo/query/fragment and root
path, plus valid-looking publishable syntax or a three-part JWT carrying role anon.
Secret/privileged key types are rejected by this gate. This is format screening,
not cryptographic verification or authorization. Missing/invalid/unapproved config
intentionally selects explicit local mode; runtime backend auth failures retain
backend retry/recovery rather than substituting a mock authenticated identity.

## 6. Authentication and registration contract

### 6.1 Identity, restoration, refresh and logout

CustomerAuthRepository (`lib/features/auth/customer_auth.dart:34`) exposes
initialize/restore/establish/signOut/dispose and a changes stream. Default
UnconfiguredAuthRepository makes no SDK sign-in; the local profile repository
separately persists a stable random local owner and distinct business-profile UUID.
Mock auth is a test/development seam; LocalPreviewSession is only a visit identity.

SupabaseCustomerAuthRepository calls `auth.signInAnonymously()` without CAPTCHA
(`...supabase_customer_auth_repository.dart:219`). CustomerAuthController restores
before establishing and retains an identity-may-exist marker across ambiguous
signup/session loss to prevent silent replacement. Definite rejected new signups
may clear their marker. Auth stream changes update owner epochs and reset stale
profile/navigation state. restore explicitly refreshes expired sessions; default
SDK Flutter lifecycle auto-refresh is retained. Actual server/device restoration
and refresh are UNVERIFIED; local SDK source inspection is not runtime evidence.

Profile operations check an unexpired session, matching current/session/owner IDs
and anonymous-user status before and after their 20-second operation
(`supabase_customer_profile_repository.dart:25`). Non-anonymous signed-in users
are rejected by this customer adapter. Auth errors become sanitized statuses;
profile transport/permission/SQL/parsing errors become CustomerProfileUnavailable.

Client creation is single-flight per owner; server idempotency must enforce
durable duplicate prevention. Registration sends only normalized name/email/phone.
Name is trimmed 1–150 Unicode code points, email required/basic syntax/max254,
PH phone canonical +639 form of length13 (`customer_profile.dart:6`). Contact
formatting is not verification or account recovery. No password/email OTP or
recovery connector exists.

`customer_profile_screen.dart:164` shows Log out for a verified backend identity OR
a debug non-demo context. The preserved local debug button is not the only logout
case: backend logout can be visible in release. Failures show a controlled message.
Anonymous logout/identity-loss policy still requires product/security review;
unverified contacts cannot recover that identity.

### 6.2 Exact current executable database operations

Profile retrieval: `SupabaseCustomerProfileRepository.retrieve`, source `:60`:

- `.from('USERS')` in the default client schema.
- Exact SELECT: `user_id,auth_user_id,name,email,phone_number,role,is_active,created_at,updated_at`.
- Filter `.eq('auth_user_id', owner.userId)`; owner.userId here is the Auth UUID.
- Zero rows means absent; exactly one valid row restores; duplicates/foreign/
  inactive/noncustomer/malformed rows fail closed. Query filters do not replace RLS.
- user_id is the distinct business UUID; auth_user_id matches Auth owner; role
  customer/active true, normalized valid contacts and ordered times are required.

Registration: `SupabaseCustomerProfileRepository.create`, source `:73`:

| Element | Exact expectation |
| --- | --- |
| RPC name | `gfleet_customer_register` at `:84`; historical proposal uses public schema. |
| Inputs | `p_name`, `p_email`, `p_phone_number`, Dart Strings after normalization; proposed PostgreSQL types text,text,text. |
| Not sent | No IDs/auth_user_id, role, active flag, timestamps or privileged metadata. |
| JSON return | List/SETOF array containing exactly one map; bare map/zero/multiple rows rejected. |
| Required return keys | user_id, auth_user_id, name, email, phone_number, role, created_at, updated_at, is_active. |
| Optional mapper field | reference_id if supplied; current SELECT and SQL-proposal return list omit it. |
| Proposed SQL types | UUID/UUID; name/email/phone_number character varying; role public.role; created_at timestamp without time zone; updated_at timestamp with time zone; is_active boolean. These are historical/proposal assumptions, not latest deployment facts. |
| Timestamp decoder | created_at MUST be zone-free text interpreted as Manila wall time; updated_at MUST carry Z/numeric timezone. Calendar values checked; 1–6 fraction digits accepted. Zoned created_at or zone-free updated_at is rejected (`:116`, `:134`). |
| Client errors | All collapse to CustomerProfileUnavailable; controller retains input/retry. Client does not interpret individual SQL error codes. |
| Server ownership expectation | Derive auth.uid(), enforce signed-anonymous customer eligibility, generate distinct business UUID/role/times, prevent cross-owner merging and duplicate creation. |
| Status | IMPLEMENTED conditional client connector; deployed Auth/RPC/RLS compatibility UNVERIFIED. |

### 6.3 Names, proposals and trigger distinctions

| Name | Repository evidence | Unestablished facts |
| --- | --- | --- |
| gfleet_customer_register | Executable Flutter RPC; proposed ordinary SQL function at `docs/backend_proposals/024_1_customer_register.proposed.sql:28`; historical handoff/reports | Current existence/signature/deployment. Inspected proposal is not a trigger function. |
| gfleet_register_customer | No occurrence in repository Dart/SQL/Markdown/TypeScript search; supplied by user as historical possibility | Cannot identify as RPC, trigger, alias or deployed object without snapshot. |
| gfleet_register_mobile_customer | Same: no repository occurrence | No alias/rename/trigger/deployment inference justified. |
| private.gfleet_core_role() | Historical authorization helper, `docs/SUPABASE_SECURITY_AUDIT.md:110`; not called by Flutter | Current body, privileges, owner, callers and trigger relationships unknown. |

The SQL proposal remains an unexecuted review artifact. It requires auth.uid() and
a signed top-level is_anonymous claim, returns existing active customers unchanged,
rejects staff/admin/inactive/invalid profiles, uses the existing partial auth index
for concurrency, and creates server UUID/role/time values. SECURITY DEFINER uses
empty search_path, qualified objects and restricted EXECUTE. Seven fixed runtime
messages: GFLEET_AUTH_REQUIRED, GFLEET_ANONYMOUS_REQUIRED, GFLEET_INVALID_CONTACT,
GFLEET_SCHEMA_REVIEW_REQUIRED, GFLEET_REGISTRATION_UNAVAILABLE,
GFLEET_REGISTRATION_RETRY, GFLEET_PROFILE_RESTRICTED. Deployment preflight codes
are not app-mapped runtime categories. Rollback/catalog SQL was not executed.
Task024.1.1's unrestricted-varchar correction supersedes the older bounded-only
blocker; latest triggers/DDL/privileges/timestamp compatibility still need evidence.

## 7. Feature-by-feature connector audit

### 7.1 Customer profile

LocalCustomerProfileRepository (`lib/features/profile/customer_profile_repository.dart:29`)
creates/restores a local owner/profile in separate preferences keys. Supabase and
routed adapters exist as above. Interface supports retrieve/idempotent create,
not update/edit. Business userId and Auth authUserId are distinct. Optional SGT
reference exists, but ordinary remote SELECT cannot fetch reference_id yet.
Backend failures never import local contacts. Need exact USERS DDL, owner policy,
registration/time/reference contracts; any future profile editing requires its
own approved contract. Do not assume columns/functions already exist.

### 7.2 Vehicle catalogue

SampleVehicle (`lib/features/home/data/sample_vehicles.dart:2`) and four constants
provide make/model/category/integer dailyRatePesos/optional referenceId/isLocal.
Categories are Sedan/SUV/MPV. Dashboard directly consumes fixtures and routes pass
SampleVehicle. There is no VehicleRepository, remote source, pagination/loading
connector, stable fleet UUID or real image source. Local key is make/model
(`booking_store.dart:279`), insufficient for multiple real cars of one model.
Customer-safe catalogue connector: MISSING in Flutter; server projection existence
UNVERIFIED. Required semantics are stable fleet ID, safe public description/
make/model/category/reference/image/rate and schedule availability; these are not
asserted SQL column names. Server must compute quote; private fleet/telemetry
fields must not be exposed through a broad customer read.

### 7.3 Timed reservation, availability and pricing

BookingStore (`.../data/booking_store.dart:16`) is concrete local state with one
serialized queue and injected clock/holdDuration/persistence/receipt/reference
dependencies. BookingPersistence is a local snapshot seam, not a remote booking
command/query service. BookingDraft has requestId, SampleVehicle, dates and a
locally computed quote.

Default positive configurable hold is 60 minutes. Local first queued valid save
wins; half-open ranges lock a make/model schedule. One Pending Unpaid/Submitted
booking per owner is enforced. Unpaid expires at the saved deadline; Submitted/
Verified/Approved/Active keep their lock. Expired/Completed/Cancelled/Rejected
release dates and retain history. Request-token retries retain the original
record/deadline. ReservationCountdown reads saved expiry minus device clock;
RentalSchedule is a schedule indicator, not fleet availability or GPS.

Backend must own stable fleet IDs, schedule-based locks, default configurable
60-minute hold, first valid DATABASE TRANSACTION wins, authoritative timestamps,
backend-computed prices, durable idempotency/owner limits, atomic receipt/expiry
processing, persistent expired history, and shared walk-in/mobile rules. No named
booking RPC is called by Flutter. Historically documented server functions may
already implement portions; timed-hold/payment compatibility remains UNVERIFIED.

### 7.4 Payment confirmation/proof

PaymentInstructions (`.../domain/payment_instructions.dart:1`) is an injected
static demonstration map, not approved payable account information. Gallery picker
uses image_picker without full metadata. PrivateReceiptFiles validates image
extension/signature/decode/size/pixels, uses randomized private filenames and
bounded reads (5 MiB/16 million pixels; `.../data/receipt_files.dart:16`, `:98`).
ReceiptAttachment only has fileName/byteLength; no remote object/payment ID exists.

Store selects/replaces/removes drafts, rechecks owner/visit after async work,
rejects at/after expiry, records Submitted/receiptSubmittedAt and allocates a local
payment reference. Selection is not submission; submission is not verification or
approval. Completed private draft saves recover after restart; death inside the
native picker may require reselection. File/metadata/ledger writes are separate.

MISSING mobile connectors: approved instructions, private upload, atomic receipt
submission, private retrieval/signed access and payment/review-status sync. Target
names/bucket/columns: BACKEND CONTRACT REQUIRED. Staff must verify actual receipts;
no payment gateway is required. Synthetic receipts must never auto-upload.

### 7.5 Rental lifecycle

`.../domain/local_booking.dart:16` defines canonical BookingState/PaymentStatus
and legacy ReservationState. Controlled DEV fixtures simulate verify/reject,
approve, pickup, return, cancellation/rejection/expiry. No ordinary customer-store
method approves or confirms pickup/return. Active rental countdown is separate
from the payment hold; time alone does not complete rentals. Remote state/history,
server milestones/public reasons and reconnect synchronization are MISSING.
Latest database enums must be mapped explicitly, not equated to Dart names/UI text.

### 7.6 Universal references

`lib/core/references/sgt_reference.dart:16` validates approved formats; local ledger
retains bindings/high-water values and reserved DEV references without record-count
allocation. Optional profile/vehicle/booking/payment/SOS fields display gracefully
when absent. Internal IDs remain associations, never display references as auth.
Backend must eventually originate authoritative references; column existence is
unknown. Missing backend refs must not invoke local generation. Profile mapper
supports optional reference_id but SELECT/proposal omit it. Alert/Geofence/Report
and Admin/Staff standards do not implement administrative mobile features.

### 7.7 Messaging

MessagingRepository.load/save exists (`.../messages/data/messaging_repository.dart:4`),
but Home directly instantiates LocalMessagingRepository (`home_screen.dart:145`).
Messages are visit-owned memory: id, default rental-shop conversation, sender
customer/staff enum, text, client time, send state/unread/seeded. No sender UUID,
recipient UUID or backend DTO. Controller already has loading/timeouts/retry/draft
retention, but blocks backend owners via canUseLocal. Remote list/send/read-mark,
pagination and subscription are MISSING. Conversation membership and sender/
recipient/auth/time/dedup contracts are required. No automatic local-draft sending
on reconnect or fabricated staff delivery is authorized.

### 7.8 Notifications

NotificationRepository.load(ownerId)/void replaceLocal exists. Preferences stores
local non-DEV events/read flags; demo uses memory. Controller projects stable
booking milestone event IDs and SOS instance-key associations; read flags survive
local restore. Backend-owner use is unavailable (`home_screen.dart:181`). No
remote list/read-update/event adapter, channel or push service exists. Need owner
policies, authoritative event IDs, read synchronization, dedup/history/reconnect
contracts. SDK realtime_client does not constitute a subscription/publication.

### 7.9 SOS

EmergencyRepository.save has only LocalEmergencyRepository: memory-only, local
reference assignment, save dedup, no transport. Controller blocks local submission
for backend owners, checks current visit/booking, and handles optional phone fix
and permission/unavailable/error states. EmergencyRequest lacks a stable vehicle
ID, server report ID/status or remote acknowledgment. It has local id, customer/
booking references, category/description/phone fix/client time/state, optional SGT
reference and local instance key. Home uses auth identity if present, otherwise
ephemeral LocalPreviewSession (`home_screen.dart:158`), not consistently business
profile UUID. toLogPayload prepares semantic keys but sends nothing; it is not an
approved SQL insert schema. Need server owner/authorized booking/fleet association,
type/status/privacy/retention/time/reference/idempotent submission/status contract.
Tracksolid and proximity tracking remain deferred.

### 7.10 Maps and navigation

CurrentPhoneMap uses OSM network tiles
(`.../navigation/presentation/widgets/current_phone_map.dart:207`) with attribution,
errors and lifecycle ownership. url_launcher opens attribution; there is no real
geocoder/driving-route provider. NavigationRepository.preview is synchronous and
returns fictional DEV routes only; controller search says real search unconfigured.
Geolocator provides PHONE coordinates/accuracy/native time with permission,
timeout/cancel handling. Android main manifest declares Internet/coarse/fine
location, not background location. Tracker domain types distinguish vehicle
association/fix/freshness but no live telemetry connector exists. Phone GPS is not
tracker GPS, rental proof or customer-vehicle proximity. Live map/network/native
location behavior was not exercised in this audit.

## 8. Consolidated backend contract inventory

Only Auth API operations and the two profile operations below are called by
current application source. All other feature targets are BACKEND CONTRACT
REQUIRED, not proposed function/table names. For future customer-private operations,
the server must derive the authenticated actor and verify business-owner/FK
mapping; neither caller IDs nor local display refs authorize access.

| Feature / source / caller | Target / exact name | Inputs → expected output | Auth / ownership / errors | Implementation / compatibility |
| --- | --- | --- | --- | --- |
| Auth, `lib/features/auth/data/supabase_customer_auth_repository.dart:156`, initialize | SDK Supabase.initialize / Auth infrastructure | screened URL/public key and SDK options → shared SDK client/session persistence | Approval required; sanitized controller errors; no business table grant | IMPLEMENTED conditional; live UNVERIFIED |
| Auth, same `:188`, restore | SDK currentSession / refreshSession | SDK persisted session → same anonymous Auth identity or null/recovery-required | Anonymous session and expiry checked; no silent replacement; timeout/network/auth failures sanitized | IMPLEMENTED; live UNVERIFIED |
| Auth, same `:214`, establish | SDK signInAnonymously | No contact/role/CAPTCHA payload → anonymous session/user UUID | No prior recoverable identity; signup marker before request; definite/ambiguous failures distinguished | IMPLEMENTED; provider settings UNVERIFIED |
| Auth, same `:106`, changes; `:240`, signOut | SDK onAuthStateChange / signOut | Auth events/logout → owner/status change | SDK session-derived owner, stream invalidation and controlled error handling | IMPLEMENTED; live UNVERIFIED |
| Profile, `lib/features/profile/supabase_customer_profile_repository.dart:60`, retrieve | default-schema USERS SELECT | auth_user_id filter; exact nine selected fields in §6 → zero/one validated profile | Valid anonymous session matches filter; effective owner RLS required; duplicates/wrong fields/role/inactive/errors rejected | IMPLEMENTED conditional; schema/RLS UNVERIFIED |
| Profile, same `:73`, create | RPC gfleet_customer_register | p_name/p_email/p_phone_number Strings (proposed text) → one-row list of nine fields, optional mapped reference_id | Valid anonymous session; server derives owner; generic CustomerProfileUnavailable; SQL details in §6 | IMPLEMENTED conditional; deployment UNVERIFIED |
| Profile editing, `customer_profile_repository.dart:16` | No method/target/name | Desired editable fields/result/error semantics not agreed | Must not edit ownership/role/active state | MISSING; BACKEND CONTRACT REQUIRED if editing is authorized |
| Catalogue, `lib/features/home/data/sample_vehicles.dart:2`, Home/dashboard | No remote target | safe fleet/category/reference/rate display → paged/listed stable vehicles | Customer-safe field projection and grants; async load/error states needed | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Availability/quote, `lib/features/bookings/domain/rental_pricing.dart:8`, store availabilityError | No remote target | stable vehicle + rental interval → authoritative availability/quote/validity | Server time/pricing, shared walk-in rules, conflict/validation errors | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Reservation, `lib/features/bookings/data/booking_store.dart:309`, confirm | No current RPC/table target | draft request token + fleet/range → server booking UUID/reference/state/quote/hold timestamps | Actor derived, atomic first-transaction wins, server limits/idempotency; current local StateError not a server error contract | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Booking history/status, same `:60`, `:172` | No remote target | owner-scoped pagination/refresh → bookings, payments, milestones/public reasons | Own records only; no client authority over staff states; offline/stale/conflict handling required | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Payment instructions, `lib/features/bookings/domain/payment_instructions.dart:1` | No remote target | approved instruction request → current customer-safe methods/payee/version | Verified origin/validity; no payable defaults invented | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Receipt upload/read, `lib/features/bookings/data/receipt_files.dart:91`, importImage/read | No Storage bucket/object operation | validated image → private object identifier; authorized retrieve → bytes/short-lived access | Owner/staff policy, upload validation/limits, expiry and safe cleanup; file paths cannot serve as remote IDs | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Receipt submission/status, `booking_store.dart:524`, submitReceipt | No remote target | booking + authorized object + idempotency → accepted receipt/payment ID/reference/submission/state | Atomic before-deadline acceptance; no direct payment verification; retry/conflict/expiry contract needed | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Lifecycle sync, `lib/features/bookings/domain/local_booking.dart:16`, models/details | No remote target | current server booking/payment/history → mapped states/timestamps | Staff events server-controlled; public reason only; unknown enums fail safely | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| References, `lib/core/references/sgt_reference.dart:87`, readOptional | No separate server allocator call | authoritative entity field → optional validated display ref | Internal UUIDs retained; no local allocator for missing backend values | PARTIAL field support / synchronization MISSING; BACKEND CONTRACT REQUIRED |
| Messaging, `lib/features/messages/data/messaging_repository.dart:4`, load/save | No table/RPC/channel called | authenticated conversation/list/send/read operation → server message identity/time/receipt | Membership/sender/recipient verified; current enum/client ID not authorization; offline retry/dedup required | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Notifications, `lib/features/notifications/data/notification_repository.dart:4`, load/replaceLocal | No remote target | server event listing/read updates → owner events/read state | Owner-only updates, stable event dedup, reconnect/read acknowledgment contract | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| SOS, `lib/features/emergency/data/emergency_repository.dart:5`, save | No remote target | incident/optional phone fix + authorized associations → server report UUID/reference/time/status | Server derives owner; availability is not staff delivery; idempotency/permission/privacy/error rules needed | LOCAL ONLY / remote MISSING; BACKEND CONTRACT REQUIRED |
| Realtime application subscriptions | None | Feature event contract not agreed | RLS/publication/channel authentication and reconnect policy unknown | MISSING mobile usage; backend publication compatibility UNVERIFIED |
| Phone/map/navigation | OSM tiles; native Geolocator; no database target | viewport/phone fix; DEV route previews only | Native permission/tile-service controls, independent of DB authorization | Platform/external implementation; live behavior NOT VERIFIED |

### Historical database names — not executable mobile calls

`docs/SUPABASE_SECURITY_AUDIT.md:129` reports these older public RPC names:
gfleet_booking_availability, gfleet_booking_create, gfleet_booking_cancel,
gfleet_booking_approve, gfleet_booking_reject, gfleet_booking_pickup,
gfleet_booking_return. Flutter calls none of them. Full arguments, return types,
ACLs and bodies must be supplied; do not invent parameter bindings or declare
these functions missing. Their current deployment/hold/payment suitability is
UNVERIFIED.

That historical document also lists USERS, VEHICLE, BOOKINGS,
BOOKING_STATUS_HISTORY, MESSAGES, NOTIFICATIONS, EMERGENCY_ALERTS, TELEMETRY_LOGS,
FLEET_ALERTS, GEOFENCE, GEOFENCE_EVENTS, GEOFENCE_VEHICLES,
VEHICLE_ACTIVITY_LOGS and AUDIT_LOGS. Only USERS is named by a current Dart
database call. These names are comparison leads, not proof of latest schemas,
safe customer projections or permissions. No payment table/bucket name is invented.

## 9. Data-model compatibility inventory

Unless explicitly mapped by the profile adapter, serialized names below are LOCAL
JSON keys, not claimed backend columns. Local DateTime values are not server
authority. `.name` stores Dart enum names; an explicit remote mapper is needed.

| Model / source | Internal and display identity | Required / optional semantic fields | Codec, time, enums and source provenance |
| --- | --- | --- | --- |
| CustomerIdentity, `lib/features/auth/customer_auth.dart:17` | userId String = Auth UUID for backend, local identity otherwise; no SGT field | userId, isBackend | Token-free provider wrapper; no custom credential codec. Backend identity comes from SDK session. |
| CustomerProfile / CustomerRegistration, `lib/features/profile/customer_profile.dart:6`, `:60` | business userId UUID distinct from authUserId; optional referenceId | userId/authUserId/name/email/phoneNumber/createdAt/updatedAt/isActive/isLocal; role fixed customer | toJson/fromJson keys user_id, auth_user_id, name, email, phone_number, role, created_at, updated_at, is_active, local_prototype, optional reference_id. Local times UTC ISO; backend mapper separately handles strict historical timestamp semantics. Local marker is not a SQL column. |
| SampleVehicle, `lib/features/home/data/sample_vehicles.dart:2` | No fleet ID; local make/model key; optional referenceId | make, model, category, int dailyRatePesos; optional referenceId, isLocal default true | No standalone backend codec/repository; embedded booking snapshot persists the fields. Category String, rate whole pesos. isLocal/category fixture metadata cannot authorize production fleet access. |
| BookingDraft, `lib/features/bookings/domain/booking_draft.dart:7`; RentalQuote, `rental_pricing.dart:1` | requestId String token; no booking UUID | vehicle, pickup, returnAt, requestId; derived elapsed/billedDays/totalPesos | Token defaults to device microseconds + secure random suffix. Draft quote computed locally using ceil started 24-hour periods; not backend price. Dates snapshot through booking codec. |
| LocalBooking, `lib/features/bookings/domain/local_booking.dart:55` | internal MOCK-* (or DEV-* fixture), nullable customerId = current owner identity; optional referenceId and paymentReferenceId | id/draft/quote/createdAt; optional customerId/expiresAt/receipt/submission/review/approval/activation/completion/closure/public reason; source flag default local | Local v1 preferences codec, canonical + legacy states. No server UUID DTO. Read validates MOCK-* IDs, totals against local rate, deadline order, receipt/lifecycle consistency; it cannot be reused unchanged for server UUIDs/authoritative differently computed quotes. |
| Payment representation, same LocalBooking | No independent payment UUID/model; paymentReferenceId display only; attachment associated by booking ID | PaymentStatus and optional receiptSubmittedAt/paymentReviewedAt/receipt | States unpaid, submitted, verified, rejected; not a known SQL payment enum. Backend payment identity/submission/status mapper MISSING. |
| ReceiptAttachment, same `:48`; ReceiptPolicy/PrivateReceiptFiles | fileName private randomized basename, byteLength; no remote object/payment ID | fileName/byteLength required; image bytes stored separately | Nested receipt JSON metadata only; no bytes/picker path persisted. private filename regex and size bounds checked. Remote bucket/key/hash/MIME/access fields are BACKEND CONTRACT REQUIRED, not current model columns. |
| CustomerNotification / NotificationReference, `lib/features/notifications/domain/customer_notification.dart:14`, `:25` | id, ownerId Strings; optional destination/recordId/instanceKey; no entity SGT field of its own | category/title/body/createdAt; read default false; optional reference; seeded default false | Preferences v1 JSON id/ownerId/category/title/body/createdAt/read/destination/recordId/instanceKey; seeded records excluded. UTC ISO time, enum names. Owner-scoped local key; remote server ID/time/read model not implemented. |
| LocalMessage, `lib/features/messages/domain/local_message.dart:5` | id LOCAL-*/DEV-*; conversationId defaults rental-shop; no customer/staff UUIDs | sender enum, text, createdAt; local state/unread/seeded defaults | No JSON/database serializer; memory copyWith. Sender enum customer/staff and LocalSendState sending/saved/failed. No server sender/recipient, delivery acknowledgment or read-at contract. |
| EmergencyRequest, `lib/features/emergency/domain/emergency_request.dart:36` | LOCAL-SOS-*/DEV-*; customerReference String; optional internal bookingReference/referenceId/localReferenceKey | category/createdAt/state, description default empty, optional location; seeded/fictionalAcknowledgment/isLocal | toJson/fromJson with UTC ISO time and enum names; localPrototype marker; optional location subobject. Codec exists but history is memory-only. toLogPayload semantic snake-case keys are not a verified backend contract and are not transmitted. |
| PhoneLocationFix, `lib/core/location/phone_location_service.dart:17` | No entity/vehicle identity | latitude, longitude, capturedAt, source; optional accuracyMeters, approximate | Valid WGS84 checks; source phone/developmentFixture; capturedAt native client instant. Serialized only when embedded in SOS codec. Not a tracker fix or server-generated timestamp. |

### 9.1 Exact persisted booking fields

`lib/features/bookings/data/booking_persistence.dart:131` writes version1/bookings:
id, referenceId, paymentReferenceId, localPrototype, customerId, requestId,
createdAt, expiresAt, state, bookingState, paymentStatus, paymentReviewedAt,
approvedAt, activatedAt, completedAt, closedAt, publicRejectionReason,
receipt {fileName,byteLength}, receiptSubmittedAt, pickup, returnAt,
vehicle {make,model,category,dailyRatePesos,referenceId,localPrototype},
elapsedUs, billedDays, totalPesos. Optional values may be null; older optional
references/canonical states have compatibility defaults. Dates write UTC ISO;
pickup/return restore to device-local DateTime for presentation. This is a local
storage format, not a proposed database schema.

Canonical booking enum names: pending, approved, active, completed, cancelled,
expired, rejected. Legacy ReservationState additionally uses awaitingPayment and
awaitingVerification. Payment names: unpaid, submitted, verified, rejected.
Lifecycle milestone timestamps must be consistent. Only publicRejectionReason
is modeled, not internal staff/audit notes.

SOS JSON keys (`emergency_request.dart:82`): id, customerReference,
bookingReference, category, createdAt, state, description, seeded,
fictionalAcknowledgment, referenceId, localReferenceKey, localPrototype,
location {latitude,longitude,capturedAt,source,accuracyMeters,approximate}.
Assistance categories: breakdown, flatTire, battery, accident, outOfFuel, medical,
roadside, other. Local save states describe preparation/saving/failure, not the
server's incident-review lifecycle.

### 9.2 Potential mismatches against historical documentation

These are comparison risks until latest staging evidence arrives, not assertions
that the deployed database is wrong or missing objects:

| Source assumption | Historical evidence | Potential integration mismatch |
| --- | --- | --- |
| Local positive duration, even below24h (`rental_pricing.dart:29`) | Old audit `:147` says minimum24h | Validation/quote rejection differences; confirm actual business rule and function body. |
| Local unpaid timed Pending holds block schedules | Old audit `:143`, `:176` describes Approved/Active overlap protection and competing Pending requests | New 60-minute hold and unverified locks may require different backend support; inspect before any change. |
| Dart Expired/Rejected plus separate payment states | Old booking enum Pending/Approved/Active/Completed/Cancelled; rejection as Cancelled + rejection_reason (`:153`, `:157`) | Direct enum decoding would fail or lose meaning; preserve history and distinguish server rejection/cancellation. |
| Sample Sedan/SUV/MPV; approved reference labels include Van/Pickup/Hatchback | Old vehicle categories Sedan/SUV/Van/Pickup/Truck/bus (`:163`) | MPV absent from old list; Truck/bus outside current reference labels. Do not invent categories or silently relabel records. |
| Eight friendly SOS categories/local save states | Old emergency type Collision/Manual Distress/Geofence Breach; states triggered/Under Review/Resolve (`:166`) | Explicit incident-type/state semantics and user-safe mapping required. |
| Required valid email/phone/active customer profile | Historical USERS email nullable, auth_user_id nullable, legacy/staff/walk-in profiles | Existing rows may be unreadable to current mapper; no automatic merging, reactivation or data repair authorized. |
| Strict zone-free Manila created_at, zoned updated_at | Historical USERS column conventions; full triggers not supplied | Different actual types/offset formats cause generic profile failure. Exact representation must be supplied. |
| MOCK-* IDs, make/model fleet key, Auth-owner customerId | Historical UUID/FK assumptions | Business user UUID versus Auth UUID versus fleet UUID must be mapped explicitly. |
| Optional reference_id mapper | No reference in current SELECT/proposal; latest columns unknown | Backend may issue refs the normal SELECT never requests; missing values currently display Not assigned. |
| Device whole-peso/day snapshot and recomputation | Old server ceiling-day pricing/Manila schedule semantics | Currency/unit/precision/timezone/minimum/fees/quote-version differences cannot be handled by local persistence validation unchanged. |
| No remote storage/subscriptions | Old audit `:192` says no buckets; `:183` lists BOOKINGS/EMERGENCY_ALERTS/TELEMETRY_LOGS/VEHICLE publications, not messages/notifications | Current deployments may differ; SDK presence does not prove bucket/publication/policy readiness. |

## 10. Local-to-backend transition assessment

| Boundary | Reuse potential | Missing work / authority / isolation requirement |
| --- | --- | --- |
| Auth/profile repositories | Existing async interfaces and routing are reusable | Verify contracts before enabling; avoid hidden local-profile fallback and replacement identities. |
| BookingStore / BookingPersistence | UI/listenable/clock concepts and local persistence useful as prototype/cache seams | No remote booking repository abstraction; snapshot read/write cannot implement server command atomicity, pagination, conflicts and staff events. |
| Vehicle dashboard/route model | Existing presentation reusable after explicit mapping | Direct SampleVehicle/fixture coupling; stable fleet identity and async catalogue/load/error states absent. |
| ReceiptFiles / ReceiptPicker | Native selection/private drafts/validation can remain local | Private file interface lacks remote acknowledgment/object ownership/status; remote upload/submission/retrieval contracts required. |
| MessagingRepository | Async load/save seams exist | Concrete local Home construction and canUseLocal gate must be replaced intentionally; add owner/conversation, remote delivery/read semantics. |
| NotificationRepository | Local cache/read projection useful | void replaceLocal and client-generated milestones cannot be authoritative remote event/read-write API; add server acknowledgment/reconciliation. |
| EmergencyRepository | Async save seam exists | Controller is explicitly local-only and model has local identity/state; add server acknowledgment/association/privacy mapping, no automatic queued SOS on reconnect. |
| NavigationRepository | Only synchronous preview seam | Real search/routing, if later authorized, requires async service/error/privacy design; not part of deferred telemetry work. |
| References | Formatting/display/optional parsing reusable | Backend identifiers must be loaded, not allocated from local ledger or derived from counts. |

UI already has async booking save/receipt busy/error handling and profile/message/
notification loading/retry states. It does not uniformly assume instantaneous
success. However, awaited LOCAL success is currently enough to show “Mock booking
saved” or local receipt acceptance; remote acknowledgments, conflict refresh,
server validation, stale cache/quote and uncertain-response reconciliation do not
exist. Catalogue and navigation previews are synchronous; notification writes
lack a remote error acknowledgment. No feature automatically flushes mock records
to a server, and this must remain true during transition.

Keep only explicitly source/owner/project-scoped caches and chosen private drafts
needed for recovery under an agreed retention/encryption policy. Do not reinterpret
local bookings, client payment acceptance, synthetic receipts, message fixtures,
DEV events or reference bindings as authoritative records. Preserve their local
history without uploading it. Do not delete or migrate data during this audit.

Business UUID and Auth UUID are distinct. Current local booking customerId is the
profile controller's owner identity (Auth/local owner), not CustomerProfile.userId.
SOS can use a preview visit identity; messages lack owner UUIDs. All foreign-key
mapping, project boundaries, cache invalidation and sign-out/owner-switch handling
must be agreed explicitly before authenticated feature adapters are introduced.

## 11. Security findings and integration risks

No live vulnerability or RLS effectiveness was tested. Findings are separated into
current source observations and conditional future risks; no issue was modified.

| ID / priority | Current source evidence | Impact and required decision/evidence |
| --- | --- | --- |
| S1 / HIGH rollout blocker | `lib/app/app.dart:56` always creates local BookingStore/preferences. Home `:129` only sets localReferences false for backend owners; store `:362`, `:379`, `:524`, `:565` still create/save/submit locally. LocalBooking defaults isLocal true (`local_booking.dart:76`). | Backend login/profile success does not mean booking/payment integration. Auth UUID can own locally saved MOCK bookings; do not enable a booking rollout on auth approval alone. Missing remote composition and deliberate feature availability are actual source gaps, not live server defects. |
| S2 / HIGH mode-isolation risk | `booking_store.dart:60` filters visible records by owner, but `:343` overlap checks all stored owners. `startVisit:235` has no backend/local storage namespace separation. | A preexisting local owner's mock hold can block an authenticated owner's local schedule on the same device. This is local availability contamination, not proof of foreign booking/receipt disclosure. Never upload those holds as remediation. |
| S3 / MEDIUM identity contract | `home_screen.dart:132`, `:158`; `customer_profile.dart:93`; local codecs | Auth-owner, business-user and preview IDs differ. An unreviewed adapter could send the wrong FK or trust a caller field; latest FK/RLS contract required. Existing local receipt checks do recheck owner/visit and do not establish server authorization. |
| S4 / MEDIUM compatibility | `supabase_customer_profile_repository.dart:19`, `:121`, `:134` | reference_id is parsed but omitted from SELECT/proposed return; strict mixed timestamp semantics and required contacts can reject valid-but-differently-shaped server rows. Deployment facts unknown. |
| S5 / HIGH if treated as production | `rental_pricing.dart:8`; `booking_store.dart:69`, `:309`; local_booking transitions | Client pricing/time/overlap/approval-value models are prototype authority only. Server must recalculate, authorize and serialize; no actual client server-price/approval update was found. |
| S6 / MEDIUM storage review | auth observed SDK SharedPreferences `supabase_customer_auth_repository.dart:58`; local profile repo/preferences and receipt files | SDK token persistence and local contact/booking/receipt copies are not encrypted server-side access controls. Review device backups/secure storage/retention/session-loss policy; do not claim keys/PII encrypted. No new token serializer exists. |
| S7 / MEDIUM data-boundary risk | `booking_persistence.dart:99` validates MOCK IDs, local quotes and local defaults | Reusing local codec for backend UUID/price DTOs would fail or misclassify provenance. Add explicit boundary mapping only after contracts; no mock-to-staging migration. |
| S8 / conditional backend risk | Only USERS SELECT + registration RPC calls exist; historical grants/policies/function owners incomplete | Client filter and role checks do not prove RLS. Need authenticated A/B/staff/unauthenticated policy, function-execution and trigger evidence. Do not assert insecure deployed grants without the snapshot. |

Positive/negative inspection results:

- No service-role/secret-key literal or hardcoded credential detected in inspected
  application/native source searches. Ignored public-key config is excluded from
  Git; no credential values printed. Format gate rejects privileged role keys.
- Current database source has an explicit owner-filtered, explicit-field USERS
  SELECT and one RPC; no broad customer table dump or direct INSERT/UPDATE/UPSERT/
  DELETE database operation found. File deletions in receipt cleanup are local,
  not SQL. The RPC's server privileges remain UNVERIFIED.
- Backend profile/auth failure does not silently become a local authenticated
  profile. Messaging/SOS/notifications explicitly deny local operation for backend
  owners. Booking/payment's unconditional local composition is the distinct S1 gap.
- No ordinary customer API approves/verifies/picks up/returns rentals. Pure model
  transitions and opt-in fixtures do not confer staff permissions.
- Debug seed controller is gated by kDebugMode/canSeed/active visit
  (`lib/core/development/development_seed_controller.dart:85`); profile tools also
  reject backend identity (`customer_profile_screen.dart:182`). Debug login/demo
  routes are guarded. Actual release-device behavior was not tested.
- Receipt handling validates bytes and private names, bounds decode/read sizes and
  checks ownership; it does not authenticate payment, prevent OS-level local
  tampering, or supply private cloud access. No arbitrary remote receipt URL exists.
- Config validation does not allowlist a staging project or authenticate JWT
  signatures. Checked target matches expected staging, but no rollout decision may
  rely solely on the compile-time approval boolean or a syntactically public key.

## 12. Precise information required from main staging

Request an independently obtained, dated, sanitized snapshot of main staging
`aoeyobbowvqcqaspeskj`, including deployed revision and PostgreSQL version. Keep
project evidence distinct from the disposable environment. No credentials, JWTs,
customer contacts, receipt contents or unnecessary row data are needed. The
following is an information request, not SQL to execute during this task.

| Evidence required | Mobile features / decisions it resolves |
| --- | --- |
| Full relevant table/view DDL: exact schema/case/names, columns, SQL types/domain/array/precision/length/nullability, defaults/generated values, PK/FK and ON DELETE/UPDATE behavior | All DTOs; especially USERS business/Auth identity, stable fleet identity, booking/customer/vehicle/payment/receipt/history/message/notification/emergency associations. Historical names are leads only. |
| Unique/check/exclusion constraints and all supporting indexes, definitions/predicates/validity/operator classes; retention and referential rules | auth_user_id uniqueness, immutable refs, booking/request idempotency, schedule exclusion, unpaid/unverified limits, history/read/event dedup and query/pagination safety. |
| Exact enums/domain/check values, including spelling/case and deprecated values | Roles, fleet category/status, booking/payment/receipt-review states, notification/message/sender state, emergency type/status. Explicitly reconcile Expired/Rejected and historical rejection-as-Cancelled. |
| Complete deployed registration definitions for gfleet_customer_register and any objects actually named gfleet_register_customer/gfleet_register_mobile_customer | Establish exact object kind (normal RPC vs trigger function), schema/overloads/arguments/order/types/defaults/return fields, PostgREST array semantics, idempotency, contact limits/normalization, role and timestamp handling. Do not assume aliases. |
| Full bodies/signatures/returns/error contracts for the historically named booking RPCs and every actually available price/hold/payment/receipt/status operation | Determine what already exists before declaring server implementation absent. Verify first-valid transaction, hold creation/configuration, atomic expiry/submission, shared walk-in behavior and staff transitions. If no suitable operation is supplied, mark BACKEND CONTRACT REQUIRED. |
| All relevant function owners, EXECUTE grants/ACLs including inherited/PUBLIC privileges, SECURITY DEFINER/INVOKER, fixed search_path, trusted schema references, effective table/row-lock privileges and RLS bypass/FORCE status | Registration proposal safety, customer/staff privilege separation, helper private.gfleet_core_role and indirect RPC/view access. SELECT FOR SHARE requires effective row-lock privilege/ownership, not only SELECT. |
| All auth.users/signup/profile and application triggers: table/event/timing/enabled state, trigger function bodies/owners, dependencies/default role/time/contact effects | Prevent duplicate profile creation, staff/admin role changes, nullable-contact conflicts and timestamp convention disagreement. Establish whether a historical registration name is attached as a trigger. |
| All relevant table/view grants and RLS policies, roles, USING/WITH CHECK, policy combination/role membership, RLS enabled/FORCE flags and view security behavior | Owner-only profile/bookings/receipts/messages/notifications/SOS; safe catalogue projection; no caller-controlled ownership/role/price/state. Include authenticated anonymous users, unauthenticated anon role, customer A/B and staff/admin. |
| Exact authenticated identity mapping and private.gfleet_core_role implementation/callers | Determine Auth UUID → USERS business UUID → record FK and active/role rules. Local owner IDs must not be guessed into business FKs. |
| Timestamp types, timezone/output examples without PII, clock source and server scheduling configuration | Strict profile created_at/updated_at decoding, Manila rental semantics vs UTC instants, authoritative hold duration/expiry, event order, DST/device-time/display behavior. |
| Availability/price rules and transaction implementation: active lock states, interval boundaries, minimum duration, units/currency/precision/fees, quote validity/version, disabled/maintenance eligibility, hold configuration, transaction locking/isolation, scheduled expiry jobs, idempotency payload validation and rate limits | Preserve agreed configurable 60-minute schedule hold, first valid DB transaction wins, backend prices and identical mobile/walk-in constraints; resolve old 24-hour/Approved-Active-only assumptions. |
| Safe catalogue view/RPC/projection, exposed field list, customer grants/RLS, pagination/filtering/image policy | Avoid widening broad VEHICLE/telemetry permissions. Determine actual fleet IDs/category mapping/public imagery/rate representation. |
| Approved customer payment-instruction source/contract and administrative change controls | Replace demonstration text without inventing payable accounts. Establish version/validity and safe returned fields; no gateway required. |
| Actual private Storage buckets, privacy flags, allowed MIME/size limits, storage object access policies/grants/path ownership, upload intent/acceptance, signed URL lifetime, immutability/cleanup/retention | Private receipt upload/retrieval and owner/staff access. Old “no buckets” note is historical, not today's deployment finding. |
| Actual payment/receipt schema and staff-verification operations, audit/public reasons and permissions | Submission before server deadline, immutable receipt/payment identity/reference, verification/rejection versus booking approval, expired-payment assistance. No assumed payment table/RPC name. |
| Actual message conversation membership, sender/recipient identity fields, send/read contracts, pagination/retention/delivery semantics | Replace sender enum/rental-shop local IDs; authorize real staff/customer communication and safely handle reconnect/duplicates. |
| Notification event generation/read contract, event identity and ownership, dedup/backfill/retention | Replace local projections without duplicating read/unread events on sync/restart. Determine whether polling, Realtime or push exists/needed. |
| Current Realtime publication membership, replica identity/filter behavior, channel policies/authorization and reconnect guarantees | Booking/lifecycle, messages, notifications and SOS updates. Verify historical BOOKINGS/VEHICLE/EMERGENCY_ALERTS/TELEMETRY_LOGS entries against actual table names; do not assume membership from SDK packages. |
| Emergency report type/status and authenticated submit/status/read permissions; optional booking/vehicle links, phone-fix privacy/consent/retention | Map friendly incident types; distinguish phone coordinates from vehicle tracker data; define actual acknowledgment/staff delivery. No Tracksolid implementation requested. |
| Current anonymous sign-in, new-user signup, identity-linking, email confirmation, CAPTCHA enforcement, rate-limit and session/refresh/revocation settings, auth deployment status | Determine whether current no-CAPTCHA anonymous client is compatible. Do not enable settings or add recovery/CAPTCHA under this audit. Old settings are not current evidence. |
| Migration/deployment history, API-schema exposure, function cache/version/feature status, known staged test results and compatibility of existing staff/walk-in paths | Separate backend implementation absent from deployment unknown or old docs; ensure independent snapshot represents main staging and not disposable DB. |

Require separately authorized runtime security evidence later: current customer
A/B ownership, unauthenticated denial, role escalation, staff transitions, private
receipt access, concurrency/idempotency/expiry races, reconnect and rollback.
Static definitions/mocked tests alone cannot establish actual Auth/RLS enforcement.

## 13. Integration readiness matrix

P0 = evidence/security/configuration gate; P1 = core customer booking integration;
P2 = communication/ancillary integration after core identity/ownership contracts.
“Backend unknown” means request current snapshot, not missing implementation.

| Feature | Local implementation | Existing backend connector | Missing mobile connector | Required backend contract | Dependency / integration blocker | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| SDK/configuration | Implemented approval guard, unconfigured local selection | IMPLEMENTED conditional SDK composition | No feature readiness manifest/probe | Public project/settings/rollout evidence | Values exist; approval intentionally false; key/connectivity/deployment UNVERIFIED, not merely missing config | P0 |
| Anonymous auth | Mock/unconfigured paths | IMPLEMENTED sign-in/restore/refresh/listener/logout | No new adapter required for prepared flow; live compatibility/security tests absent | Anonymous provider/session/abuse/CAPTCHA policy | Actual settings and signed sessions UNVERIFIED | P0 |
| Customer registration/profile | Persistent local owner/profile | IMPLEMENTED USERS owner SELECT + exact RPC | Update capability absent if later required | Exact function/DDL/RLS/identity/time/reference | Deployment and strict mapper compatibility UNVERIFIED | P0 |
| Session restoration/isolation | SDK/history and local profile restore | IMPLEMENTED Auth/profile mechanisms | Cross-feature backend cache/source partitioning incomplete | Session/owner/business-FK/retention/revocation | S1/S2 local booking contamination; native/live refresh not verified | P0 |
| Vehicle catalogue | Four fixture vehicles, no fleet UUID | None | MISSING safe catalogue repository/DTO/loading | BACKEND CONTRACT REQUIRED; historical VEHICLE existence not sufficient | Secure projection/grants and stable IDs/categories/rates unknown | P1 |
| Availability/pricing | LOCAL ONLY device schedule/price calculation | None | MISSING remote quote/availability | BACKEND CONTRACT REQUIRED; old RPC compatibility unknown | Stable fleet/owner identity; authoritative price and lock semantics | P1 |
| Timed reservation/history | LOCAL ONLY persistent holds/queue/expiry | None | MISSING reservation command/query adapter | BACKEND CONTRACT REQUIRED; inspect historical RPCs first | Server clock/atomic first transaction/idempotency/owner cap/walk-ins | P1 |
| Payment instructions | Demonstration map | None | MISSING approved instructions source | BACKEND CONTRACT REQUIRED | Approved source/version and customer-safe data | P1 |
| Private receipt/submission | LOCAL ONLY gallery/private draft/Submitted state | None; SDK Storage package only | MISSING upload/accept/retrieve/status adapters | BACKEND CONTRACT REQUIRED; bucket/payment deployment unknown | Secure storage/ownership, atomic hold deadline, idempotency | P1 |
| Rental lifecycle | LOCAL ONLY state model, details/countdown and DEV simulation | None | MISSING server state/history/refresh mapping | BACKEND CONTRACT REQUIRED; historical staff RPCs not wired | Exact enum/event/staff/public-reason contract | P1 |
| Universal references | LOCAL ONLY allocation, optional fields/display | PARTIAL profile optional parser | MISSING authoritative entity-field synchronization | BACKEND CONTRACT REQUIRED; column existence unknown | Stable UUIDs and reference definitions early; SELECT omission | P0 contract / P1 mapping |
| Messaging | LOCAL ONLY visit-memory load/save/retry | None | MISSING remote conversation/list/send/read | BACKEND CONTRACT REQUIRED | Conversation/sender/recipient ownership, delivery/reconnect; publication unknown | P2 |
| Notifications | LOCAL ONLY preferences events/read/dedup | None | MISSING server list/read/event sync | BACKEND CONTRACT REQUIRED | Authoritative event IDs and read policies, publication unknown | P2 |
| SOS | LOCAL ONLY saved incident/optional phone fix | None | MISSING authorized submit/read/status | BACKEND CONTRACT REQUIRED | Actor/booking/vehicle mapping, incident/privacy/delivery semantics | P2 |
| Maps/phone GPS | OSM/native services; DEV routes | No Supabase dependency required | Real geocoding/routing absent; separate future scope | No database contract for basic phone map; any future routing agreement separate | Native permissions/network behavior NOT VERIFIED | Independent / P2 if authorized |
| Vehicle telemetry | Domain models/DEV examples only | None | MISSING live telemetry connector, intentionally deferred | Backend information only; no Tracksolid work authorized | Vehicle authorization/provider secrets/freshness unverified | Deferred |

Missing Flutter connectors are established by source inspection. Current missing
backend implementations cannot be determined without the independently supplied
snapshot. Historical RPC/schema references, RLS summaries and buckets/publications
must not be promoted to current implementation or deployment facts.

## 14. Dependency-ordered roadmap — documentary gates only

No roadmap step is authorized for execution here. First obtain the latest
main-staging information in §12; compare it before proposing actual code/schema
changes. No new RPC/column names, patches or migration implementation are proposed.
Retain the requested sequence with one dependency clarification: agree stable
UUID/reference/timestamp/enum contracts upfront, then perform cross-feature SGT
synchronization in step10. Catalogue/booking identities cannot wait until step10.

1. **Configuration/SDK readiness:** compare main-staging snapshot, security/grants,
   config/SDK exposure and exact source contracts. Approval stays false until
   separately authorized rollout and live verification.
2. **Anonymous authentication:** resolve provider/no-CAPTCHA/session/rate-limit
   compatibility and separately verify signed anonymous identities; preserve the
   existing SDK/history protections.
3. **Customer registration/profile:** reconcile exact RPC name/signature, USERS
   mapping, current function/trigger/RLS/definer semantics and response types.
4. **Session restoration:** verify real restore/refresh/owner-switch/loss across
   app/native lifecycles and determine source/project-scoped private cache policy.
   Restoration is already prerequisite behavior in step2, not deferred signup.
5. **Secure catalogue:** confirm customer-safe fleet source and stable IDs,
   category/reference/image/rate DTO semantics and access policies.
6. **Availability/pricing:** reconcile authoritative schedule/time/minimum/quote
   units/validity and shared walk-in rules before allowing reservation promises.
7. **Timed reservations:** verify existing server capacity for configurable
   60-minute holds, atomic first transaction, expired history/idempotency/limits;
   eliminate device-local mock availability contamination before feature rollout.
8. **Receipt/payment proof:** agree approved instruction source and private
   upload/atomic before-deadline acceptance/retrieval/status contracts; no gateway.
9. **Booking lifecycle:** reconcile exact server enums/events/history, staff-only
   verification/approval/pickup/return and safe customer status synchronization.
10. **Reference synchronization:** consume authoritative refs for all entity types
    using the contracts agreed early; retain UUID associations and no local fallback.
11. **Messaging:** resolve membership/sender/recipient/send/read/delivery/retention
    and permitted reconnect/Realtime behavior; no automatic mock import.
12. **Notifications:** resolve server events/read acknowledgment/dedup and chosen
    update transport, preserving owner isolation across reconnect/session changes.
13. **SOS:** resolve authorized report association, optional phone-fix privacy,
    incident/status/time/reference and actual acknowledgment; no tracker/proximity.
14. **Final integration/security:** separately authorize main-staging A/B/staff/
    unauthenticated, expiry/concurrency/idempotency/storage/rollback tests and
    physical Android verification; preserve walk-in/staff behavior and local data.

This order is a dependency inventory only. Await current database information;
do not start any implementation step after this audit.

## 15. Verification results

| Check | Result / limits |
| --- | --- |
| Branch/status/structure/instructions | Confirmed expected repository/branch and preserved initial untracked work; no applicable AGENTS.md. |
| Read-only source/docs/contract search | Completed, including exact registration names, .rpc/.from usage, SDK/config guards, Storage/Realtime absence and local source-mode boundaries. |
| Redacted configuration inspection | File exists, main-staging URL matches, apparent public anon JWT, approval false, ignored/untracked. Credentials never printed or modified. |
| `flutter analyze --no-pub` | Executed this audit: exit0, no issues, 91.8s. Static analysis does not initialize app/Supabase. Flutter emitted an available-version notice; no upgrade performed. |
| Current full automated test/build replay | NOT EXECUTED in this documentation-only audit. Latest Task024.2.5 evidence: 525 tests passed, analysis clean and debug APK successful. These are historical results, not a fresh audit test/build claim. |
| Package resolution/upgrades, app/device run, database/SDK initialization | NOT EXECUTED. No pub get, enabled-auth build/run, credential probe, SQL or live request. |
| Source/config preservation | Before/after digest and Git checks recorded at completion below; no application changes authorized. |
| Physical Android / live Auth/RLS/Storage/Realtime | NOT VERIFIED; no deployed functionality or connectivity claim. |

Only documentation is created. Analyzer caches/tool metadata are incidental to
the allowed static check; no application/receipt data was deleted or migrated.

## 16. Known limitations of this audit

The latest independent main-staging snapshot has not been supplied. Historical
owner reports include claims about RLS, functions, anonymous signup being disabled,
no Storage buckets and publication membership; all latest settings/deployment
remain UNVERIFIED. An older assertion that exact varchar lengths were unknown is
superseded by the unrestricted-varchar report, not a justification for new schema
changes. Mocked API tests and prior local workflows cannot prove actual signed
claims, function privilege/trigger behavior or cross-customer cloud access.

The inspected config is not an inspected installed binary. SDK format acceptance
is not cryptographic verification. Static source searches do not prove absence of
secrets in external accounts, unavailable branches/history or deployed systems.
No live request or native-device execution was used to fill those gaps.

## 17. Deliverables and preservation

Created only `TASK_024_3_1A_REPORT.md` and `TASK_024_3_1A_PROGRESS.md`. Existing
application files, dependencies, SQL proposals, earlier reports, configuration and
the three initially untracked Task024.2.5 files remain untouched. No connector,
auth change, CAPTCHA, email recovery, payment gateway, web change, Tracksolid,
proximity feature or mock-data upload was implemented.

## 18. Awaiting staging information

Next input is the independently obtained latest main-staging information listed
in §12, with secrets/customer data sanitized. Compare actual objects and settings
to this source contract inventory before proposing implementation changes. No
database access or further implementation is performed under this task.

## 19. Final task classification

**PASS — inspection completed and integration gaps documented.** All requested
source areas were available and inspected. Independent review confirmed the
registration contracts, timestamp/reference limitations and S1/S2 source-mode
findings; its minor source-reference corrections were applied.

Final preservation evidence: the same 162 source/test/configuration files have
an identical combined SHA-256 digest before and after audit. Tracked Git diff is
empty and diff --check exits0. Final status adds only the two audit documents to
the three initially untracked Task024.2.5 files. Approval remains false, config
remains ignored/untracked, and no credentials were printed or changed.

This PASS means the audit is complete, **not that backend integration is ready**.
Actual network connectivity and live Auth/database/RLS/Storage/Realtime behavior
remain NOT VERIFIED. No implementation change, SQL, connector, backend setting,
data migration/upload or Git history operation was performed. Stop at
Task024.3.1A and await latest main-staging information before proposing actual
implementation changes.

