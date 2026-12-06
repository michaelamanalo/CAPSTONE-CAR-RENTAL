# Task 024.2 — CAPTCHA and staging authentication

> Historical report. The Flutter CAPTCHA/Turnstile integration described here
> was removed on December 3, 2026. See `TASK_024_2_REMOVAL_REPORT.md` for current
> authentication behavior and verification. No staging settings were changed.

**Status: PARTIALLY COMPLETE.** Flutter integration and local verification pass.
Creating Cloudflare keys, configuring the Supabase secret, and actual Android
challenge compatibility remain pending account/device access. Task 024.3 was not
performed.

Date: December 3, 2026 (Asia/Manila)  
Branch: `FLUTTER-FRESH-START`  
Scope: `mobile/g_fleet_mobile/`

## Implemented

- Added Cloudflare Turnstile WebView challenge UI using `webview_flutter`.
  The challenge supports cancellation, two-minute expiry/retry, a four-minute
  overall limit, sanitized load errors, and a short-lived callback token.
- Configured JavaScript, Android DOM storage (plugin default), third-party
  cookies, default browser User-Agent, Cloudflare challenge-frame access, and a
  top-level origin allowlist derived from the configured Supabase URL.
- Added an injectable CAPTCHA token supplier. It is called only when a new
  anonymous identity is established after restore finds no session. Restored
  sessions and SDK refreshes do not invoke CAPTCHA.
- Sends the token only through Supabase SDK `signInAnonymously(captchaToken: ...)`.
  Tokens are neither logged nor stored. Cancellation/failure happens before the
  ambiguous-signup marker; explicit retry obtains a new token. Ambiguous signup
  network failures retain the existing no-duplicate-signup safeguard.
- Requires both `SUPABASE_AUTH_APPROVED=true` and a public
  `TURNSTILE_SITE_KEY`; the default/local app remains fail-closed and usable.
  Flutter contains no CAPTCHA secret. The secret must be configured directly in
  Supabase Auth settings.
- Rotates the Navigator key on auth-owner changes. This preserves the existing
  route reset and customer-data isolation behavior while giving the challenge
  supplier the current Navigator.

## Registration snippet supplied during this task

The provided `auth.signUp(email, password)` snippet was **not** inserted. The
current approved customer flow is passwordless: the app creates/restores a
Supabase anonymous identity, then `RegistrationScreen` submits the entered name,
email and phone through `CustomerProfileController` to the existing
`gfleet_customer_register` RPC. The proposed SQL requires the signed anonymous
claim and derives `auth_user_id` from `auth.uid()`. A password-based `auth.signUp`
would create a non-anonymous identity, which the client rejects and the proposed
RPC rejects; the current form also has no password field. Adding it would change
the approved authentication model and would not test this RPC's linked-row flow.

After backend owner review/deployment and staging activation, the compatible
linked-row test is to complete the existing customer profile form in the app.
Then the backend owner verifies the returned auth UUID is linked to exactly one
customer row and checks the admin dashboard. That live test was not run.

## Files

The existing Task 024.2 implementation is recorded in the current branch HEAD.
This continuation's uncommitted code changes are:

- `lib/app/app.dart`: rotate Navigator key when the auth owner changes.
- `lib/features/auth/presentation/turnstile_challenge.dart`: resolve the current
  Navigator dynamically and correct the expiry callback block.
- `TASK_024_2_PROGRESS.md`: save final implementation and verification checkpoint.
- `TASK_024_2_REPORT.md`: this handoff.

The existing implementation in HEAD includes changes to
`pubspec.yaml` / `pubspec.lock`, auth configuration/repository/controller,
challenge presentation, tests, `README.md`, `docs/CAPTCHA_PREPARATION.md`,
`docs/SUPABASE_BACKEND_HANDOFF.md`, and `docs/SUPABASE_SECURITY_AUDIT.md`.
Earlier Task 024.1.1 SQL, registration validation, and report work was preserved.
`config/staging.local.json` was not read or changed. No database, staging,
production, web, or backend service was accessed.

At final inspection, HEAD was `4f3b5d7 task 24` (dated December 2). No commit
command was run by this continuation. No push, merge, or branch switch was
performed.

## Verification

