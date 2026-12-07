import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/notifications/domain/customer_notification.dart';
import 'package:g_fleet_mobile/features/notifications/domain/booking_notification_events.dart';
import 'package:g_fleet_mobile/features/notifications/data/notification_repository.dart';
import 'package:g_fleet_mobile/features/notifications/data/preferences_notification_repository.dart';
import 'package:g_fleet_mobile/features/notifications/presentation/notification_controller.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';

import 'booking_lifecycle_test.dart' show customerSnapshot;

class DelayedNoticeLoad implements NotificationRepository {
  final ready = Completer<List<CustomerNotification>>();
  @override
  Future<List<CustomerNotification>> load(String ownerId) => ready.future;
  @override
  void replaceLocal(String ownerId, Iterable<CustomerNotification> records) {}
}

void main() {
  final now = DateTime.utc(2039);
  LocalBooking fixture(DevelopmentBookingScenario scenario) => customerSnapshot(
    DevelopmentFixtures.lifecycleBookings(scenario, now).single,
  );
  NotificationController controller(
    NotificationRepository repo, {
    String owner = 'a',
  }) => NotificationController(
    repository: repo,
    ownerId: owner,
    isOwnerActive: () => true,
    canUseLocal: () => true,
    clock: () => now,
  );
  test('loaded unread snapshot never reverses a read performed during initial load', () async {
    final repo = DelayedNoticeLoad();
    final c = controller(repo);
    addTearDown(c.dispose);
    final load = c.load();
    c.recordLocal(
      id: 'event',
      category: NotificationCategory.booking,
      title: 'Saved',
      body: 'Local',
    );
    c.markRead('event');
    repo.ready.complete([
      CustomerNotification(
        id: 'event',
        ownerId: 'a',
        category: NotificationCategory.booking,
        title: 'Saved',
        body: 'Local',
        createdAt: now,
      ),
    ]);
    await load;
    expect(c.notifications.single.read, isTrue);
    expect(c.unreadCount, 0);
  });
  test('stable lifecycle event IDs distinguish saved nearing expired submitted verified approval and rejection', () {
    final pending = fixture(DevelopmentBookingScenario.awaitingPayment);
    final nearing = BookingNotificationEvents.create(
      pending,
      'a',
      pending.expiresAt!.subtract(const Duration(minutes: 3)),
    );
    expect(
      nearing.map((n) => n.id),
      contains('booking-${pending.id}-nearing-expiry'),
    );
    final expired = BookingNotificationEvents.create(
      pending.expired(),
      'a',
      pending.expiresAt!,
    );
    expect(expired.map((n) => n.id), contains('booking-${pending.id}-expired'));
    expect(expired.any((n) => n.id.endsWith('nearing-expiry')), isFalse);
    final approved = BookingNotificationEvents.create(
      fixture(DevelopmentBookingScenario.bookingApproved),
      'a',
      now,
    );
    expect(
      approved.map((n) => n.title),
      containsAll([
        'Receipt submitted',
        'Payment verified',
        'Booking approved',
      ]),
    );
    final submitted = BookingNotificationEvents.create(
      fixture(DevelopmentBookingScenario.receiptSubmitted),
      'a',
      now,
    );
    expect(submitted.any((n) => n.title == 'Booking approved'), isFalse);
    final rejected = BookingNotificationEvents.create(
      fixture(DevelopmentBookingScenario.paymentRejected),
      'a',
      now,
    );
    expect(rejected.where((n) => n.title.contains('rejected')), hasLength(1));
    expect(rejected.last.body, contains('Fictional example'));
  });
  test('near reminder threshold is configurable and never adds a payment-review deadline', () {
    final pending = fixture(DevelopmentBookingScenario.awaitingPayment);
    final at = pending.expiresAt!.subtract(const Duration(minutes: 8));
    expect(BookingNotificationEvents.create(pending, 'a', at).length, 1);
    expect(
      BookingNotificationEvents.create(
        pending,
        'a',
        at,
        nearingThreshold: const Duration(minutes: 10),
      ).length,
      2,
    );
    final short = LocalBooking(
      id: pending.id,
      draft: pending.draft,
      quote: pending.quote,
      createdAt: now,
      expiresAt: now.add(const Duration(minutes: 2)),
      customerId: 'a',
    );
    final earlyReminder = BookingNotificationEvents.create(
      short,
      'a',
      now,
    ).last;
    expect(earlyReminder.createdAt.isBefore(now), isFalse);
    final submitted = fixture(DevelopmentBookingScenario.receiptSubmitted);
    final notices = BookingNotificationEvents.create(
      submitted,
      'a',
      now.add(const Duration(days: 90)),
    );
    expect(
      notices.any((n) => n.id.contains('expiry') || n.id.endsWith('expired')),
      isFalse,
    );
    expect(submitted.blocksAt(now.add(const Duration(days: 90))), isTrue);
  });
  test('persistent events and read flags deduplicate refresh and fresh controller restart', () async {
    final repo = PreferencesNotificationRepository();
    final c = controller(repo);
    final b = fixture(DevelopmentBookingScenario.awaitingPayment);
    await c.load();
    final near = b.expiresAt!.subtract(const Duration(minutes: 2));
    c.syncBookings([b], near);
    c.syncBookings([b], near);
    expect(c.notifications, hasLength(2));
    c.markAllRead();
    await repo.flush();
    c.dispose();
    final repo2 = PreferencesNotificationRepository();
    final resumed = controller(repo2);
    addTearDown(resumed.dispose);
    resumed.syncBookings([
      b,
    ], near); // Same early projection as Home restoration.
    await resumed.load();
    await repo2.flush();
    expect(resumed.notifications, hasLength(2));
    expect(resumed.unreadCount, 0);
    resumed.syncBookings([b.expired()], b.expiresAt!);
    resumed.syncBookings([b.expired()], b.expiresAt!);
    expect(resumed.notifications, hasLength(3));
    expect(resumed.unreadCount, 1);
    await repo2.flush();
    final repo3 = PreferencesNotificationRepository();
    final third = controller(repo3);
    addTearDown(third.dispose);
    await third.load();
    expect(third.notifications, hasLength(3));
    expect(third.unreadCount, 1);
    final other = controller(PreferencesNotificationRepository(), owner: 'b');
    addTearDown(other.dispose);
    await other.load();
    expect(other.notifications, isEmpty);
  });
  test('DEV lifecycle event projections cannot enter durable customer notification history', () async {
    final repo = PreferencesNotificationRepository();
    final c = controller(repo);
    addTearDown(c.dispose);
    await c.load();
    c.syncBookings(
      DevelopmentFixtures.lifecycleBookings(
        DevelopmentBookingScenario.bookingApproved,
        now,
      ),
      now,
    );
    expect(
      c.notifications,
      isEmpty,
      reason: 'Fixtures require explicit debug opt-in',
    );
    final events = BookingNotificationEvents.create(
      DevelopmentFixtures.lifecycleBookings(
        DevelopmentBookingScenario.bookingApproved,
        now,
      ).single,
      'a',
      now,
    );
    repo.replaceLocal('a', events);
    await repo.flush();
    expect(await repo.load('a'), isEmpty);
  });
}
