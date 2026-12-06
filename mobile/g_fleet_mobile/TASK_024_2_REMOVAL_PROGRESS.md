# Task 024.2 CAPTCHA removal — progress

Date: December 3, 2026 (Asia/Manila)  
Branch: `FLUTTER-FRESH-START`  
Scope: `mobile/g_fleet_mobile/`

## Checkpoint

- Removed the Flutter Turnstile challenge, supplier interfaces, token requirement,
  cancellation status, and CAPTCHA-only navigation-key wiring.
- Anonymous sign-in still uses `signInAnonymously()`; SDK restore/refresh, local
  identity history, rejection recovery and ambiguous-signup lockout remain.
- Configuration no longer reads a CAPTCHA key. HTTPS URL, public-key role/type
  and `SUPABASE_AUTH_APPROVED` are still required.
- Removed WebView dependencies and challenge tests; updated auth tests and active
  setup/security documentation. Historical Task 024.2 documents are marked
  superseded.
- `config/staging.local.json` was not edited. At inspection it had the same
  Supabase URL/public key fields, approval `false`, and no Turnstile field.
- No database, React web or deployment changes.

## Verification status

| Check | Latest actual result |
| --- | --- |
| `flutter pub get` | Dependency resolution removed four WebView packages and updated the lockfile; exit 1 because Windows plugin symlink support/Developer Mode is unavailable. |
| `dart format .` | Passed; final run scanned 129 files and changed 0. |
| `flutter analyze` | Passed; no issues found. |
| Focused auth/repository/customer-entry suite | Passed; 19 tests. |
| `flutter test` | Passed; all 380 tests. |
| `git diff --check` | Passed; only standard line-ending warnings. |

The staging config's selected-value fingerprint, recorded twice during this
task, is `72836C8A511ACE46DC602F71FEBB62AF24BA8F50AE4F377F23574AB1AC2C4490`.
The config was not edited; approval is false and the Turnstile field is absent.

## Resume instructions

No implementation or test work remains. To clear the sole environment limitation,
enable Windows Developer Mode, run `flutter pub get` again in this directory, and
verify it exits successfully. No auth/config or database changes are needed.
