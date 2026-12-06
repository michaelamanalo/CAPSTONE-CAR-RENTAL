import 'booking_draft.dart';
import 'rental_pricing.dart';

enum ReservationState { awaitingPayment, expired }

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
  });
  final String id;
  final BookingDraft draft;
  final RentalQuote quote;
  final DateTime createdAt;
  final String? customerId;
  final DateTime? expiresAt;
  final ReservationState state;
  bool get isHold => expiresAt != null;
  String get status => !isHold
      ? 'Local mock'
      : switch (state) {
          ReservationState.awaitingPayment => 'Awaiting payment',
          ReservationState.expired => 'Reservation expired',
        };
  bool blocksAt(DateTime now) =>
      isHold &&
      state == ReservationState.awaitingPayment &&
      now.isBefore(expiresAt!);
  Duration remainingAt(DateTime now) =>
      blocksAt(now) ? expiresAt!.difference(now) : Duration.zero;
  LocalBooking expired() => LocalBooking(
    id: id,
    draft: draft,
    quote: quote,
    createdAt: createdAt,
    customerId: customerId,
    expiresAt: expiresAt,
    state: ReservationState.expired,
  );
}
