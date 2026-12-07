import '../../features/bookings/domain/booking_draft.dart';
import '../../features/bookings/domain/local_booking.dart';
import '../../features/home/data/sample_vehicles.dart';
import '../../features/tracking/domain/vehicle_tracking.dart';
import '../references/local_fixture_references.dart';

/// Fictional, memory-only examples. Times are always supplied by the caller.
abstract final class DevelopmentFixtures {
  static List<LocalBooking> lifecycleBookings(
    DevelopmentBookingScenario scenario,
    DateTime time,
  ) {
    if (scenario == DevelopmentBookingScenario.standard) return bookings(time);
    final created = time.subtract(
      Duration(
        minutes: scenario == DevelopmentBookingScenario.expired ? 120 : 30,
      ),
    );
    final draft = BookingDraft(
      vehicle: sampleVehicles.first,
      pickup:
          scenario == DevelopmentBookingScenario.pickupConfirmed ||
              scenario == DevelopmentBookingScenario.returnConfirmed
          ? time.subtract(const Duration(minutes: 10))
          : time.add(const Duration(days: 1)),
      returnAt: time.add(const Duration(days: 2)),
      requestId: 'DEV-LIFECYCLE-REQUEST',
    );
    var b = LocalBooking(
      id: 'DEV-LIFECYCLE',
      referenceId: LocalFixtureReferences.bookings['DEV-LIFECYCLE'],
      customerId: 'DEV-CUSTOMER',
      draft: draft,
      quote: draft.quote,
      createdAt: created,
      expiresAt: created.add(const Duration(minutes: 60)),
    );
    if (scenario == DevelopmentBookingScenario.expired) return [b.expired()];
    if (scenario == DevelopmentBookingScenario.cancelled) {
      return [
        b.transition(
          BookingEvent.cancelled,
          created.add(const Duration(minutes: 1)),
        ),
      ];
    }
    if (scenario == DevelopmentBookingScenario.bookingRejected) {
      return [
        b.transition(
          BookingEvent.bookingRejected,
          created.add(const Duration(minutes: 1)),
          publicReason:
              'Fictional example: requested rental cannot be approved.',
        ),
      ];
    }
    if (scenario == DevelopmentBookingScenario.awaitingPayment) return [b];
    b = b
        .withReferences(payment: LocalFixtureReferences.payment)
        .withReceipt(
          const ReceiptAttachment(
            fileName: '00000000000000000000000000000000.png',
            byteLength: 1,
          ),
          submittedAt: created.add(const Duration(minutes: 1)),
        );
    if (scenario == DevelopmentBookingScenario.receiptSubmitted) return [b];
    if (scenario == DevelopmentBookingScenario.paymentRejected) {
      return [
        b.transition(
          BookingEvent.paymentRejected,
          created.add(const Duration(minutes: 2)),
          publicReason: 'Fictional example: payment proof could not be verified. Contact the rental shop.',
        ),
      ];
    }
    b = b.transition(
      BookingEvent.paymentVerified,
      created.add(const Duration(minutes: 2)),
    );
    if (scenario == DevelopmentBookingScenario.paymentVerified) return [b];
    b = b.transition(
      BookingEvent.bookingApproved,
      created.add(const Duration(minutes: 3)),
    );
    if (scenario == DevelopmentBookingScenario.bookingApproved) return [b];
    b = b.transition(
      BookingEvent.pickupConfirmed,
      created.add(const Duration(minutes: 4)),
    );
    if (scenario == DevelopmentBookingScenario.pickupConfirmed) return [b];
    return [
      b.transition(
        BookingEvent.returnConfirmed,
        created.add(const Duration(minutes: 5)),
      ),
    ];
  }

