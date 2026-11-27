import '../../../core/development/development_fixtures.dart';
import '../domain/customer_notification.dart';

abstract final class NotificationFixtures {
  static List<CustomerNotification> create(
    DevelopmentNotificationScenario scenario,
    String ownerId,
    DateTime time,
  ) {
    if (scenario == DevelopmentNotificationScenario.empty) return const [];
    CustomerNotification entry(
      String id,
      NotificationCategory category,
      String title,
      String body, {
      bool read = false,
      NotificationReference? reference,
      int age = 0,
    }) => CustomerNotification(
      id: 'DEV-NOTIFICATION-$id',
      ownerId: ownerId,
      category: category,
      title: title,
      body: body,
      createdAt: time.subtract(Duration(minutes: age)),
      read: read,
      reference: reference,
      seeded: true,
    );
    final booking = entry(
      'BOOKING',
      NotificationCategory.booking,
      'Fictional booking sample',
      'Development example only. No booking approval or staff confirmation.',
      reference: const NotificationReference(
        NotificationDestination.booking,
        'DEV-BOOKING-1',
      ),
    );
    final message = entry(
      'MESSAGE',
      NotificationCategory.message,
      'Fictional shop message',
      'Development message example. No actual shop communication.',
      reference: const NotificationReference(
        NotificationDestination.message,
        'DEV-MESSAGE-3',
      ),
      age: 1,
    );
    final emergency = entry(
      'SOS',
      NotificationCategory.emergency,
      'Fictional assistance acknowledgment',
      'Fictional acknowledgment only. No staff saw or responded to any request. Load the fictional emergency acknowledgment scenario to view its associated sample.',
      reference: const NotificationReference(
        NotificationDestination.emergency,
        'DEV-SOS-1',
      ),
      age: 2,
    );
    final general = entry(
      'GENERAL',
      NotificationCategory.general,
      'Fictional announcement',
      'Local demonstration notice. Confirm all rental requirements at the shop.',
      read: scenario == DevelopmentNotificationScenario.mixed,
      age: 3,
    );
    return switch (scenario) {
      DevelopmentNotificationScenario.empty => const [],
      DevelopmentNotificationScenario.booking => [booking],
      DevelopmentNotificationScenario.message => [message],
      DevelopmentNotificationScenario.fictionalEmergency => [emergency],
      DevelopmentNotificationScenario.missingRecord => [
        entry(
          'MISSING',
          NotificationCategory.booking,
          'Fictional missing record',
          'This sample points to a record that is not available.',
          reference: const NotificationReference(
            NotificationDestination.booking,
            'DEV-MISSING',
          ),
        ),
      ],
      DevelopmentNotificationScenario.longText => [
        entry(
          'LONG',
          NotificationCategory.reminder,
          'Fictional rental reminder with a longer heading for accessibility review',
          List.filled(
            15,
            'Fictional reminder only: check your local sample schedule and confirm arrangements at the shop.',
          ).join(' '),
        ),
      ],
      _ => [booking, message, emergency, general],
    };
  }
}
