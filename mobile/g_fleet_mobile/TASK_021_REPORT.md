# Task021 — Offline and connectivity handling

Date: November28,2026 (Asia/Manila). Branch: FLUTTER-FRESH-START.
Scope: mobile/g_fleet_mobile/ only. Status: COMPLETE — full274 tests pass,
analysis clean and final scoped review approved. Task022 not started.

Added injectable interface detection with available/unavailable/unknown states,
app-owned foreground lifecycle observation and a bounded scrollable offline/unknown
indicator. Existing routes, tabs, local bookings, drafts and emergency preparation
survive interface changes. An available interface never claims that internet,
Supabase, staff transport or map providers work. Checks are single-flight,5second
bounded and guarded against stale native/stream/lifecycle results. Background/
inactive states stop observation and release pending checks; resume only rechecks
the interface. There are no probes, polling, automatic auth retries or outbound sync.

Existing feature notices share availability semantics for local prototype,
unconfigured, temporarily unavailable, authentication recovery, timeout, permission
and unknown states. Real backend identities retain honest unconfigured service
messages during both network loss and restoration. GPS remains independent and
explicit; no real map/route/driving direction or emergency delivery is fabricated.

Verified gaps fixed: message loading, message saving and local SOS saving could
remain busy indefinitely on a pending repository. All now bound at15seconds,
retain recoverable text/preparation and stable retry IDs, and ignore late original
results after timeout. Repeated saves remain single-flight. Review reproduced
mislabeling multiple message bubbles with one timeout reason and incorrect GPS
success/permission-required semantics; both corrected with regressions.

Authentication controller, SDK adapter, project history marker and owner lifecycle
are unchanged. Existing retry/identity tests remain in the full gate. Integration
tests verify no replacement identity/signup/retry on connectivity restoration and
no local record sending/GPS activation. Connectivity data contains no customer
content, credentials or coordinates. No new customer storage or offline bypass.

## Files and dependency decision

Created core/connectivity service/controller/indicator and shared
core/widgets/service_availability_notice.dart. Updated app composition and existing
auth/message/SOS/navigation/location/notification presentation, plus message/SOS
operation bounds. Added connectivity_test.dart, offline_recovery_test.dart,
offline_integration_test.dart and service_availability_test.dart. Architecture is
in docs/OFFLINE_AND_CONNECTIVITY_DESIGN.md; README/progress updated.

Pin connectivity_plus7.3.1: it supplies native interface changes missing from the
existing dependencies. Official package/source and installed manifest/API inspected.
The first attempted7.3.2 solver run failed because nm0.6/dbus0.8 conflicts with
existing Geolocator14.1.2→geolocator_linux0.2.6/dbus0.7. Pinning stable7.3.1 adds
only the plugin, platform interface2.1.0 and nm0.5.0, with existing locks unchanged.
Pubget then passed after the documented workspace-only Windows plugin junction.
No Developer Mode/global configuration changes. Generated macOS/Windows plugin
registrations changed; Android plugin contributes normal ACCESS_NETWORK_STATE.

## Actual verification

| Check | Result |
| --- | --- |
| Incoming Task020 baseline | Root verified255 tests, analyzer clean |
| First four failure demonstrations | Missing unknown notice and three unbounded operations reproduced |
| Task021 focused suite | All19 PASS, exit0; corrected affected/new51 PASS, exit0 |
| dart format lib test |109 files,0 changed |
| flutter analyze --no-pub | No issues found, exit0 |
| flutter pub get | PASS with compatible7.3.1 |
| git diff --check | PASS, existing Windows LF/CRLF advisories only |
| Complete regression | All274 PASS (255 existing+19 new), exit0,1m36s; .dart_tool/task021_final_tests.log |
| Final scoped review | Approved, including final keyboard correction; no findings |

The first complete run finished267 passed/7 failed. Five failures were gesture
assumptions: Home Continue/Clear controls needed scrolling in the reduced viewport,
and Navigation's global Scrollable finder now matched the global indicator too.
Helpers now reach visible controls and target the Navigation page's scrollable;
all original assertions remain. Two chat320px2x keyboard tests reproduced a real
30pixel composer overflow from the indicator's height. The global indicator now
yields space while the keyboard is visible and returns when it closes, preserving
the persistent chat local-only notice. Affected/new tests and final gate are being
rerun. The corrected affected51 tests passed, then formatting109/0 and analysis
passed. Keyboard hide/restore explicitly preserves the active chat controller and
draft. The first run is not treated as a passing completion checkpoint.

The final frozen-source complete run passed all274 tests, exit0. Final source
review approved both availability corrections and the keyboard delta with no
remaining findings. No unresolved Task021 automated failure remains. Task022 may
start only after the root records this completion gate.

The19 tests cover all interface states/errors, indicator behavior, stream/check
races, bound/deduped checks, native cancellation/resume/disposal,320px2x keyboard
both themes, message/SOS timeout retention and stable retry/late results, mixed
failure reasons, GPS semantics, startup offline, local booking/draft/tab/route
retention, same-owner failures and identity isolation, unconfigured services,
explicit offline GPS/SOS and absence of automatic auth/sending/GPS actions.

Physical Android Wi-Fi/mobile/Settings toggles, actual GPS, accessibility service,
profile/release and live services remain unverified. Android debug compilation is
reserved for the final Batch05 gate. No backend/Supabase/SQL, arbitrary probes,
staff/emergency transmission, push, web edits, global settings, commits, pushes,
merges or branch changes. Production offline queues, authoritative bookings,
durable messages, map data and synchronization remain unsupported.

Final Batch05 handoff: combined full288 tests passed; final pub get/format110/0,
analysis and diff checks passed. Android debug APK compilation passed1m30s with
the documented process-local workaround. Merged manifest/privacy checks passed;
no physical device, GPS, TalkBack, profile/release or live service result is claimed.
See BATCH_05_REPORT.md for artifact, full owner checklist and remaining dependencies.
