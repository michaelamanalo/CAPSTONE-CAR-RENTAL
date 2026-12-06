import 'dart:math';

import '../../home/data/sample_vehicles.dart';
import 'rental_pricing.dart';

/// Immutable local input, never a reservation or real customer record.
class BookingDraft {
  BookingDraft({
    required this.vehicle,
    required this.pickup,
    required this.returnAt,
    String? requestId,
  }) : requestId =
           requestId ??
           '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
  final String requestId;
  final SampleVehicle vehicle;
  final DateTime pickup;
  final DateTime returnAt;

  RentalQuote get quote =>
      RentalPricing.calculate(pickup, returnAt, vehicle.dailyRatePesos);
}
