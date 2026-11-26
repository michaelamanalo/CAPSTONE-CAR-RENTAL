import 'vehicle_tracking.dart';

/// Future implementations call the authorized G-FLEET backend. The server
/// determines access from its session, independently of the requested vehicle ID.
/// Transport/auth failures must deny data and surface a sanitized error.
abstract interface class TrackingRepository {
  Future<VehicleTracking> getVehicleTracking(String vehicleId);
}
