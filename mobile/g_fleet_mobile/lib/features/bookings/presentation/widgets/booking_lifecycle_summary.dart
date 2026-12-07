import 'package:flutter/material.dart';

import '../../domain/local_booking.dart';

class BookingLifecycleSummary extends StatelessWidget {
  const BookingLifecycleSummary({super.key, required this.booking});
  final LocalBooking booking;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Booking lifecycle: ${booking.bookingLabel}'),
      Text('Payment: ${booking.paymentLabel}'),
      if (booking.bookingState == BookingState.rejected &&
          booking.publicRejectionReason?.trim().isNotEmpty == true)
        Text('Reason: ${booking.publicRejectionReason!.trim()}'),
      if (booking.bookingState == BookingState.approved)
        const Text(
          'Pickup requires staff confirmation. The active rental countdown has not started.',
        ),
      if (booking.bookingState == BookingState.completed)
        const Text(
          'Rental completed by staff. The active rental countdown is stopped.',
        ),
      if (booking.bookingState == BookingState.cancelled)
        const Text(
          'Cancellation history retained. No automatic refund is implied.',
        ),
    ],
  );
}
