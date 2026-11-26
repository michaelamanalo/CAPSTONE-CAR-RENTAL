# Task 011 — Customer workflow redesign

Date: November 27, 2026 (Asia/Manila)
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/
Status: COMPLETE. Android verification pending.

## Customer journey

Landing → Continue opens the catalog and automatically starts a local preview
session. Customers can browse, choose a vehicle, enter dates and times, review
or edit, confirm locally, and open My Bookings without credentials. Landing
remains the branded entry and Android Back destination. Login, Registration
and Password Recovery are preserved behind the debug-only Development Login
entry and debug-only named routes.

Profile shows a local preview reference and explains that no authenticated
account is active. It retains My Bookings and provides in-person support
guidance. The reference comes from the Home visit counter, changes on each
visit, can repeat after app restart, and carries no permissions. The provider
user ID is null in this prototype. Debug Demo retains its existing identity
and Exit Demo behavior. Ending a Home visit clears local bookings.

## Single rental shop

Booking drafts now store the vehicle and dates/times without location fields.
The form shows a single shop for pickup and return. Rental Shop is a
configurable temporary name. Review, confirmation and Details explain that
customers visit in person for payment and vehicle handover, with no online
payment. My Bookings cards show the same shop. Confirmation retains the
summary, duplicate-safe MOCK reference, and View My Bookings action.

Future pickup, later return, rounded 24-hour pricing, Review/Edit, stored
quotes, stable IDs, reactive ordering, countdown and unavailable states remain.
The app records local mock examples without reserving vehicles or implying
staff approval.

## Important files

- Added lib/features/auth/customer_session.dart and
  lib/features/bookings/presentation/rental_shop.dart.
- Updated AppRouter, LandingScreen, HomeScreen and CustomerProfileScreen
  for debug route gating, credential-free entry and preview identity.
- Updated BookingDraft, BookingStore, BookingFormScreen, BookingSummary,
  BookingReviewScreen, BookingCard and BookingDetailsScreen for a single shop.
- Updated the auth UI, demo customer, booking form, review, store, list,
  Details and customer Profile test files.
- Added docs/TASK_011_REQUIREMENTS.md, docs/CUSTOMER_AUTH_DESIGN.md and
  TASK_011_PROGRESS.md. Updated README and linked the prior batch checkpoint.
  The pre-existing TASK_002_REPORT.md edit was preserved.

## Automated verification

The focused tests first reproduced the missing local-session and Rental Shop
UI. The first full run passed 128 tests. Four net tests were removed because
the guest-to-auth actions and queued callbacks they exercised were superseded.
Development auth layout, Back, visit isolation and demo cleanup coverage
remain. Scoped review found no blocking issues. Its refinements gated auth
routes and links consistently, centralized the shop name and added list coverage.

| Check | Final result |
| --- | --- |
| flutter pub get | Passed. Five newer versions outside existing constraints. |
| dart format lib test | Passed. 49 files, 0 changes in final run. |
| flutter analyze | Passed. No issues found. |
| flutter test --reporter expanded | Passed. All 128 tests. |
| git diff --check | Passed. Line-ending advisories only. |
| Independent scoped review | No blocking defects. Three refinements addressed. |

## Limits and backend dependencies

The owner reported successful Android testing of the prior booking, auth UI,
navigation and UI quality. Task 011 device and profile/release checks are
pending. Records and preview references live in memory only. Rates are sample
estimates and the countdown reflects the local schedule.

Confirm the shop's official name, address and hours, the required staff
verification procedure at the shop, and the lost-device/recovery policy.
See docs/CUSTOMER_AUTH_DESIGN.md for proposed provider IDs, session restoration,
ownership and RLS, staff separation, abuse prevention and rollout dependencies.

## Android manual checklist

1. Run flutter devices and flutter run -d <device-id> from mobile/g_fleet_mobile.
2. Tap Continue. Browse without credentials, check the preview reference and
   My Bookings shortcut, then verify filters, tabs, scroll position and Back.
3. Start a booking. Confirm the single shop and absence of location selectors.
   Check missing inputs, past pickup, return order and the estimate at and just
   beyond 24 hours.
4. Check Review/Edit retention, the estimate, mock disclaimer, shop visit and
   no-online-payment wording. Confirm repeatedly and verify one MOCK reference.
5. Open My Bookings, create a second mock and verify ordering. Open Details,
   check the stored quote and countdown, then verify Back preserves the list.
6. Back out of Home and re-enter. Check a fresh preview reference and empty list.
   Repeat through Development Login and Demo Customer. Verify Profile-only
   identity and that Exit Demo clears bookings and returns to Login.
7. Repeat in both themes, with enlarged text and a small viewport. In a
   profile/release build, check that Development Login and demo entry are absent
   and the Continue flow works. These device/build checks are pending.

Next step is Android verification and agreement on shop information and backend
contracts before enabling production customer identity. No backend, database,
staff/admin, web, GPS or payment changes occurred. No commits, pushes, merges
or branch switches occurred. Task 012 was not started.
