# Foreground phone location

Home owns one GeolocatorPhoneLocationService per visit, shared by its emergency
and navigation controllers. Startup/browsing do not acquire location. Opening Map
automatically requests one foreground snapshot; SOS requests one after the big
SOS button, before friendly incident selection. Resume/Settings return do not
start a new request. Explicit refresh/recenter-without-fresh-fix can retry.

The existing injectable PhoneLocationService contract and result statuses remain.
Native coarse/fine permission is requested at first feature use, at most once per
Home/service visit when denied. Granted permission is reused; blocked grants and
disabled services provide settings guidance. Android owns the permission dialog.
No install-time permission, background tracking or foreground-service mode exists.

The adapter checks services, current grant and accuracy permission before reusing
a valid phone snapshot less than two minutes old. Reuse preserves native capture
time/accuracy; a precision change requires a new reading. Disabled/revoked grants
clear the cached snapshot. The cache belongs to one visit, not persistent history.
Coordinates, accuracy, timestamps and source are validated. Stale provider
readings stay visibly stale rather than receiving fabricated capture timestamps.

Acquisition retains a bounded getPositionStream subscription and cancels after
one result (12-second native/adapter timeout; 15-second controller outer bound).
Pending preflight/permission callbacks carry request revisions. Back, background
(hidden/paused/detached), disposal and owner changes cancel pending work and reject
late results. Inactive alone may be the system permission dialog and is retained.
Cleanup serializes before replacement work; idle SOS never cancels navigation.

SOS can continue without location. Its immutable in-memory request preserves the
reviewed snapshot, source, identity and validated booking reference. A timed-out
save freezes retry content until confirmed success or explicit New request;
ordinary later errors do not remove that uncertainty. No backend or dispatch was
added. Fixtures are explicitly fictional and excluded from phone export fields.

Map uses fresh phone coordinates only for camera/marker; stale/fixture/unavailable
states use a labeled world view. OpenStreetMap tile requests expose IP/viewed area
(and therefore the approximate area of a centered phone snapshot). The SDK's
normal HTTP-aware tile-image cache is separate from visit-only GPS/SOS memory.
There is no coordinate-history upload or hidden tracking. Tile providers close
immediately on background even if Flutter suspends rendering frames, and detach
when SOS covers Map. No GPS request runs automatically on resume.

Android retains existing ACCESS_COARSE_LOCATION/ACCESS_FINE_LOCATION and INTERNET
permissions. No background-location/foreground-service permission was added.
Geolocator's bound service remains required by its stream adapter; the app never
supplies foregroundNotificationConfig. Merged-manifest/device inspection remains
part of Android verification.

Automated tests inject fake GeolocatorPlatform, location service and in-memory
TileProvider; they do not contact GPS hardware or OSM. They cover permission,
reduced accuracy/downgrade, cache timestamp reuse, timeout/cancellation, owner
changes, settings failure, exact incident snapshot, map camera/marker and provider
teardown. See TASK_SOS_OSM_REPORT.md for current results and Android checklist.