  static List<LocalBooking> bookings(DateTime referenceTime) {
    final schedules = [
      (sampleVehicles[0], const Duration(days: 2), const Duration(days: 4)),
      (sampleVehicles[3], const Duration(days: -1), const Duration(days: 1)),
      (sampleVehicles[2], const Duration(days: -6), const Duration(days: -3)),
    ];
    return List.generate(schedules.length, (index) {
      final (vehicle, pickup, returnAt) = schedules[index];
      final draft = BookingDraft(
        vehicle: vehicle,
        pickup: referenceTime.add(pickup),
        returnAt: referenceTime.add(returnAt),
      );
      return LocalBooking(
        id: 'DEV-BOOKING-${index + 1}',
        referenceId:
            LocalFixtureReferences.bookings['DEV-BOOKING-${index + 1}'],
        draft: draft,
        quote: draft.quote,
        createdAt: referenceTime.subtract(Duration(days: index + 8)),
      );
    });
  }

  static Map<String, VehicleTracking> tracking(DateTime referenceTime) {
    VehicleTracking configured(
      String id,
      TrackingAvailability availability, {
      Duration? age,
    }) => VehicleTracking(
      association: TrackerAssociation(
        trackerId: 'DEV-TRACKER-$id',
        vehicleId: id,
        providerId: 'DEV-PROVIDER',
        externalDeviceId: 'DEV-DEVICE-$id',
        enabled: true,
      ),
      availability: availability,
      fix: age == null
          ? null
          : TrackingFix(
              latitude: 14.5995,
              longitude: 120.9842,
              reportedAt: referenceTime.subtract(age),
            ),
    );
    return {
      'DEV-UNCONFIGURED': VehicleTracking(
        availability: TrackingAvailability.notConfigured,
      ),
      'DEV-UNAVAILABLE': configured(
        'DEV-UNAVAILABLE',
        TrackingAvailability.unavailable,
      ),
      'DEV-LAST-KNOWN': configured(
        'DEV-LAST-KNOWN',
        TrackingAvailability.unavailable,
        age: const Duration(minutes: 3),
      ),
      'DEV-STALE': configured(
        'DEV-STALE',
        TrackingAvailability.available,
        age: const Duration(days: 1),
      ),
      'DEV-ERROR': configured(
        'DEV-ERROR',
        TrackingAvailability.integrationError,
      ),
    };
  }

  static List<DevelopmentMessageFixture> messages(
    DevelopmentMessageScenario scenario,
    DateTime referenceTime,
  ) {
    if (scenario == DevelopmentMessageScenario.empty) return const [];
    final count = scenario == DevelopmentMessageScenario.longConversation
        ? 32
        : 3;
    return List.generate(count, (index) {
      final staff = index.isOdd || index == count - 1;
      return DevelopmentMessageFixture(
        id: 'DEV-MESSAGE-${index + 1}',
        isStaff: staff,
        text: scenario == DevelopmentMessageScenario.longText && index == 1
            ? List.filled(
                12,
                'This fictional example explains that sample vehicle availability and requirements must be confirmed with the shop.',
              ).join(' ')
            : (staff
                  ? 'Demo shop reply: please confirm rental requirements at the shop.'
                  : 'Demo customer: could I ask about pickup times and sample vehicle availability?'),
        sentAt: referenceTime.subtract(Duration(minutes: count - index)),
        unread:
            scenario == DevelopmentMessageScenario.unread && index == count - 1,
        simulateFailure:
            scenario == DevelopmentMessageScenario.sendFailure && index == 0,
      );
    });
  }
}

enum DevelopmentBookingScenario {
  standard,
  awaitingPayment,
  receiptSubmitted,
  paymentVerified,
  paymentRejected,
  bookingApproved,
  pickupConfirmed,
  returnConfirmed,
  bookingRejected,
  cancelled,
  expired,
}

enum DevelopmentMessageScenario {
  empty,
  conversation,
  unread,
  longConversation,
  longText,
  sendFailure,
}

/// Feature-independent definitions to be adapted by the messaging repository.
class DevelopmentMessageFixture {
  const DevelopmentMessageFixture({
    required this.id,
    required this.isStaff,
    required this.text,
    required this.sentAt,
    this.unread = false,
    this.simulateFailure = false,
  });
  final String id;
  final bool isStaff;
  final String text;
  final DateTime sentAt;
  final bool unread;
  final bool simulateFailure;
}

// Explicit opt-in examples; never represent server events.
enum DevelopmentNotificationScenario {
  empty,
  multipleUnread,
  mixed,
  longText,
  booking,
  message,
  fictionalEmergency,
  missingRecord,
}
