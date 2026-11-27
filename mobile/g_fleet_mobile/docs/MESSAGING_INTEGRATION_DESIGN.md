# Proposed production messaging integration

Task016 implements a memory-only customer messaging prototype. It makes no messaging requests, creates no production records, and does not connect staff. A single SGT Car Rentals conversation is a provisional UX choice. The conversation ID on each local message leaves room for authorized additional conversations if later requested.

The proposed production flow is:

**Flutter customer application → Supabase backend → authorized message records → Supabase Realtime → React staff dashboard.**

The reverse flow uses the same authorization boundary when staff reply. This document is a design proposal, not a description of deployed tables, policies, or subscriptions. All schema and RLS changes require coordination with the backend groupmate. No executable SQL or assumed existing table names are supplied here.

## Identity and authorization

- Reuse the application-owned customer authentication controller. Do not introduce another login/session owner or pass credentials through route arguments.
- A Supabase anonymous customer belongs to the authenticated database role. Anonymous sign-in must never imply staff privileges. Staff access requires independently verified staff authorization.
- The backend must verify customer ownership of every conversation read, history request, message insertion, and subscription. A conversation ID or client sender category is not authorization.
- Staff participation must be granted by an approved role/membership design. Staff cannot gain access merely by choosing the staff sender category. The customer cannot impersonate staff or other customers.
- RLS must constrain both reads and writes. Backend validation must derive the sender from authenticated identity and enforce allowed participants. The dashboard must observe the same rules; client filtering is not a privacy boundary.

## Records, creation, and ordering

- Coordinate a schema for conversation ownership, authorized participants, message content, sender identity, server timestamps, and stable message IDs. These concepts are not proposed table names.
- Validate nonblank text server-side, define an approved length/content policy, and reject unauthorized creation. The client preserves valid original text and supplies a stable idempotency key per attempted message.
- Use server-generated creation timestamps and an agreed stable tie-breaker (for example an immutable record ID or server sequence). Render history consistently across initial fetch, pagination, retries, and Realtime events.
- Keep local pending/failed state separate from server-confirmed records. Replace a pending entry after confirmation using the idempotency mapping. A network timeout is ambiguous: reconcile by key before creating another record.
- Do not label a message delivered or read based solely on a local append, successful subscription connection, or insertion acknowledgment. Define any delivery semantics with the backend team first.

## Realtime and history lifecycle

- Fetch an authorized initial history page and subscribe to the selected authorized conversation. Define the fetch/subscribe reconciliation sequence so messages arriving during initial loading are not lost.
- Scope each subscription to the current customer identity and conversation. Cancel channels/listeners on identity change, expired session, conversation removal, Home visit disposal, and application disposal as appropriate.
- Preserve same-owner conversation state across token refresh and temporary connectivity loss; expose reconnecting/unavailable status without claiming delivery. A true owner change immediately clears old private messages, unread state, and drafts.
- On reconnection retrieve history after the last server cursor and reconcile events by stable ID/idempotency key. Do not assume Realtime provides a complete offline backlog or exactly-once delivery.
- Deduplicate insert/update events and apply deterministic ordering. Repeated acknowledgments must not create new bubbles or unread counts.
- Use cursor-based pagination with a stable timestamp/tie-breaker boundary for long conversations. Preserve visible scroll position while prepending older history and avoid loading an entire lifetime conversation at once.

## Reading and safeguards

- The current unread indicator is local fixture state only. If read receipts are approved, define per-participant server read cursors, authorization, update semantics, and customer-facing disclosure before implementing them. A visible chat can advance a cursor only for the correct active conversation/owner.
- Enforce rate limiting/spam controls server-side. Coordinate per-customer limits, abuse reporting, retry/backoff behavior, and any moderation workflow with the backend/staff team.
- Define approved privacy and retention rules, access logging, deletion requests, backup retention, and staff access review. Avoid logging message contents or credentials in application diagnostics. Limit cached private data and clear it when ownership changes.
- Test authorization with customer A/customer B/staff/anonymous authenticated identities, subscription cleanup, offline recovery, duplicate events, pagination boundaries, and ambiguous send retries before enabling production messaging.

## Current boundary

`MessagingRepository` supplies a testable `load`/`save` seam. `LocalMessagingRepository` stores only in memory. Home owns `MessagingController`, a draft, and one route-scoped conversation for the current visit. Typed chat arguments carry that controller, not credentials. True token-free identity changes recreate navigation and clear the visit; same-owner refresh/outage does not.

Real backend identities see messaging unavailable, including during a recoverable outage. Other local preview sessions may save messages locally with an explicit no-staff-delivery notice. Debug seed scenarios and incoming/failure actions require an active authorized local development fixture session and are disabled in profile/release builds. Clear/Reset replace only seeded messages and preserve manual local messages/drafts. All messages disappear when that Home visit ends.

Attachments, voice messages, calls, group chats, push notifications, AI replies, production messaging schemas, migrations, and live Realtime subscriptions are outside Task016.
