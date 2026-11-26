import '../../home/data/sample_vehicles.dart';
import 'rental_pricing.dart';

/// Immutable local input, never a reservation or real customer record.
class BookingDraft {
  const BookingDraft({
    required this.vehicle,
    required this.pickup,
    required this.returnAt,
  });
  final SampleVehicle vehicle;
  final DateTime pickup;
  final DateTime returnAt;

  RentalQuote get quote =>
      RentalPricing.calculate(pickup, returnAt, vehicle.dailyRatePesos);
}
