enum LocationSource { phone, developmentFixture }

enum PhoneLocationStatus {
  unavailable,
  available,
  permissionRequired,
  permissionDenied,
  permissionPermanentlyDenied,
  servicesDisabled,
  timedOut,
  error,
}

final class PhoneLocationFix {
  const PhoneLocationFix({
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
    required this.source,
    this.accuracyMeters,
    this.approximate = false,
  });
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime capturedAt;
  final LocationSource source;
  final bool approximate;
  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      (accuracyMeters == null ||
          (accuracyMeters!.isFinite && accuracyMeters! >= 0));
  // Provisional engineering threshold, not a confirmed response policy.
  bool isStale(DateTime now, {Duration maxAge = const Duration(minutes: 2)}) =>
      !isValid ||
      capturedAt.isAfter(now) ||
      now.difference(capturedAt) > maxAge;
}

final class PhoneLocationResult {
  const PhoneLocationResult(this.status, {this.fix});
  final PhoneLocationStatus status;
  final PhoneLocationFix? fix;
}

abstract interface class PhoneLocationService {
  Future<PhoneLocationResult> requestCurrentLocation();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
  void cancelPending();
}

final class UnavailablePhoneLocationService implements PhoneLocationService {
  const UnavailablePhoneLocationService();
  @override
  Future<PhoneLocationResult> requestCurrentLocation() async =>
      const PhoneLocationResult(PhoneLocationStatus.unavailable);
  @override
  Future<bool> openAppSettings() async => false;
  @override
  Future<bool> openLocationSettings() async => false;
  @override
  void cancelPending() {}
}
