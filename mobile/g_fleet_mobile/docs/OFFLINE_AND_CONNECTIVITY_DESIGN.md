# Offline and connectivity design

Task021, November28,2026. This is a local prototype with resilience for missing
connectivity. It is not a production offline client or a synchronization system.

## Detection and lifecycle

`ConnectivityService` separates available, unavailable and unknown network
interfaces. The default adapter uses connectivity_plus7.3.1. Wi-Fi/mobile presence
does not establish internet access, authentication, Supabase availability or map
provider readiness. Empty results, native errors and bounded checks that expire
remain unknown. The app performs no HTTP/DNS reachability probes.

One app-owned controller observes only while resumed. Inactive/background stops
the stream, cancels a pending5second check and marks the previous reading unknown.
Resume, including return from Android Settings, installs one subscription and
checks once. There is no polling or background connectivity worker. Event revision
and lifecycle generation guards reject obsolete initial checks and callbacks.
Explicit repeated checks share one pending operation. Native responses arriving
after cancellation/timeout do not change current state.

The shared indicator uses theme colors and scrolls within a bounded region,
including large text/small screens. While the keyboard is visible, the global
indicator yields space to the active form/composer and returns when editing ends;
observation continues. Offline is shown only when no interface is reported. Unknown is explicit.
An available interface removes the indicator without claiming backend reconnection.
Navigator/customer visit state is retained across these transitions.

The package is justified because no existing dependency reports interface changes.
The attempted7.3.2 resolution failed: nm0.6 requires dbus0.8 while the existing
Geolocator Linux adapter requires dbus0.7. Pinning stable7.3.1 keeps Geolocator and
all existing locked packages intact; its nm0.5 is compatible. Only connectivity_plus,
its platform interface and nm were added. The plugin merges Android's normal
ACCESS_NETWORK_STATE permission; no runtime permission/background service is added.

References: [publisher documentation](https://pub.dev/packages/connectivity_plus/versions/7.3.1)
and [versioned package manifest](https://raw.githubusercontent.com/fluttercommunity/plus_plugins/connectivity_plus-v7.3.1/packages/connectivity_plus/connectivity_plus/pubspec.yaml).
The installed Dart API and Android manifest/ConnectivityManager source were also
inspected. Device behavior still requires physical Android verification.

## Availability and recovery

`ServiceAvailabilityNotice` standardizes semantic distinctions while preserving
existing feature domain states and controls: local prototype, offline, temporary
unavailability, not configured, authentication required, request timeout,
permission denied and unknown. Location success/permission-required descriptions
retain their accurate own labels. Unconfigured maps, messaging, notifications and
emergency transmission never become available because a network interface returns.

Network changes only update presentation. They never retry authentication, acquire
GPS, reload/send messages, submit bookings, create notifications or send emergency
requests. User actions remain explicit. There is no outbound queue or automatic
reconnection synchronization.

| Feature | What remains usable | Production limitation |
| --- | --- | --- |
| Vehicle browsing/bookings | Samples, forms, local pricing, mock creation, details/countdown | No authoritative availability, acceptance, pricing or conflict validation |
| Messages | Approved preview visit drafts, local saves/retry/history | No staff transport; backend identities see service not configured |
| Emergency | SOS interface, local information preparation, explicit one-fix GPS, local example save | No staff/emergency delivery or acknowledgment; contact real emergency services independently |
| Navigation | Existing illustration, text fields, explicitly activated fictional route samples | No map tiles, geocoding, routing, driving directions, distances/ETA or offline map cache |
| Notifications | Visit-local notices and explicit fictional fixtures | Backend history, realtime and push remain unconfigured |

## Authentication and ownership

The existing single CustomerAuthController and Supabase adapter are preserved.
Transient errors retain recoverable identity state while verified access fails
closed. Startup/retry stays single-flight with20second operation bounds. Ambiguous
signup responses only permit restore, never replacement signup; the project-scoped
nonsecret history marker still protects possible previous identities across restart.
SDK storage retains credentials. Local preview remains distinct from authentication.
An interface indication never grants access or bypasses owner checks.

Same-owner refresh retains local state. Identity changes replace routes and destroy
the previous visit-owned bookings, drafts, messages, emergency snapshots and local
notifications. Late operations must pass existing active-owner/disposal checks.
Connectivity state contains no customer identifier, credentials or coordinates.
No customer content or location history is persisted by this task.

## Timeouts and local retry

Message load/save and local SOS save now have15second bounds. A local timeout ends
loading/sending and retains draft/preparation and a stable failed record ID. Retry
is explicit and single-flight; message retries use the same ID. The controller
ignores the original future's late result after timeout, including when a newer
retry succeeds. Multiple message failures are not each labeled with the latest
attempt's reason. Native connectivity checks bound at5seconds release their timer
on background/disposal. Existing GPS acquisition12second/controller15second bounds
and cancellation remain independent of network availability.

These bounds do not cancel an arbitrary repository's internal work. Current local
repositories update memory by stable ID. A future backend adapter must separately
provide server idempotency and authoritative outcome reconciliation before retries
can safely imply any transmission outcome.

## Future integration and unsupported offline work

Production booking synchronization needs verified authenticated ownership,
server-authoritative price/availability/conflict validation and explicit acceptance.
Cached inventory is advisory; a queued local request must not appear accepted.
Production messaging needs per-owner durable drafts, server IDs/idempotency,
delivery receipts, conflict/error policy and a reviewed privacy/retention design.
Emergency delivery requires a separately verified staff transport/acknowledgment
contract and failure guidance. GPS alone cannot supply navigation.

None of those systems, durable customer record storage, automatic queues,
background sync, offline maps, real alerts or offline authentication bypass is
implemented. SDK session persistence/history safety remain their existing design.

Automated tests use fake interfaces/repositories and verify state/lifecycle races,
identity isolation, bounded recovery, draft/booking retention, independent SOS/GPS,
unconfigured maps/notifications and no automatic actions. Physical Wi-Fi/mobile
toggles, Settings return, OS accessibility, actual GPS, profile/release and live
services are pending; no live backend was contacted for verification.
