# Task 024.2 — Remove CAPTCHA from G-FLEET Mobile

Status: Implemented; automated Flutter tests and analysis pass. `flutter pub get`
resolved dependencies but returned a Windows plugin symlink error.  
Date: December 3, 2026 (Asia/Manila)  
Branch: `FLUTTER-FRESH-START`  
Scope: `mobile/g_fleet_mobile/`

## Summary

Removed the mobile Turnstile challenge and its WebView integration. Customer
backend identity creation still calls Supabase Anonymous Authentication through
`signInAnonymously()` without requiring a CAPTCHA token. SDK session persistence,
restoration/refresh, customer identity history, profile synchronization, and
recovery safeguards remain in place.

Configuration requires explicit `SUPABASE_AUTH_APPROVED=true`, a valid HTTPS URL,
and a syntactically valid Supabase publishable key or legacy anon JWT. Publishable
keys must have the `sb_publishable_` prefix and a sufficiently long URL-safe
suffix. Legacy JWTs must declare the `anon` role. Privileged/secret key formats
are rejected. Staging remains disabled.

## Files created

- `TASK_024_2_REMOVAL_PROGRESS.md` — recovery checkpoint and verification state.
- `TASK_024_2_REMOVAL_REPORT.md` — this report.

## Files modified

- `README.md` — current authentication and removed-CAPTCHA behavior.
- `TASK_024_2_REPORT.md`, `TASK_024_2_PROGRESS.md` — marked historical and
  superseded by this removal.
- `docs/CAPTCHA_PREPARATION.md` — marked retired historical guidance.
- `docs/CUSTOMER_REGISTRATION_DESIGN.md` — updated the current documentation
  pointer.
- `docs/SUPABASE_BACKEND_HANDOFF.md`, `docs/SUPABASE_SECURITY_AUDIT.md` — removed
  claims that mobile Turnstile integration is active.
- `lib/app/app.dart` — removed challenge supplier setup and its dedicated
  navigator key; existing navigation epoch/session ownership remains.
- `lib/features/auth/customer_auth.dart` — removed CAPTCHA supplier and
  verification-cancelled/retry-safe statuses.
- `lib/features/auth/customer_auth_controller.dart` — retained retry reset only
  for definite server signup rejection; ambiguous attempts still require
  identity recovery and cannot create replacement accounts automatically.
- `lib/features/auth/data/supabase_customer_auth_repository.dart` — removed the
  CAPTCHA environment value and token requirement; added explicit public-key
  syntax validation; retained anonymous sign-in, restore, refresh, history,
  sanitized failures, and rejection handling.
- `lib/features/auth/presentation/customer_auth_notice.dart` — removed the
  CAPTCHA cancellation notice state.
- `pubspec.yaml`, `pubspec.lock` — removed WebView dependencies.
- `macos/Flutter/GeneratedPluginRegistrant.swift` — regenerated without the
  removed WebView plugin.
- `test/customer_auth_test.dart` — covers missing/invalid HTTPS URLs, unapproved
  config, public and legacy anon key acceptance, and privileged/malformed key
  rejection, plus existing restoration/recovery protections.
- `test/supabase_auth_repository_test.dart` — covers anonymous signup without a
  token, persisted-session restoration, refresh without duplicate signup,
  sanitized errors, network failures, and non-anonymous identity rejection.
- `test/supabase_customer_entry_test.dart` — removed challenge test injection;
  retains restored-user entry and profile synchronization/failure coverage.

## Files deleted

- `lib/features/auth/presentation/turnstile_challenge.dart`
- `test/turnstile_challenge_test.dart`

## Staging configuration and scope

`config/staging.local.json` was inspected but not modified. It already had no
Turnstile Site Key. `SUPABASE_URL` and `SUPABASE_PUBLIC_KEY` remain present;
`SUPABASE_AUTH_APPROVED` remains `false`. A SHA-256 fingerprint of those three
selected values was recorded twice during this task with the same result; the
config was not modified during this task. Their secret-bearing values are not
included in this report.

No React web files, database schemas, triggers, RLS policies, migrations,
staging settings, Supabase keys, deployment configuration, or service-role keys
were changed. No live Supabase authentication test was performed. SDK/network
tests use mocked HTTP responses and synthetic identities.

## Verification results

| Command | Result |
| --- | --- |
| `flutter pub get` | Dependency resolution removed four unneeded WebView packages and updated the lockfile. Command exited 1 because Windows reported that plugin builds require symlink support and Developer Mode. It did not complete successfully. |
| `dart format .` | Passed: 129 Dart files scanned; final run changed 0 files. |
| `flutter analyze` | Passed: no issues found. |
| Focused auth/repository/customer-entry tests | Passed: 19 tests. |
| `flutter test` | Passed: all 380 tests. |
| `git diff --check` | Passed: no whitespace errors. Git printed standard LF-to-CRLF conversion warnings. |

The full suite includes local authentication/controller recovery, SDK session
restoration and refresh, profile synchronization, and the existing registration,
booking, messaging, notification, navigation, GPS and UI regressions. The mock
SDK tests do not prove live Supabase configuration or account creation. Supabase
SDK currently serializes a null `captcha_token` field on anonymous signup; the
adapter supplies no token and the regression test verifies the field is null.
An initial test expected that SDK-owned null field to be omitted; after adjusting
the test to assert there is no token value, focused and final full suites passed.

## Remaining references and limitations

No requested Turnstile/token-supplier identifiers remain in active Flutter
source, tests, dependency manifests/lockfile, generated plugin registrations, or
staging configuration. The whole-project search finds matches in this report's
deleted-file inventory and in `TASK_024_2_REPORT.md`, `TASK_024_2_PROGRESS.md`,
and `docs/CAPTCHA_PREPARATION.md`. These are intentionally retained historical
records; the prior report/progress and preparation document are marked
superseded/retired. These matches do not represent active configuration or
runtime behavior.

The only unresolved verification issue is the Windows symlink restriction that
made `flutter pub get` return nonzero after dependency resolution. Enabling
Windows Developer Mode and rerunning `flutter pub get` is the remaining local
environment follow-up. No device, live Supabase, database, or production-auth
verification is claimed. Backend authentication remains disabled in staging.
