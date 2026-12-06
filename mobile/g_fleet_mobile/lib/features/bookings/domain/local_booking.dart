import 'booking_draft.dart';
import 'rental_pricing.dart';

enum ReservationState { awaitingPayment, awaitingVerification, expired }

enum PaymentStatus { notSubmitted, submitted }

/// A private application file reference, never an external picker path.
class ReceiptAttachment {
  const ReceiptAttachment({required this.fileName, required this.byteLength});
  final String fileName;
  final int byteLength;
}

/// A local prototype hold; never proof of payment or staff approval.
class LocalBooking {
  const LocalBooking({
    required this.id,
    required this.draft,
    required this.quote,
    required this.createdAt,
    this.customerId,
    this.expiresAt,
    this.state = ReservationState.awaitingPayment,
    this.receipt,
    this.receiptSubmittedAt,
  });
  final String id;
  final BookingDraft draft;
  final RentalQuote quote;
  final DateTime createdAt;
  final String? customerId;
  final DateTime? expiresAt;
  final ReservationState state;
  final ReceiptAttachment? receipt;
  final DateTime? receiptSubmittedAt;
  PaymentStatus get paymentStatus => receiptSubmittedAt == null
      ? PaymentStatus.notSubmitted
      : PaymentStatus.submitted;
  bool get isHold => expiresAt != null;
  String get status => !isHold
      ? 'Local mock'
      : switch (state) {
          ReservationState.awaitingPayment => 'Awaiting payment',
          ReservationState.awaitingVerification =>
            'Awaiting payment verification',
          ReservationState.expired => 'Reservation expired',
        };
  bool blocksAt(DateTime now) =>
      isHold &&
      (state == ReservationState.awaitingVerification ||
          (state == ReservationState.awaitingPayment &&
              now.isBefore(expiresAt!)));
  Duration remainingAt(DateTime now) =>
      state == ReservationState.awaitingPayment && blocksAt(now)
      ? expiresAt!.difference(now)
      : Duration.zero;
  LocalBooking withReceipt(ReceiptAttachment? value, {DateTime? submittedAt}) =>
      LocalBooking(
        id: id,
        draft: draft,
        quote: quote,
        createdAt: createdAt,
        customerId: customerId,
        expiresAt: expiresAt,
        state: submittedAt == null
            ? state
            : ReservationState.awaitingVerification,
        receipt: value,
        receiptSubmittedAt: submittedAt,
      );
  LocalBooking expired() => LocalBooking(
    id: id,
    draft: draft,
    quote: quote,
    createdAt: createdAt,
    customerId: customerId,
    expiresAt: expiresAt,
    state: ReservationState.expired,
    receipt: receipt,
  );
}
