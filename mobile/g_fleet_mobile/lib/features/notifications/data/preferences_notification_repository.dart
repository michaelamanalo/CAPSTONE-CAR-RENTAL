import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/customer_notification.dart';
import 'notification_repository.dart';

/// Durable local event IDs/read flags; no transport or remote notification service.
class PreferencesNotificationRepository implements NotificationRepository {
  Future<void> _writes = Future.value();
  String? storageError;
  String _key(String owner) =>
      'g_fleet.local_notifications.v1.${Uri.encodeComponent(owner)}';
  Future<List<CustomerNotification>> _read(String owner) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(owner));
    if (raw == null) return [];
    final json = jsonDecode(raw) as Map<String, dynamic>;
    if (json['version'] != 1) {
      throw const FormatException('Unknown local notification version');
    }
    return (json['records'] as List).map((value) {
      final j = value as Map<String, dynamic>;
      if (j['ownerId'] != owner || j['seeded'] == true) {
        throw const FormatException('Invalid notification owner');
      }
      return CustomerNotification(
        id: j['id'] as String,
        ownerId: owner,
        category: NotificationCategory.values.byName(j['category'] as String),
        title: j['title'] as String,
        body: j['body'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        read: j['read'] as bool,
        reference: j['destination'] == null
            ? null
            : NotificationReference(
                NotificationDestination.values.byName(
                  j['destination'] as String,
                ),
                j['recordId'] as String,
                instanceKey: j['instanceKey'] as String?,
              ),
      );
    }).toList();
  }

  @override
  Future<List<CustomerNotification>> load(String ownerId) async {
    await _writes;
    return _read(ownerId);
  }

  @override
  void replaceLocal(String ownerId, Iterable<CustomerNotification> records) {
    final incoming = records
        .where((n) => n.ownerId == ownerId && !n.seeded)
        .toList();
    if (incoming.isEmpty) {
      return; // Disposing a visit must not erase event history.
    }
    final write = _writes.then((_) async {
      final old = {for (final n in await _read(ownerId)) n.id: n};
      for (final n in incoming) {
        final existing = old[n.id];
        old[n.id] = existing == null
            ? n
            : (n.read && !existing.read ? existing.asRead() : existing);
      }
      final prefs = await SharedPreferences.getInstance();
      final value = jsonEncode({
        'version': 1,
        'records': old.values
            .map(
              (n) => {
                'id': n.id,
                'ownerId': ownerId,
                'category': n.category.name,
                'title': n.title,
                'body': n.body,
                'createdAt': n.createdAt.toUtc().toIso8601String(),
                'read': n.read,
                'destination': n.reference?.destination.name,
                'recordId': n.reference?.recordId,
                'instanceKey': n.reference?.instanceKey,
              },
            )
            .toList(),
      });
      if (!await prefs.setString(_key(ownerId), value)) {
        throw StateError('Notification storage unavailable');
      }
      storageError = null;
    });
    _writes = write.catchError((Object _) {
      storageError = 'Local notifications could not be saved.';
    });
  }

  Future<void> flush() => _writes;
}
