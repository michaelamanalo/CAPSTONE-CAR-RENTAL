# CAPTCHA preparation — Batch06, not provider integration
Date: December 2, 2026. No CAPTCHA configured and no tokens generated.

## Verified source and supported API
Installed supabase_flutter2.18.3/gotrue2.27.3 exposes
signInAnonymously({Map<String,dynamic>? data,String? captchaToken}). In the local
SDK gotrue_client.dart lines240–251, captchaToken is sent as
`gotrue_meta_security.captcha_token`. Current mobile establish() invokes anonymous
sign-in without this argument. No auth/history behavior was changed for CAPTCHA.
A future genuine short-lived provider token can be passed using that named
parameter. Do not put role/identity proof in user metadata.

Supabase documents hCaptcha and Cloudflare Turnstile support:
[provider setup](https://supabase.com/docs/guides/auth/auth-captcha) and
[Dart anonymous sign-in](https://supabase.com/docs/reference/dart/auth-signinanonymously).
Those docs describe provider compatibility, not a tested Flutter mobile widget.

## Recommended Task024.2 investigation
Prefer provider-compatible Turnstile with managed/adaptive challenge UI for low
friction, evaluating hCaptcha as an alternative. Use an approved hosted HTTPS
challenge with a carefully restricted in-app WebView if supported by the chosen
provider's mobile guidance; verify domain/site-key configuration, accessibility,
origin/nonce-bound message bridge, navigation allowlist and lifecycle before
selecting a package. A provider secret belongs only in server/dashboard setup,
never Flutter assets/config. No dependency, hosted page or Cloud configuration
is introduced now. A visible challenge may still be required; do not promise
invisible verification for all customers. Native device attestation alone does
not substitute for a provider-compatible CAPTCHA token.

A future injectable token supplier should request a real challenge only before
new anonymous signup. Restored sessions, SDK refresh and existing-profile lookup
must not challenge users or issue a new identity. Keep one in-flight signup and
all ambiguous-signup/history safeguards. Cancellation/offline/expired challenge
must yield a recoverable honest UI without fake tokens or disabling server checks.
After definite signup rejection a new token may be needed; ambiguous response
must restore the possibly created identity instead of blindly signing up again.
Do not persist/log tokens, expose them in URLs or treat CAPTCHA as official-app
attestation, customer role authorization, contact verification or account recovery.

## Untested prerequisites
Owner reports CAPTCHA and anonymous sign-ins disabled. Keep approval=false.
Task024.2 needs separate authorization for provider/site/domain setup, backend
secrets, dashboard settings, disposable/staging abuse/expiry/retry/accessibility
and real-device challenge tests. No provider/service or live auth verification was
performed in Batch06. Existing local preview/demo stays available without CAPTCHA.
