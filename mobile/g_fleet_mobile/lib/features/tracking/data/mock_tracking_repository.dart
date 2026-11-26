import '../domain/tracking_repository.dart';
import '../domain/vehicle_tracking.dart';

/// Explicit test fixtures only. This mock grants no production authorization.
final class MockTrackingRepository implements TrackingRepository {
  MockTrackingRepository(Map<String, VehicleTracking> records)
    : _records = Map.unmodifiable(records) {
    for (final entry in records.entries) {
      if (entry.key.trim().isEmpty ||
          (entry.value.association != null &&
              entry.value.association!.vehicleId != entry.key)) {
        throw ArgumentError('Fixture association must match its vehicle key.');
      }
    }
  }
  final Map<String, VehicleTracking> _records;

  @override
  Future<VehicleTracking> getVehicleTracking(String vehicleId) async {
    if (vehicleId.trim().isEmpty) {
      throw ArgumentError('Vehicle ID is required.');
    }
    return _records[vehicleId] ??
        VehicleTracking(availability: TrackingAvailability.notConfigured);
  }
}
