# Task 024.3.2A — Debug-only logout correction

Date: 2026-12-08 (Asia/Manila). Mobile Flutter only.

## Initial state and verified issue

Branch `FLUTTER-FRESH-START`; no modified tracked files at entry. Five existing
untracked files were preserved: Task024.2.5 report/progress/integration test and
Task024.3.1A report/progress. No AGENTS.md found in repository or inspected
ancestors. Latest prior full-suite checkpoint was 525 passing tests; that is
historical baseline evidence, not a new pre-change full run.

Reviewed the readiness audit, profile screen, auth controller, local/mock and
Supabase repositories, profile synchronization/entry guards, and existing auth/
session/navigation tests. The original profile condition was:

```dart
verifiedId != null || (kDebugMode && customer == null)
```

Thus a verified backend identity could see logout in release/profile builds.
The callback called `auth.signOut()` directly, without confirmation or a customer
build-mode guard. In default unconfigured local mode the auth identity is null,
so existing signOut returned success without invalidating profile presentation.
These source findings match the earlier audit and are addressed here.

## Changes and files

Modified:

- `lib/features/auth/customer_auth_controller.dart`: customer-specific debug
  eligibility and `signOutFromCustomer(expectedIdentityEpoch: ...)`, with pending
  and stale-owner checks. Existing internal signOut body remains unchanged.
- `lib/features/profile/presentation/customer_profile_screen.dart`: excludes the
  customer logout control unless kDebugMode and non-demo.

Created:

- `lib/features/profile/presentation/debug_customer_logout_button.dart`:
  guarded stateful confirmation/action, duplicate-callback protection and safe
  navigation/error handling.
- `test/customer_logout_test.dart`: confirmation/cancel/warning, controlled
  failure, stale owner, duplicate confirmation and unavailable backend context.
- `test/customer_logout_build_mode_test.dart`: compiled-mode checks, customer
  action guard for local/backend identities, retained internal invalidation and
  mode-dependent visibility/control behavior.
- `test/customer_logout_preservation_test.dart`: real app presentation cleanup,
  persisted two-owner bookings/receipts/counters, mocked restart/invalidation and
  demo restrictions.
- `TASK_024_3_2A_REPORT.md` and `TASK_024_3_2A_PROGRESS.md`.

No auth repository, SDK settings, registration contract, booking/receipt/reference
repository, prior report, dependency or environment credential was modified.
No live Supabase, SQL/database/backend function, web, CAPTCHA/password/OTP/recovery,
payment integration, Git write or unrelated feature work was performed.
`SUPABASE_AUTH_APPROVED=false` remains unchanged.

## Logout restrictions and confirmation

There are guards in profile inclusion, the control builder, callback entry,
post-confirmation validation and the customer controller action. kDebugMode is
required; profile/release cannot enable this action through a public mode-override
parameter because no such override exists.

Permitted debug contexts: a currently verified backend identity, a resolved local
mock identity, or default unconfigured local preview after configuration resolution.
Unverified backend recovery/error contexts and disposed controllers are rejected.
Demo keeps Exit Demo and never displays the customer logout control; development
tools retain their existing debug/backend/visit restrictions.

The dialog captures the owner epoch and validates it again after confirmation.
Changing owner while it is open cannot log out the new owner. Button work is
single-flight; dialog answers are idempotent so queued confirmation/cancel
callbacks cannot pop an extra route. Back/barrier dismissal and Cancel perform
no sign-out. Failure uses the controlled existing message and never exposes raw
provider text.

Backend confirmation text explicitly says:

> Logging out may permanently remove access to this anonymous account. Entering
> the same contact details cannot restore the original account. Account recovery
> is not available.

Local confirmation explains that saved bookings, receipts and reference history
remain on the device. It does not promise restoration of a backend anonymous
account from contact details.

## Data preservation and internal session handling

The customer action never deletes bookings, receipt copies, profiles or reference
bindings/counters. For a provider-backed debug identity it uses existing internal
signOut handling. For default local preview, which has no provider session, it
invalidates presentation through the existing auth-state notification path rather
than pretending a provider session was removed. Profile owner/data clear, Home
state is detached and private booking lookups become unavailable to that visit.
Local persistent profile/bookings remain available for ordinary future local
restoration; this is not backend account recovery.

Tests retain two owners' persisted booking/receipt metadata byte-for-byte, retain
their receipt buffers, retain the reference ledger and prove the next customer
reference advances instead of resetting. Tests inspect storage directly only as
test fixtures; the logged-out ordinary UI cannot retrieve the previous owner.

Existing internal `CustomerAuthController.signOut()` and provider event handling
are intentionally not subject to the customer UI restriction. SDK signed-out/
invalidated events, auth errors, identity-loss protections, token refresh,
restoration and project-scoped history markers retain their implementation.
Customer logout/retry does not clear the identity-may-exist protection or issue a
replacement signup. No account-recovery behavior is added.

## Automated verification and scope

Initial test-first confirmation test failed against the original implementation
(no dialog). It passed after the correction. A queued-confirmation regression
test then reproduced extra navigation; idempotent dialog answers fixed it.

Mode checks use actual compile-time constants, with tests verifying which mode
was selected before testing guards:

```powershell
flutter test --no-pub --dart-define=dart.vm.profile=true --dart-define=LOGOUT_MODE_EXPECTED=profile test/customer_logout_build_mode_test.dart --reporter expanded
flutter test --no-pub --dart-define=dart.vm.product=true --dart-define=LOGOUT_MODE_EXPECTED=release test/customer_logout_build_mode_test.dart --reporter expanded
```