| Check | Result |
| --- | --- |
| `flutter pub get` | Passed; constrained newer versions noted, not upgraded |
| `dart format lib test` | Passed; 131 files, 0 changed on final run |
| `flutter analyze` | Passed; no issues found |
| Focused auth/challenge/entry tests | Passed; 24 tests |
| Owner-change navigation regression group | Passed; 32 tests |
| `flutter test --reporter compact` | Passed; 385/385 tests |
| Android debug `assembleDebug` | Passed in 1m23s, using Android Studio JBR and `-Pkotlin.incremental=false -Pkotlin.compiler.execution.strategy=in-process` |
| `git diff --check` | Passed; only LF-to-CRLF warnings |
| `flutter devices` | Windows and Edge only; no Android device connected |

The first full regression run exposed five route-reset failures from reusing a
stable Navigator key on owner changes. The key now rotates with the app's existing
navigation epoch. All 32 focused route/auth regressions and the full 385-test
suite pass after the correction. The Android build emitted existing AGP/Kotlin
deprecation warnings and a `webview_flutter_android` manifest namespace warning;
the build succeeded and no Android build configuration was changed.

Automated challenge tests use fake token suppliers and mocked HTTP. They verify
token forwarding, no challenge on restore/refresh, cancellation, expiry/retry,
token replacement after a definite rejection, and no token persistence. They do
not simulate Cloudflare verification, prove signed claims, or contact Supabase.

## Pending external work and limitations

- No Cloudflare/Supabase dashboard tool or account access was available. No site,
  key pair, Supabase CAPTCHA secret, or provider setting was created or changed.
- No physical Android phone was connected. Embedded WebView compatibility,
  interactive challenges, provider expiry, and real network behavior remain
  unverified. Cloudflare's mobile documentation supports a WebView approach but
  warns embedded browsers can behave differently:
  [Turnstile mobile implementation](https://developers.cloudflare.com/turnstile/get-started/mobile-implementation/),
  [supported browsers](https://developers.cloudflare.com/cloudflare-challenges/reference/supported-browsers/).
- The last owner-reported Batch 06 settings had CAPTCHA and anonymous sign-in
  disabled; current staging settings were not queried. The default build remains
  unapproved/local. No actual Supabase Auth or SQL runtime test was performed.
- This task does not claim CAPTCHA site creation or Task 024.3 completion.

## Owner setup and Android checklist

1. Create a Turnstile widget in the owner's Cloudflare account. Use the exact
   staging Supabase project hostname as an allowed hostname. Copy the public site
   key for local build configuration. Keep the secret only in the
   `gfleet-staging` Supabase Auth CAPTCHA settings; do not put it in Flutter,
   Dart defines, Git, or chat.
2. Have the backend owner finish SQL security/runtime review and deploy the
   approved registration function to `gfleet-staging`. Only then enable the
   Turnstile provider and anonymous sign-in and authorize the staging build.
3. Connect the Android 12 phone and confirm it appears in `flutter devices`.
   Supply the local ignored staging config, owner-approved auth flag, and public
   site key to the debug build. Do not change the checked-in configuration:

   ```powershell
   cd mobile/g_fleet_mobile
   flutter run -d <android-device> `
     --dart-define-from-file=config/staging.local.json `
     --dart-define=SUPABASE_AUTH_APPROVED=true `
     --dart-define=TURNSTILE_SITE_KEY=<public-site-key>
   ```

4. On a clean app identity, verify the challenge appears before anonymous signup.
   Complete it and finish the existing name/email/phone profile form. Confirm a
   customer row is linked to that anonymous Auth UUID; verify customer role and
   expected profile in the admin dashboard. Do not use real customer contact
   details for this test.
5. Restart the app with a restorable session: it must restore without CAPTCHA.
   Test challenge cancel, expiry, retry with a fresh token, offline failure, and
   rotation/background/resume. Confirm cancellation creates no account and an
   ambiguous network failure never silently creates a replacement identity.
6. Confirm the provider secret is absent from the app bundle, logs, local config,
   screenshots, and repository. The secret stays in Supabase.

Task 024.3's backend owner review/deployment, provider activation, phone
registration and actual `USERS`/admin verification remain prerequisites and are
not claimed complete here.
