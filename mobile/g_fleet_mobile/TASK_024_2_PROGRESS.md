# Task 024.2 progress

> Superseded on December 3, 2026. The former Flutter CAPTCHA integration was
> removed; see `TASK_024_2_REMOVAL_REPORT.md` for the current checkpoint.

Status: Flutter implementation and local verification complete; Cloudflare site,
Supabase CAPTCHA configuration and physical-device validation pending.

Date: December 3, 2026 (Asia/Manila). Branch: FLUTTER-FRESH-START.
Scope: mobile/g_fleet_mobile/ only. Existing repository changes were preserved.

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

## Implementation milestone

Implemented an injectable Turnstile WebView token supplier, fail-closed public
configuration, challenge cancellation/expiry/retry UI and token forwarding for
fresh anonymous signup. Restore and refresh bypass the supplier. Cancellation is
retry-safe and does not write the ambiguous-attempt marker; server-rejected tokens
are fetched again on explicit retry. The Turnstile secret is never read by
Flutter. Restored owner changes still reset pushed routes by rotating the
Navigator key.

## Verification checkpoint

- TDD focused auth/challenge/entry tests: 24 passed.
- Owner-change navigation regressions: 32 passed after rotating Navigator key.
- Final `flutter pub get`: passed; 17 constrained newer package versions were
  reported, none upgraded.
- `dart format lib test`: 131 files, final run 0 changed.
- `flutter analyze`: no issues found.
- `flutter test --reporter compact`: 385/385 passed after the owner-change fix.
- First full-suite run: 375 passed, 5 route-reset tests failed after
  the initial stable Navigator key retained pushed routes across owner changes.
  Code was corrected by rotating the Navigator key; the focused 32-test
  regression group and full suite now pass.
- Android `assembleDebug` passed (1m23s) using process-only Android Studio JBR
  and the documented non-incremental/in-process Kotlin workaround.
- `git diff --check` passed; LF/CRLF conversion warnings only.
- Final pub get, format, analyze and diff checks passed.
- No Android device is connected; no provider challenge or live Auth request was
  run. No provider/dashboard resources were accessed.

## External prerequisites / resume

The account owner must create a Turnstile widget, configure the public site key
and allowed staging challenge hostname, and enter the secret only in the
`gfleet-staging` Supabase Auth CAPTCHA settings. Never send the secret. Then
test the challenge on the connected Android phone with approved staging auth.
Task024.3 remains pending backend owner review/deploy and the owner's real
customer registration/database/admin-dashboard checks.
