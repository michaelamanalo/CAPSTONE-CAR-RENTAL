# Task 024.2 progress

Date: December 2, 2026 (Asia/Manila). Branch: FLUTTER-FRESH-START.
Scope: mobile/g_fleet_mobile/ only. Existing Task 024.1.1 uncommitted work is
preserved.

## Verified starting point

- Turnstile preparation notes confirm the installed Supabase Dart SDK accepts
  `captchaToken` on anonymous sign-in and that restore/refresh is separate.
- The auth controller restores before establishing; ambiguous signup attempts
  are deliberately never repeated.
- Cloudflare's current mobile guidance documents a WebView approach and requires
  JavaScript, DOM storage, challenges.cloudflare.com access and stable browser
  characteristics. It cautions that embedded browsers can behave differently.
- `webview_flutter` current release is 4.14.1. No Android device is connected to
  this execution environment (`flutter devices`: Windows and Edge only).
- No Cloudflare or Supabase dashboard integration is available. No Turnstile
  site/keys have been created and no Supabase settings were accessed.

## Work in progress

Implement an injectable Turnstile token supplier and challenge view, fail closed
when public configuration is absent, request a token only for a fresh anonymous
signup, and retain the existing restore/refresh and ambiguous-attempt safeguards.
The Turnstile secret remains a Supabase dashboard-only value and is never read by
Flutter.

## Verification checkpoint

- Baseline branch/status inspected; no files modified by this task yet.
- Focused/full tests, analyzer, formatting, Android build and device challenge
  checks have not yet been run for Task 024.2.

## External prerequisites / resume

The account owner must create a Turnstile widget, configure the site key and
allowed staging challenge hostname, and enter the secret only in the
`gfleet-staging` Supabase Auth CAPTCHA settings. Provide the site key (public)
and confirm the staging challenge hostname to enable a real challenge build.
Never send the secret. To resume, continue the implementation, run the requested
Flutter and Android checks, and report WebView/provider and live staging tests
only when actually performed. Task 024.3 requires backend owner review/deploy and
must not be claimed complete by this task.
