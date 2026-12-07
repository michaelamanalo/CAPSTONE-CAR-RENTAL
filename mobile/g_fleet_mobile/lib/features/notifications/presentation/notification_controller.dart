import 'package:flutter/foundation.dart';

import '../../../core/development/development_seed_controller.dart';
import '../domain/customer_notification.dart';
import '../data/notification_repository.dart';
import '../data/notification_fixtures.dart';
import '../../bookings/domain/local_booking.dart';
import '../domain/booking_notification_events.dart';

/// One Home visit owns notifications. No credentials or background delivery.
final class NotificationController extends ChangeNotifier {
  NotificationController({
    required this.repository,
    required this.ownerId,
    required this.isOwnerActive,
    required this.canUseLocal,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;
  final NotificationRepository repository;
  final String ownerId;
  final bool Function() isOwnerActive;
  final bool Function() canUseLocal;
  final DateTime Function() _clock;
  final Map<String, CustomerNotification> _records = {};
  bool _disposed = false;
  bool loading = false;
  bool loadFailed = false;
  int _loadRevision = 0;
  int _seedRevision = -1;
  bool get available =>
      !_disposed && ownerId.isNotEmpty && isOwnerActive() && canUseLocal();
  List<CustomerNotification> get notifications {
    if (!available) return const [];
    final sorted = _records.values.where((n) => n.ownerId == ownerId).toList()
      ..sort((a, b) {
        final time = b.createdAt.compareTo(a.createdAt);
        return time != 0 ? time : a.id.compareTo(b.id);
      });
    return List.unmodifiable(sorted);
  }

  int get unreadCount => notifications.where((n) => !n.read).length;
  void _publish() {
    repository.replaceLocal(ownerId, _records.values);
    notifyListeners();
  }

  Future<void> load() async {
    if (!available || loading) return;
    final revision = ++_loadRevision;
    loading = true;
    loadFailed = false;
    notifyListeners();
    try {
      final loaded = await repository
          .load(ownerId)
          .timeout(const Duration(seconds: 15));
      if (!available || revision != _loadRevision) return;
      for (final n in loaded.where((n) => n.ownerId == ownerId && !n.seeded)) {
        _records[n.id] = _records[n.id]?.read == true && !n.read
            ? n.asRead()
            : n;
      }
    } catch (_) {
      if (available && revision == _loadRevision) loadFailed = true;
    } finally {
      if (available && revision == _loadRevision) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void recordLocal({
    required String id,
    required NotificationCategory category,
    required String title,
    required String body,
    NotificationReference? reference,
    bool development = false,
  }) {
    if (!available ||
        _records.containsKey(id) ||
        development && (!kDebugMode || !_developmentActive)) {
      return;
    }
    _records[id] = CustomerNotification(
      id: id,
      ownerId: ownerId,
      category: category,
      title: title,
      body: body,
      createdAt: _clock(),
      reference: reference,
      seeded: development,
    );
    _publish();
  }

  void syncBookings(
    Iterable<LocalBooking> bookings,
    DateTime now, {
    Duration nearingThreshold = const Duration(minutes: 5),
  }) {
    if (!available) return;
    for (final b in bookings) {
      for (final event in BookingNotificationEvents.create(
        b,
        ownerId,
        now,
        nearingThreshold: nearingThreshold,
      )) {
        if (_records.containsKey(event.id) ||
            event.seeded && (!kDebugMode || !_developmentActive)) {
          continue;
        }
        _records[event.id] = event;
        _publish();
      }
    }
  }

  void markRead(String id) {
    if (!available) return;
    final n = _records[id];
    if (n == null || n.ownerId != ownerId || n.read) return;
    _records[id] = n.asRead();
    _publish();
  }

  void markAllRead() {
    if (!available || unreadCount == 0) return;
    for (final n in notifications.where((n) => !n.read)) {
      _records[n.id] = n.asRead();
    }
    _publish();
  }

  bool _developmentActive = false;
  void applyDevelopment(DevelopmentSeedController seed) {
    if (!available ||
        !kDebugMode ||
        !seed.available ||
        _seedRevision == seed.notificationRevision) {
      return;
    }
    _seedRevision = seed.notificationRevision;
    _developmentActive = seed.active;
    _records.removeWhere((_, n) => n.seeded);
    if (seed.active) {
      for (final n in NotificationFixtures.create(
        seed.notificationScenario,
        ownerId,
        seed.referenceTime,
      )) {
        _records[n.id] = n;
      }
    }
    _publish();
  }

  bool canOpen(
    CustomerNotification n,
    bool Function(NotificationReference) exists,
  ) {
    if (!available || n.ownerId != ownerId || n.reference == null) return false;
    final current = _records[n.id];
    return current?.ownerId == ownerId &&
        current?.reference == n.reference &&
        exists(n.reference!);
  }

  @override
  void dispose() {
    _disposed = true;
    _loadRevision++;
    _records.clear();
    repository.replaceLocal(ownerId, const []);
    super.dispose();
  }
}
