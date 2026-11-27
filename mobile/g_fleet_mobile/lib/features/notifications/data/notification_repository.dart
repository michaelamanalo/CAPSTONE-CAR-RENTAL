import '../domain/customer_notification.dart';

/// The future service must authorize ownership independently of these UI checks.
abstract interface class NotificationRepository {
  Future<List<CustomerNotification>> load(String ownerId);
  void replaceLocal(String ownerId, Iterable<CustomerNotification> records);
}

/// Visit-owned memory only. No transport, push delivery or persistent storage.
final class LocalNotificationRepository implements NotificationRepository {
  final Map<String, List<CustomerNotification>> _owners = {};
  @override
  Future<List<CustomerNotification>> load(String ownerId) async =>
      List.unmodifiable(_owners[ownerId] ?? const []);
  @override
  void replaceLocal(String ownerId, Iterable<CustomerNotification> records) {
    _owners[ownerId] = records.where((n) => n.ownerId == ownerId).toList();
  }
}
