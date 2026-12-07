enum NotificationCategory {
  booking('Booking update'),
  reminder('Rental reminder'),
  message('Rental shop message'),
  emergency('Emergency assistance'),
  general('General announcement');

  const NotificationCategory(this.label);
  final String label;
}

enum NotificationDestination { booking, message, emergency }

final class NotificationReference {
  const NotificationReference(
    this.destination,
    this.recordId, {
    this.instanceKey,
  });
  final NotificationDestination destination;
  final String recordId;
  final String? instanceKey;
}

final class CustomerNotification {
  const CustomerNotification({
    required this.id,
    required this.ownerId,
    required this.category,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    this.reference,
    this.seeded = false,
  });
  final String id;
  final String ownerId;
  final NotificationCategory category;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool read;
  final NotificationReference? reference;
  final bool seeded;
  CustomerNotification asRead() => CustomerNotification(
    id: id,
    ownerId: ownerId,
    category: category,
    title: title,
    body: body,
    createdAt: createdAt,
    read: true,
    reference: reference,
    seeded: seeded,
  );
}