Both focused mode runs passed all five tests. The customer action is called
directly for local/backend identities to verify that hiding a button is not the
only restriction. Internal provider invalidation and internal signOut still work
in those compiled-mode tests.

Profile mode includes full profile widget visibility. A full widget mount with
forced release constants encountered Flutter's `_focusDebug was called in Release
mode` instrumentation failure. The release test therefore exercises the actual
control builder's early non-debug return without mounting the debug focus tree,
alongside the controller action tests. Its one protected build call has an
explicit test-only lint exception explaining that harness boundary. These are
host test-engine compile-time checks, not installed AOT release/profile APK tests.
The initial harness failure is not concealed as physical-device success.

The focused normal-debug runs passed all 14 new cases across the three files.
They include confirmation/cancel, permanent-loss wording, local failure handling,
stale-owner confirmation, duplicate callbacks, unavailable backend context,
mode guard, internal invalidation, two-owner data preservation, ordinary mocked
backend restart and demo restrictions. Existing full-suite auth/SDK mock tests
remain included. Backend-related tests use mocks; no live SDK Auth was contacted.

Final analyzer/full-suite/build/format totals are recorded below.

## Physical Android checklist — NOT PERFORMED

Use disposable QA data and preserve existing application storage. Do not enable
Supabase or connect a real anonymous account merely to test this debug control.
Record device/Android/APK mode, starting owner/reference, result/error and screenshots.

1. Install/update the debug APK without uninstalling or clearing data. Open the
   local Profile: Log out is visible; Developer Tools restrictions are unchanged.
   Capture the profile before action.
2. Tap Log out: confirmation appears. Cancel or press Back: same owner, booking
   history, references and current screen remain; capture confirmation and result.
3. Repeat and confirm once, including rapid taps: entry screen appears once;
   prior profile/contact/booking/message/SOS presentation is no longer visible.
   Capture entry and verify Back does not expose the old private screen.
4. Restart ordinary local mode without clearing storage: persisted local profile,
   bookings/receipt drafts and references remain. Check both prior booking IDs
   and reference progression in the controlled QA fixture. Local restoration is
   not restoration of a signed-out backend anonymous account.
5. For backend warning/failure/owner-switch cases, use an injected mocked-auth QA
   harness only: verify permanent-loss/no-contact-recovery warning, cancellation,
   safe provider-error handling, stale confirmation rejection and no replacement
   signup. A real backend account is not required or authorized for this checklist.
6. Open debug Demo Profile: Exit Demo remains, customer Log out is absent. Verify
   leaving demo does not erase a real local owner's persistent records.
7. On separately prepared profile/release QA builds, inspect Profile and route
   back/reopen it: customer Log out is absent. These APK variants were not built
   or installed during this task; compiled-mode tests are not device evidence.
8. With mocked auth, trigger provider/internal invalidation and an ordinary
   restart/refresh: access gates and identity-loss protections still function;
   previous-owner presentation clears, and no new authenticated identity is
   silently established. Record the mock operation counts and visible state.
9. Check narrow screen/large text/light/dark confirmation scrolling, cancellation,
   safe failure feedback and duplicate taps. Record any clipped controls/crash.

## Remaining limitations

No physical Android, release/profile AOT APK, real anonymous logout, native token
storage/revocation or live server recovery behavior was verified. Backend account
recovery remains intentionally unavailable. Guarding customer UI does not disable
authorized internal SDK session invalidation. Local storage remains the existing
prototype persistence architecture; this task changes no data-retention/encryption
policy or unrelated backend-readiness gaps from Task024.3.1A.

## Final results and task classification

| Check | Actual result |
| --- | --- |
| Initial confirmation test against original implementation | Failed as expected: no confirmation dialog. |
| Duplicate-confirmation regression | Failed before idempotent dialog answer correction; passed afterward. |
| Focused normal debug checks | PASS; 14 new tests across the three files. |
| Profile-constant focused run | PASS, exit0; all five tests, including rendered profile visibility. |
| Release-constant focused run | PASS, exit0; all five tests, including direct guarded action/control builder. See harness limitation above. |
| `flutter analyze` | PASS, exit0; no issues, 21.6s. |
| `flutter test --reporter expanded` | PASS, exit0; all 539 tests (525 prior +14 new), 3m44s. |
| Modified-Dart formatting | PASS, exit0; six files checked, zero changes required. |
| `git diff --check` | PASS, exit0. |
| `flutter build apk --debug` | PASS, exit0; Gradle 231.3s. |
| Independent read-only review | No findings. |
| Physical Android/profile-release AOT/live backend checks | NOT PERFORMED. |

APK: `build/app/outputs/flutter-apk/app-debug.apk`. Build used only the previously
documented process-local Windows C:/D: Kotlin-cache workaround:

```powershell
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'
$env:GRADLE_OPTS='-Dorg.gradle.project.kotlin.incremental=false -Dorg.gradle.project.kotlin.compiler.execution.strategy=in-process'
flutter build apk --debug
```

No project/global Gradle or machine configuration was changed. Existing Java
native-access warnings and map-service policy notices appeared; they did not
prevent successful verification. The first analyzer check flagged the intentional
protected builder call in the release-only test; its narrowly scoped test-only
exception is documented in code. Final analysis has no findings. No final tests
failed or were skipped. Logs/exit markers are ignored `.dart_tool/task02432a_*`.

**PASS — Task024.3.2A complete for implementation and automated verification.**
Customer logout is debug-only with confirmation and anonymous-account-loss
warning. Existing internal auth/session handling and persisted customer data
remain intact. All original uncommitted work is preserved; approval remains
false. No physical-device or live Supabase success is claimed. No commits or
branch changes were made. Stop after Task024.3.2A; no subsequent task started.
