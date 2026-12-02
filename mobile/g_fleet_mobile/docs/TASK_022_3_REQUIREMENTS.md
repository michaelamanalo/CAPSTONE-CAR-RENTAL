# Task 022.3 — Passwordless Customer Registration

Project: G-FLEET
Branch: FLUTTER-FRESH-START
Scope: mobile/g_fleet_mobile/ only

## Objective

Implement a simple one-time customer registration process without email/password authentication.

Reuse the existing anonymous authentication architecture from Task014 and prepare compatibility with the existing Supabase public.USERS table.

The current task must remain independent of live Supabase access.

## 1. Initial Inspection

- Read repository instructions and verify the required branch.
- Preserve all existing uncommitted work.
- Review Task014 authentication architecture, customer identity lifecycle, Profile and latest UI changes.
- Inspect the existing Supabase configuration and backend handoff documents.
- Run baseline analysis and tests.
- Do not assume the previous 300-test baseline if newer tasks have been implemented.

## 2. Registration Screen

Create a clean, minimal customer registration screen following the existing SGT Car Rentals automotive theme.

Required fields:

- Full name.
- Email address.
- Phone number.

Include one prominent Continue button.

Do not include:

- Username.
- Password.
- Confirm password.
- Role selection.
- Mandatory OTP verification during this task.

Preserve navy, white and red branding, rounded components, responsive layouts and light/dark theme support.

## 3. Input Validation

Implement meaningful validation:

- Full name must not be empty.
- Email must have a valid basic format.
- Phone number must support valid Philippine mobile number formatting, including 09 and +63 formats.
- Normalize phone numbers consistently.
- Trim unnecessary surrounding whitespace.
- Prevent repeated submissions.
- Preserve input when validation or submission fails.
- Display clear customer-friendly error messages.

Do not claim that formatting validation verifies ownership of an email address or phone number.

## 4. Customer Entry Flow

The intended production flow is:

First application launch → automatic Supabase anonymous authentication → check existing customer profile → registration if no profile exists → customer dashboard.

Returning customers:

Restore authenticated session → retrieve existing completed profile → customer dashboard.

Requirements:

- Registration must not appear repeatedly for an existing completed customer profile.
- Do not create a new identity on every launch.
- Preserve the existing anonymous identity recovery protections.
- Do not bypass registration through Android Back or alternate routes.
- Prevent duplicate Home or Registration routes.
- Preserve existing debug demo access.
- Keep local preview and production authentication clearly separated.

## 5. Customer Profile Architecture

Create or extend a customer profile domain model and repository contract.

Support the existing public.USERS schema:

- user_id: business user UUID.
- name: full name.
- email: email address.
- phone_number: normalized phone number.
- role: customer.
- created_at: registration timestamp.
- is_active: active account indicator.
- updated_at: update timestamp.
- auth_user_id: Supabase authentication UUID.

Keep user_id and auth_user_id distinct.

Implement local/mock profile storage for frontend development and testing.

Any locally persisted profile must be isolated by its corresponding local identity. Do not expose another customer's information after identity changes.

Do not persist authentication tokens using a new custom storage mechanism.

## 6. Automatic Customer Role

All customer registrations through the mobile app are intended to receive the customer role.

The customer must not be able to select or modify their role.

For the local prototype, use a clearly identified local customer role.

For production, the role must be assigned and enforced by a secure backend operation.

Never trust a client-supplied role or customer ID as authorization.

Do not modify staff or administrator authentication.

## 7. Existing Profile Screen

Update the existing Profile screen to display:

- Full name.
- Email address.
- Phone number.
- Customer reference or ID.
- Existing My Bookings shortcut.
- Existing support information.

Preserve development-only controls, fixture behavior and demo identity handling.

Do not implement editable production account details or account recovery during this task.

Do not display authentication tokens.

## 8. Supabase Integration Preparation

Reuse the existing Supabase SDK and authentication controller.

Prepare an injectable customer profile repository contract that can later support:

- Retrieve the profile associated with the authenticated identity.
- Create the customer profile securely.
- Restore an existing profile.
- Detect incomplete or unavailable registration.
- Handle duplicate registration requests.

Do not invent a production RPC function name or assume database permissions.

Do not insert real records into public.USERS.

Do not enable anonymous authentication or modify RLS policies.

Document the required future backend contract, including:

- Server-derived auth.uid().
- Server-assigned customer role.
- Server-generated timestamps.
- Unique auth_user_id.
- Idempotent profile creation.
- Customer ownership and access restrictions.
- Existing staff/admin account compatibility.
- Contact information verification limitations.

No additional database table is currently proposed.

## 9. Security and Privacy

- Treat email addresses and phone numbers as personal information.
- Do not log customer contact details unnecessarily.
- Do not expose customer information across identities.
- Do not derive identity from IMEI or permanent hardware identifiers.
- Preserve existing session isolation.
- Clearly document that unverified contact information cannot automatically recover a lost anonymous account.
- Prepare for future optional verified email/phone recovery without implementing it now.

## 10. Preserve Existing Features

Preserve:

- Current automotive UI and rounded presentation.
- Top Profile and Notification controls.
- Home, Bookings, Messages, Map and SOS bottom navigation.
- Vehicle catalog and booking workflow.
- Messaging and notifications.
- Emergency assistance.
- Navigation and GPS behavior.
- Offline handling.
- Development fixtures.
- Existing authentication recovery protections.

Do not introduce unrelated visual changes.

## 11. Testing

Add meaningful tests for:

- First-time registration.
- Required field validation.
- Email validation.
- Philippine phone number normalization.
- Duplicate submission prevention.
- Automatic local customer role.
- Successful local profile creation.
- Returning customer profile restoration.
- Profile information display.
- Identity isolation.
- Registration failure and retry.
- Back navigation and route guards.
- Debug demo compatibility.
- Small screens, keyboard and enlarged text.
- Existing application regressions.

Use fake repositories for testing.

No automated test may create accounts or records in live Supabase.

Run:

flutter pub get
dart format lib test
flutter analyze
flutter test
git diff --check

Verify Android debug compilation where practical.

## 12. Documentation and Reporting

Create:

- TASK_022_3_PROGRESS.md
- TASK_022_3_REPORT.md
- docs/CUSTOMER_REGISTRATION_DESIGN.md

Update the existing customer authentication design and backend handoff documents where necessary.

Report actual implementation and verification results, important files, pending database requirements and Android manual testing steps.

Maintain progress checkpoints for interruption recovery.

## Restrictions

- No live Supabase connection.
- No database changes or SQL execution.
- No actual anonymous account creation.
- No real customer record insertion.
- No web/backend modifications.
- No changes to staff/admin authentication.
- No unnecessary dependencies.
- No unrelated features.
- No commits, pushes, merges or branch switches.

Complete Task022.3 only.