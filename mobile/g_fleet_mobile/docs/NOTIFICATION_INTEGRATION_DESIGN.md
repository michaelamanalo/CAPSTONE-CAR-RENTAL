# Notification integration design

Task020 is a visit-owned local prototype. No notifications database or backend
contract has been verified. The repository currently holds memory snapshots;
no SQL, subscriptions, background delivery or Android notifications are enabled.

## Authority and authenticated ownership

A future server must generate customer notifications from committed, authorized
booking, messaging and emergency events. The server determines recipients and
status; client-created notices cannot approve bookings, confirm payment or
acknowledge emergencies. Local mock events and opted fictional fixtures must
remain visibly separate and never be uploaded as authoritative history.

Every history/read-state request and Realtime subscription must be authorized
for the authenticated customer. A nonsecret preview reference is only a local
visit boundary and cannot authorize server access. Reject unknown ownership;
never accept an arbitrary client-supplied customer ID as proof of identity.

## History, events and read state

Verify the real schema and policies before implementing an adapter. Define stable
server event IDs, category/versioned payload contracts, timestamps and paginated
history. Booking events must describe server-authoritative status and schedules;
shop message notifications should reference an authorized conversation without
copying unnecessary message content. Emergency acknowledgments require a genuine
authorized staff event and must never imply guaranteed emergency response.

Use authenticated Supabase Realtime subscriptions only after schema verification.
Treat subscription events as hints to refresh authorized history, reconcile
history/event races by stable ID, and deduplicate replay and reconnect events.
Bound load requests and retries; ignore results from obsolete identity epochs,
visits and fixture revisions. Reconnect must not create another anonymous identity.
Define server read/unread synchronization, idempotent mark-read operations and
multi-device conflict rules; the current synchronous local snapshot mutation is
not a production read-state synchronization protocol.

## Links, lifecycle and retention

Deep links must reauthorize the notification and referenced record at open time,
verify existence and supported destination, and reject another customer's record.
Keep duplicate navigation single-flight and preserve the current stack. Missing,
cleared or unsupported records need a safe explanation. A notification does not
grant booking/chat/emergency permissions. End identity subscriptions and detach
private history on owner change; same-owner token refresh should retain history.

Define retention/deletion policies, data minimization and redaction with the shop.
Avoid message bodies, precise location and incident details on lock screens or
analytics; do not log credentials or raw service errors. Memory from local visits
is cleared at visit disposal today; durable caching needs a separate privacy and
owner isolation design before introduction.

## Optional future push

Push delivery is a separate approved scope: provider credentials, authenticated
device token registration/revocation, logout/identity transitions, foreground and
background handling, delivery deduplication and authorized deep links. Request
Android notification permission only when that feature exists and the customer
chooses it; verify current Android permission/channel requirements then. Permission
denial must leave in-app history usable. No push dependency, permission, service,
scheduled alarm or background task is introduced by Task020.
