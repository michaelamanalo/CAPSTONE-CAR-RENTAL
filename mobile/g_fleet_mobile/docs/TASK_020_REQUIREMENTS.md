# TASK 020 — CUSTOMER NOTIFICATION CENTER UI

## 20.1 — Objective

Create a centralized customer notification interface that can later receive genuine booking updates, staff communication updates and emergency acknowledgments.

This task implements local presentation, domain contracts and development scenarios only.

No push notifications, actual staff communication or backend subscriptions are authorized.

## 20.2 — Notification Architecture

Create or extend the notifications feature directory.

Follow existing feature-first architecture.

Separate:

- Notification domain models.
- Notification repository contract.
- Local repository implementation.
- Notification controller or state management.
- Notification presentation.
- Development fixtures.

Reuse the application's existing identity ownership and lifecycle patterns.

Avoid introducing a second authentication controller or unnecessary state management dependencies.

## 20.3 — Notification Entry Point

Add a notification bell to an appropriate existing customer dashboard location.

Requirements:

- Accessible from Home.
- Unread count when applicable.
- Opens a dedicated Notification Center.
- Preserves existing navigation.
- Supports Android Back.
- Retains the existing four bottom navigation tabs.
- Does not obscure SOS or Navigation shortcuts.

Use the existing Material 3 theme.

Do not add an unnecessary bottom navigation tab.

## 20.4 — Notification Domain Model

Prepare a practical notification model supporting:

- Stable notification ID.
- Customer ownership.
- Notification category.
- Title.
- Message body.
- Creation timestamp.
- Read/unread state.
- Optional associated record reference.
- Local or development provenance.

Potential categories:

- Booking updates.
- Rental schedule reminders.
- Rental shop messages.
- Emergency assistance updates.
- General announcements.

These categories are provisional interface classifications.

Do not introduce authoritative booking status changes or unapproved business policies.

Do not store authentication credentials.

## 20.5 — Notification Center Screen

Implement a responsive, scrollable screen containing:

- Notification Center heading.
- All and Unread filters.
- Notification cards or list entries.
- Read/unread visual distinction.
- Appropriate timestamps.
- Category indicators.
- Mark as read.
- Mark all as read.
- Empty state.
- Loading state where appropriate.
- Unavailable service state.
- Clearly identified local prototype behavior.

Use accessible controls and readable text.

Notifications must not falsely imply that actual staff performed an action.

Do not fabricate online service availability.

## 20.6 — Notification Navigation

Where an associated local record exists, allow notifications to open the corresponding feature.

Examples:

- Booking notification opens the relevant Booking Details.
- Message notification opens the rental shop conversation.
- Emergency notification opens an appropriate existing local emergency view.

Requirements:

- Validate record ownership.
- Validate that the associated record still exists.
- Handle missing or cleared records safely.
- Avoid duplicate routes.
- Preserve the existing navigation stack.
- Never reveal another customer's records.

If a destination is not supported by the existing architecture, provide an informative unavailable state rather than inventing a route.

## 20.7 — Local Notification Behavior

Where appropriate, create honest local notifications for successful local actions.

Examples:

- Mock booking saved locally.
- Local assistance example saved.
- Development message fixture received.

Do not represent these as server-generated confirmations.

Avoid duplicating every existing in-app status or message unnecessarily.

Do not generate fake staff approvals, payment confirmations or emergency responses in normal customer sessions.

Do not implement scheduled Android notifications or background notification delivery during this task.

## 20.8 — Notification Development Fixtures

Extend the existing DevelopmentSeedController architecture.

Prepare deterministic fictional examples for:

- Empty notification list.
- Multiple unread notifications.
- Mixed read and unread notifications.
- Long notification text.
- Booking-related notification.
- Message-related notification.
- Fictional emergency acknowledgment.
- Missing associated record.

Seeded notifications must:

- Require explicit debug fixture activation.
- Remain clearly fictional.
- Be isolated by development identity.
- Never appear in real authenticated customer sessions.
- Never contact Supabase.
- Never affect actual booking states.

Repeated loading must not duplicate notifications.

Reset and Clear must affect seeded records without removing unrelated manually generated local records.

Preserve existing fixture behavior for bookings, messages, navigation and emergency assistance.

## 20.9 — Security and Lifecycle

Ensure:

- Notification records are isolated by customer identity.
- Identity changes remove or detach previous private notification state.
- Same-owner authentication refresh does not unnecessarily clear notifications.
- Local visit termination follows existing lifecycle rules.
- Debug controls are unavailable in profile and release builds.
- Notification links cannot bypass existing ownership checks.
- No credentials or sensitive internal errors are exposed.

For real backend identities without a notification service, display an honest unavailable state.

## 20.10 — Future Notification Integration Design

Create:

docs/NOTIFICATION_INTEGRATION_DESIGN.md

Document future requirements for:

- Server-authoritative notification generation.
- Authenticated customer ownership.
- Booking status notifications.
- Messaging notifications.
- Emergency acknowledgments.
- Supabase Realtime subscriptions.
- History retrieval.
- Deduplication.
- Read/unread synchronization.
- Optional push notifications.
- Android notification permissions, if later implemented.
- Notification privacy and retention.
- Deep-link authorization.

Do not assume that existing database tables support notifications.

Do not generate executable SQL against the unverified database schema.

## 20.11 — Testing

Add meaningful automated tests covering:

- Notification Center entry and Back navigation.
- Empty and unavailable states.
- Unread counts.
- All and Unread filtering.
- Mark as read and mark all as read.
- Local notification creation.
- Duplicate prevention.
- Notification record navigation.
- Missing associated records.
- Identity isolation.
- Debug fixture activation.
- Fixture reset and clearing.
- Light and dark themes.
- Enlarged text and small screens.
- Existing feature compatibility.

Run Flutter analysis and automated tests.

Create TASK_020_REPORT.md.

Update BATCH_05_PROGRESS.md before proceeding.

---

