import 'package:flutter_test/flutter_test.dart';

import 'dart:async';

import 'package:g_fleet_mobile/features/notifications/domain/customer_notification.dart';
import 'package:g_fleet_mobile/features/notifications/data/notification_repository.dart';
import 'package:g_fleet_mobile/features/notifications/presentation/notification_controller.dart';
import 'package:g_fleet_mobile/core/development/development_seed_controller.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/notifications/data/notification_fixtures.dart';

void main() {
  final now = DateTime.utc(2026, 11, 27);
  test(
    'every notification scenario is deterministic fictional and owner scoped',
    () {
      for (final scenario in DevelopmentNotificationScenario.values) {
        final first = NotificationFixtures.create(scenario, 'a', now);
        final second = NotificationFixtures.create(scenario, 'a', now);
        expect(first.map((n) => n.id), second.map((n) => n.id));
        expect(first.map((n) => n.createdAt), second.map((n) => n.createdAt));
        expect(first.map((n) => n.id).toSet().length, first.length);
        expect(
          first.every(
            (n) => n.ownerId == 'a' && n.seeded && !n.createdAt.isAfter(now),
          ),
          isTrue,
        );
      }
      expect(
        NotificationFixtures.create(
          DevelopmentNotificationScenario.empty,
          'a',
          now,
        ),
        isEmpty,
      );
      expect(
        NotificationFixtures.create(
          DevelopmentNotificationScenario.multipleUnread,
          'a',
          now,
        ).where((n) => !n.read).length,
        4,
      );
      expect(
        NotificationFixtures.create(
          DevelopmentNotificationScenario.longText,
          'a',
          now,
        ).single.body.length,
        greaterThan(1000),
      );
    },
  );
  test(
    'local repository snapshots retain read state and isolate owners',
    () async {
      final repo = LocalNotificationRepository();
      repo.replaceLocal('a', [
        cachedNotification('a', now).asRead(),
        cachedNotification('b', now),
      ]);
      expect((await repo.load('a')).single.read, isTrue);
      expect(await repo.load('b'), isEmpty);
      repo.replaceLocal('a', []);
      expect(await repo.load('a'), isEmpty);
    },
  );
  testWidgets('loading times out and retries without exposing raw errors', (
    tester,
  ) async {
    final repo = PendingNotifications();
    final c = NotificationController(
      repository: repo,
      ownerId: 'a',
      isOwnerActive: () => true,
      canUseLocal: () => true,
    );
    final loading = c.load();
    c.load();
    expect(repo.calls, 1);
    expect(c.loading, isTrue);
    await tester.pump(const Duration(seconds: 16));
    await loading;
    expect(c.loading, isFalse);
    expect(c.loadFailed, isTrue);
    repo.result.complete([]);
    await c.load();
    expect(c.loadFailed, isFalse);
    expect(repo.calls, 2);
    c.dispose();
  });
  test(
    'late history ignores inactive owners foreign records and seeded replay',
    () async {
      var active = true;
      final repo = PendingNotifications();
      final c = NotificationController(
        repository: repo,
        ownerId: 'a',
        isOwnerActive: () => active,
        canUseLocal: () => true,
      );
      final loading = c.load();
      active = false;
      repo.result.complete([cachedNotification('a', now)]);
      await loading;
      expect(c.notifications, isEmpty);
      active = true;
      expect(c.notifications, isEmpty);
      c.dispose();
      final replay = PendingNotifications();
      final next = NotificationController(
        repository: replay,
        ownerId: 'a',
        isOwnerActive: () => true,
        canUseLocal: () => true,
      );
      final pending = next.load();
      replay.result.complete([
        cachedNotification('b', now),
        CustomerNotification(
          id: 'seed',
          ownerId: 'a',
          category: NotificationCategory.general,
          title: 'Old seed',
          body: 'Stale',
          createdAt: now,
          seeded: true,
        ),
      ]);
      await pending;
      expect(next.notifications, isEmpty);
      next.dispose();
    },
  );
  test(
    'local events deduplicate and read changes preserve owner isolation',
    () async {
      var active = true;
      final c = NotificationController(
        repository: LocalNotificationRepository(),
        ownerId: 'visit-a',
        isOwnerActive: () => active,
        canUseLocal: () => true,
        clock: () => now,
      );
      await c.load();
      c.recordLocal(
        id: 'booking-1',
        category: NotificationCategory.booking,
        title: 'Saved locally',
        body: 'No staff confirmation',
        reference: const NotificationReference(
          NotificationDestination.booking,
          '1',
        ),
      );
      c.recordLocal(
        id: 'booking-1',
        category: NotificationCategory.booking,
        title: 'Saved locally',
        body: 'No staff confirmation',
      );
      expect(c.notifications.length, 1);
      expect(c.unreadCount, 1);
      c.markRead('booking-1');
      expect(c.unreadCount, 0);
      active = false;
      expect(c.notifications, isEmpty);
      expect(
        c.canOpen(cachedNotification('visit-a', now), (_) => true),
        isFalse,
      );
      c.dispose();
    },
  );
  test('fixture activation reset and clear preserve manual records and read state on unrelated changes', () async {
    final store = BookingStore();
    final visit = store.startVisit(developmentAllowed: () => true);
    final seed = DevelopmentSeedController(
      bookings: store,
      visitId: visit,
      referenceTime: now,
      canSeed: () => true,
    );
    final c = NotificationController(
      repository: LocalNotificationRepository(),
      ownerId: 'visit-a',
      isOwnerActive: () => store.isActiveVisit(visit),
      canUseLocal: () => true,
    );
    c.applyDevelopment(seed);
    expect(c.notifications, isEmpty);
    c.recordLocal(
      id: 'manual',
      category: NotificationCategory.general,
      title: 'Local',
      body: 'Saved',
    );
    seed.selectNotificationScenario(DevelopmentNotificationScenario.mixed);
    seed.load();
    c.applyDevelopment(seed);
    expect(c.notifications.length, 5);
    expect(c.unreadCount, 4);
    c.markAllRead();
    seed.load();
    c.applyDevelopment(seed);
    expect(c.unreadCount, 0);
    expect(c.notifications.length, 5);
    seed.selectMessageScenario(DevelopmentMessageScenario.unread);
    c.applyDevelopment(seed);
    expect(c.unreadCount, 0);
    seed.reset();
    c.applyDevelopment(seed);
    expect(c.notifications.length, 5);
    expect(c.unreadCount, 3);
    seed.clear();
    c.applyDevelopment(seed);
    expect(c.notifications.single.id, 'manual');
    store.endVisit();
    expect(c.notifications, isEmpty);
    c.dispose();
    seed.dispose();
    store.dispose();
  });
  test(
    'backend identities reject local creation fixtures and navigation',
    () async {
      final c = NotificationController(
        repository: LocalNotificationRepository(),
        ownerId: 'backend',
        isOwnerActive: () => true,
        canUseLocal: () => false,
      );
      await c.load();
      c.recordLocal(
        id: 'bad',
        category: NotificationCategory.general,
        title: 'Bad',
        body: 'Bad',
      );
      expect(c.available, isFalse);
      expect(c.notifications, isEmpty);
      expect(
        c.canOpen(cachedNotification('backend', now), (_) => true),
        isFalse,
      );
      c.dispose();
    },
  );
  test(
    'links require a present owned notification and current associated record',
    () {
      final c = NotificationController(
        repository: LocalNotificationRepository(),
        ownerId: 'a',
        isOwnerActive: () => true,
        canUseLocal: () => true,
      );
      c.recordLocal(
        id: 'n',
        category: NotificationCategory.booking,
        title: 'Local',
        body: 'Saved',
        reference: const NotificationReference(
          NotificationDestination.booking,
          'booking',
        ),
      );
      final n = c.notifications.single;
      expect(c.canOpen(n, (_) => true), isTrue);
      expect(c.canOpen(n, (_) => false), isFalse);
      expect(c.canOpen(cachedNotification('b', now), (_) => true), isFalse);
      c.dispose();
    },
  );
}

CustomerNotification cachedNotification(String owner, DateTime now) =>
    CustomerNotification(
      id: 'n',
      ownerId: owner,
      category: NotificationCategory.booking,
      title: 'Saved',
      body: 'Local',
      createdAt: now,
      reference: const NotificationReference(
        NotificationDestination.booking,
        'booking',
      ),
    );

class PendingNotifications implements NotificationRepository {
  final result = Completer<List<CustomerNotification>>();
  int calls = 0;
  @override
  Future<List<CustomerNotification>> load(String ownerId) {
    calls++;
    return result.future;
  }

  @override
  void replaceLocal(String ownerId, Iterable<CustomerNotification> records) {}
}
