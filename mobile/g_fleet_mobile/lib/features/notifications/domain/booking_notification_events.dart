import '../../bookings/domain/local_booking.dart';
import 'customer_notification.dart';

/// Stable event identity, independent of refresh/restart and receipt file contents.
abstract final class BookingNotificationEvents {
  static List<CustomerNotification> create(
    LocalBooking booking,
    String owner,
    DateTime now, {
    Duration nearingThreshold = const Duration(minutes: 5),
  }) {
    final b = booking;
    if (!b.isHold) return [];
    final result = <CustomerNotification>[];
    void add(
      String event,
      String title,
      String body,
      DateTime time, {
      bool reminder = false,
    }) {
      result.add(
        CustomerNotification(
          id: event == 'saved' ? 'booking-${b.id}' : 'booking-${b.id}-$event',
          ownerId: owner,
          category: reminder
              ? NotificationCategory.reminder
              : NotificationCategory.booking,
          title: title,
          body: body,
          createdAt: time,
          reference: NotificationReference(
            NotificationDestination.booking,
            b.id,
          ),
          seeded: b.id.startsWith('DEV-'),
        ),
      );
    }

    add(
      'saved',
      'Mock booking saved locally',
      '${b.referenceId ?? 'A local booking'} is saved locally. View its current booking and payment status.',
      b.createdAt,
    );
    final remaining = b.remainingAt(now);
    if (b.awaitingPayment &&
        remaining > Duration.zero &&
        remaining <= nearingThreshold) {
      add(
        'nearing-expiry',
        'Reservation nearing expiration',
        'Submit your receipt before the original reservation deadline.',
        b.expiresAt!.subtract(nearingThreshold).isBefore(b.createdAt)
            ? b.createdAt
            : b.expiresAt!.subtract(nearingThreshold),
        reminder: true,
      );
    }
    if (b.bookingState == BookingState.expired) {
      add(
        'expired',
        'Reservation expired',
        'The temporary schedule hold was released. This booking remains in history.',
        b.closedAt ?? b.expiresAt!,
      );
    }
    if (b.receiptSubmittedAt != null) {
      add(
        'receipt-submitted',
        'Receipt submitted',
        'Awaiting payment verification. Receipt submission does not approve the booking.',
        b.receiptSubmittedAt!,
      );
    }
    if (b.paymentStatus == PaymentStatus.verified) {
      add(
        'payment-verified',
        'Payment verified',
        'Payment verification is recorded. Booking approval and pickup are separate staff events.',
        b.paymentReviewedAt!,
      );
    }
    if (b.paymentStatus == PaymentStatus.rejected) {
      add(
        'payment-rejected',
        'Payment rejected',
        b.publicRejectionReason ?? 'Contact the rental shop for assistance. No replacement booking was created.',
        b.paymentReviewedAt ?? b.closedAt ?? now,
      );
    }
    if (b.approvedAt != null) {
      add(
        'approved',
        'Booking approved',
        'Booking confirmed. Pickup still requires staff confirmation.',
        b.approvedAt!,
      );
    }
    if (b.bookingState == BookingState.rejected &&
        b.paymentStatus != PaymentStatus.rejected) {
      add(
        'rejected',
        'Booking rejected',
        b.publicRejectionReason ?? 'Contact the rental shop for assistance. No replacement booking was created.',
        b.closedAt ?? now,
      );
    }
    return result;
  }
}
