# TASK 016 — CUSTOMER MESSAGING UI

## 16.1 — Objective

Replace the existing Messages tab placeholder with a functional local messaging prototype.

The manuscript requires communication between customers using the Flutter application and staff or administrators using the web dashboard.

For the initial implementation, use a single rental shop conversation rather than a general-purpose multi-contact messaging system.

This is a provisional UX design decision.

The architecture should remain extensible if the client later requires multiple support conversations.

## 16.2 — Messaging Architecture

Create or extend the existing messages feature directory.

Suggested structure:

lib/features/messages/

- domain/
- data/
- presentation/
- presentation/widgets/

Use the actual project conventions where possible.

Separate:

- Message domain models.
- Conversation domain state.
- Messaging repository contract.
- Local/mock repository.
- Messaging state management.
- Messaging screens and reusable widgets.

Use a testable repository abstraction that can later support Supabase Realtime.

Do not implement actual Supabase messaging during this task.

Do not invent the production messaging schema.

## 16.3 — Message Domain Model

Prepare a practical local message model supporting:

- Stable message ID.
- Conversation ID.
- Sender identity or sender category.
- Message text.
- Creation timestamp.
- Local send state.
- Read/unread information where needed.

Sender categories may distinguish:

- Customer.
- Rental shop staff.

Use the current authenticated or local development identity appropriately.

Do not expose access tokens or authentication credentials.

Use local prototype delivery states honestly.

For example:

- Sending locally.
- Saved locally.
- Failed locally.

Do not display real delivered or read receipts without backend confirmation.

Do not invent actual staff identities.

## 16.4 — Messages Tab

Replace the current Messages placeholder with a rental shop messaging entry screen.

Display:

- SGT Car Rentals conversation.
- Appropriate business avatar or existing branding.
- Most recent message preview, when available.
- Relevant timestamp.
- Unread indicator, when applicable.
- Clear empty state.

The default customer session must not contain fabricated staff messages.

Seeded conversations must appear only when an authorized local development fixture scenario is active.

Tapping the conversation opens the dedicated chat interface.

Maintain existing bottom navigation behavior and state retention.

## 16.5 — Chat Interface

Create a dedicated Material 3 chat screen.

Include:

- App bar with SGT Car Rentals.
- Appropriate avatar or branding.
- Chronologically ordered message bubbles.
- Visually distinct customer and staff messages.
- Message timestamps.
- Scrollable conversation history.
- Multiline text input.
- Send button.
- Empty conversation state.
- Clear local prototype notice.

Keep the design consistent with the existing G-FLEET theme.

Support light and dark modes.

Avoid decorative elements that interfere with readability.

Do not display fake online indicators or promise staff availability.

Do not introduce unapproved business hours or contact information.

## 16.6 — Local Message Sending

Implement local message sending through the mock repository.

Requirements:

- Reject empty and whitespace-only messages.
- Preserve the original content of valid messages where appropriate.
- Prevent accidental duplicate submissions caused by rapid taps.
- Clear the input after successful local submission.
- Preserve or recover message content after a simulated failure.
- Append successful messages to the local conversation.
- Update the conversation preview.
- Handle long messages without overflow.
- Maintain chronological ordering.
- Keep sending responsive.

Use stable local message identifiers.

No message should be transmitted to actual rental shop staff.

Make this limitation visible.

Do not simulate a successful server delivery.

## 16.7 — Mock Staff Messages

Allow fictional staff messages through development fixtures or a debug-only simulation mechanism.

Support testing:

- Incoming staff message.
- Conversation preview updates.
- Unread indicators.
- Chat history updates.
- Reading an unread conversation.

Do not generate fake staff responses in normal customer preview or production authentication modes.

Do not implement AI-generated rental shop replies.

Do not represent simulated responses as real customer support.

## 16.8 — Messaging States

Provide appropriate UI behavior for:

- Empty conversation.
- Loading.
- Available local conversation.
- Sending.
- Local send failure.
- Retry.
- Messaging service unavailable.

When future production messaging is not configured, display an honest unavailable state.

Do not silently allow a real authenticated customer to believe a locally simulated message has been delivered.

In release and profile builds, disable debug simulations and seeded conversations.

Preserve existing clearly identified prototype behavior where applicable.

## 16.9 — Navigation and State Preservation

Integrate chat navigation into the existing routing architecture.

Requirements:

- Android Back returns to the Messages tab.
- Returning from chat preserves relevant state.
- Switching bottom navigation tabs does not duplicate routes.
- Message drafts remain available during ordinary same-identity navigation where appropriate.
- Switching customer identities clears previous private conversation state and drafts.
- Leaving the local preview visit respects the existing lifecycle rules.
- Authentication refresh must not unnecessarily reset same-owner messages.
- Disposed listeners and controllers must not trigger stale UI updates.

Do not introduce a second independent authentication controller.

Use the existing application-owned authentication scope.

## 16.10 — Keyboard and Accessibility

Verify:

- Message input remains reachable when the keyboard is visible.
- Send button remains usable.
- Chat scrolling behaves predictably.
- Long messages wrap.
- Small screen layouts remain usable.
- Enlarged text does not cause overflow.
- Screen reader labels are meaningful.
- Light and dark themes remain readable.

Preserve the existing AuthLayout accessibility correction.

## 16.11 — Future Supabase Realtime Integration Design

Create:

docs/MESSAGING_INTEGRATION_DESIGN.md

Document the proposed future production architecture:

Flutter customer application → Supabase backend → authorized message records → Supabase Realtime → React staff dashboard.

Document requirements for:

- Authenticated customer ownership.
- Conversation authorization.
- Staff participation.
- Message creation.
- Server-generated timestamps.
- Stable message ordering.
- Realtime subscriptions.
- Subscription cleanup.
- Reconnection and history retrieval.
- Duplicate message handling.
- Pagination for long conversations.
- Read receipts, if later approved.
- Rate limiting and spam prevention.
- Message privacy and retention.

Explain that anonymous customers belong to the authenticated database role and must not inherit staff privileges.

Do not invent executable SQL or claim that proposed table names match the existing database.

All future schema and RLS changes require coordination with the backend groupmate.

Do not implement file attachments, voice messages, calls, group chats or push notifications during this task.

## 16.12 — Messaging Tests

Add meaningful automated tests covering:

- Messages tab entry.
- Empty conversation state.
- Opening the chat screen.
- Customer and staff message rendering.
- Local message sending.
- Whitespace validation.
- Duplicate submission prevention.
- Message ordering.
- Conversation preview updates.
- Unread message behavior.
- Failed sending and retry.
- Long text wrapping.
- Keyboard and small screen layouts.
- Light and dark themes.
- Android Back behavior.
- Navigation state preservation.
- Identity isolation.
- Draft cleanup on identity changes.
- Debug-only fixture behavior.
- Honest messaging unavailable states.
- No real backend requests.

Preserve existing tests and unrelated functionality.

Do not weaken tests merely to obtain passing results.

---

