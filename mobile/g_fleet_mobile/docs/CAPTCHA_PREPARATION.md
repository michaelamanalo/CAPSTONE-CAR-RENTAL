# Retired CAPTCHA preparation — historical Task 024.2

> Superseded on December 3, 2026 by `TASK_024_2_REMOVAL_REPORT.md`. The Flutter
> CAPTCHA/WebView integration described below has been removed. This document is
> retained as historical Task 024.2 design context only; it is not an active
> setup guide. No provider keys or Supabase settings were created or changed.

Date: December 2, 2026 (Asia/Manila). Flutter integration is implemented;
Cloudflare/Supabase dashboard setup and physical-device compatibility testing
remain pending.

## Provider and SDK support

The installed supabase_flutter 2.18.3 / gotrue 2.27.3 SDK accepts
`captchaToken` on `signInAnonymously` and sends it as
`gotrue_meta_security.captcha_token`. Supabase supports Cloudflare Turnstile
([provider setup](https://supabase.com/docs/guides/auth/auth-captcha),
[Dart sign-in](https://supabase.com/docs/reference/dart/auth-signinanonymously)).

Cloudflare documents native use through a WebView. Its mobile guidance requires
JavaScript, DOM storage/cookies, access to `challenges.cloudflare.com`, and
consistent browser characteristics. It cautions that in-app browsers may behave
differently; see [Turnstile mobile implementation](https://developers.cloudflare.com/turnstile/get-started/mobile-implementation/)
and [supported browsers](https://developers.cloudflare.com/cloudflare-challenges/reference/supported-browsers/).
This provider guidance is not proof that G-FLEET works on the owner's device.

## Flutter integration

`webview_flutter` implements a short-lived, in-app challenge with JavaScript,
Android DOM storage, third-party cookies, the platform's unchanged User-Agent,
a two-minute attempt timer, four-minute total lifetime, cancellation, expiration,
retry and sanitized error handling. The top-level page is constrained to the
configured project origin; only the HTTPS Cloudflare challenge subframe is
allowed cross-origin. No token is logged, placed in a URL, or saved to storage.
The token is passed only into the SDK's new anonymous signup request.

The app asks for a token only on a fresh `establish()` call after restore finds
no identity. Restored sessions, token refresh, and existing-profile reads do not
invoke the supplier. Cancellation/failure occurs before the nonsecret ambiguous
signup marker is written; the customer can retry. A definite server rejection
can be retried with a newly completed challenge. Ambiguous network failure keeps
the existing no-duplicate-signup recovery safeguard.

`TURNSTILE_SITE_KEY` is a public build-time Dart define. The challenge origin is
derived from `SUPABASE_URL`; Cloudflare's widget must allow that exact staging
hostname. Backend authentication remains fail-closed unless
`SUPABASE_AUTH_APPROVED=true` and a nonempty site key are configured. The secret
must be entered directly into Supabase Auth CAPTCHA settings and must never be
passed to Flutter, checked into files, or sent in chat.

Example for an owner-configured staging widget (no secret is used in this
command):

```powershell
flutter run -d <android-device> `
  --dart-define-from-file=config/staging.local.json `
  --dart-define=TURNSTILE_SITE_KEY=<public-site-key>
```

The checked-in/default local build remains unconfigured; local preview and demo
do not require or invoke CAPTCHA.

## Owner setup still required

No Cloudflare/Supabase dashboard connector was available. No widget/site, keys,
or dashboard settings were created/read/changed. The account owner must create a
Turnstile widget, allow the staging Supabase hostname, copy only its public site
key into the local run environment, and enter the secret only in the
`gfleet-staging` Supabase dashboard. The latest owner-reported Batch 06 snapshot
had CAPTCHA and anonymous sign-ins disabled; current settings were not queried.

Widget tests cover expiry, cancellation, retry, SDK token payload, no token on
restore/refresh, and safe retry behavior. They use a simulated token supplier and
mock HTTP transport, not Cloudflare verification or actual Supabase Auth. Android
device execution remains untested because no Android device is connected to this
environment. Enable staging auth only after the backend owner's separate review
and deployment prerequisites are met.
