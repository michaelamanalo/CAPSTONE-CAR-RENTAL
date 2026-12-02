> Current implementation update (December 2026): the prior illustrative map below
> has been replaced by real OpenStreetMap tiles using flutter_map 8.4.0. Map entry
> automatically requests one foreground snapshot. Fresh phone coordinates drive
> the camera/marker; fallback is a labeled world view. OSM sees viewed tile area/IP;
> default HTTP caching retains tile images, not GPS history. Providers close on
> background and detach under SOS. No geographic fictional route is drawn.
> Google Maps/search/driving guidance discussion below remains future design,
> not configuration required for current OSM display. See TASK_SOS_OSM_REPORT.md.
# Mobile navigation integration design

Task 018 prepares a local customer interface. It does not provide actual maps,
destination search, driving routes or turn-by-turn guidance. No cloud project,
API credential, paid service, map tile download or Google Maps dependency was
configured. Supabase remains deferred.

## Separate capabilities

Phone GPS obtains a foreground device coordinate through the shared
`PhoneLocationService`; permission, approximate accuracy, timestamp and freshness
remain independent of map-provider availability. Task 019 supplies the actual
device adapter. Navigation and emergency assistance receive the same service
instance for one Home visit. Neither feature automatically transmits coordinates.

Map rendering displays a provider's geographic basemap. A future Google Maps SDK
for Flutter integration replaces `IllustrativeMap`, which currently draws fixed
symbolic lines and markers with no geographic meaning. Phone coordinates appear
only as text; symbolic centering does not locate a phone on a real map.

Destination search/geocoding requires a separately configured, supported search
provider and explicit result selection. Arbitrary input currently stays text and
reports search unavailable. It is never converted into invented coordinates.

Route calculation requires a configured routing service, validated origin and
destination, supported travel mode and response parsing. Route rendering then
draws that service's geographic geometry on a real map. A valid GPS fix alone is
insufficient. Distance, duration and routing failures need their own states.

Actual turn-by-turn navigation requires a separate evaluated navigation approach:
a supported navigation SDK with the necessary entitlements, or an explicit handoff
to a supported external navigation application. Installing a map-rendering plugin
alone does not implement guidance, rerouting, instructions or voice prompts.

## Android and provider configuration

Before enabling Google Maps, choose a stable Flutter SDK integration compatible
with this project's Android build and verify its official Android Maps SDK setup.
Enable only the required services in an approved cloud project. Keep restricted
mobile API credentials separate from server credentials; restrict Android keys to
the actual application package name and authorized signing certificate SHA-1
fingerprints, including explicitly approved debug/release certificates. Apply API
restrictions as well. Never place unrestricted server secrets in the mobile app.
No production package/signing identity is assumed by this design.

Select supported destination-search and route-calculation APIs independently;
review authentication, licensing, storage/caching terms, request quotas and billing
for each. Confirm platform support and any additional navigation SDK charges.
Set budgets, usage monitoring and quota alerts before release. Preserve required
map-provider attribution and legal notices in every map layout.

## Runtime, privacy and failures

Use user-triggered foreground location retrieval initially. A future moving-map
experience needs an explicitly approved foreground update policy, lifecycle
management, power/accuracy tradeoffs and stale-fix handling. Background tracking,
phone-to-tracker sharing and persistent customer location history are out of scope.

Maintain distinct permission-required, denied, permanently denied, services-off,
timeout and integration-error feedback. Never interpret a provider outage as GPS
failure. Search and route requests need bounded timeouts, actionable network
failure states, cancellation and revision checks so obsolete results cannot replace
a newly selected destination. Retries must be explicit or bounded; never activate
driving guidance from an old or fictional route.

Navigation is Home-visit owned and passed through typed named-route arguments to
Home and Booking Details entry points. Existing booking status semantics and four
tabs remain intact. The SOS shortcut pushes the existing emergency screen, cancels
only navigation-owned pending location work, and preserves navigation state on
return. Emergency confirmation/submission remains explicit and separate.

Development fixtures require debug mode, eligible local identity and explicit
seed activation. Their destinations and route labels are fictional and unsuitable
for driving. Reset/Clear removes seeded state while retaining arbitrary manually
entered destination text. Fixtures do not authorize backend records or real rentals.

## Release verification

Before a production integration, verify real Android permission/settings flows,
approximate and precise location, lifecycle interruption, network loss, stale and
invalid fixes, search result selection, route cancellation/rerouting, billing
limits, attribution, signing-key restrictions, accessibility and real-device
performance. Current automated preparation tests cannot prove live navigation.
