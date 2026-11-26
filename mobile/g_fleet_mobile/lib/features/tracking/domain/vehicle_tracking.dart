enum TrackingAvailability {
  notConfigured,
  disabled,
  unavailable,
  available,
  integrationError,
}

enum ProviderConnectivity { unknown, online, offline }

enum DataFreshness { fresh, stale, futureTimestamp }

void _requireId(String value) {
  if (value.trim().isEmpty) throw ArgumentError('An identifier is required.');
}

/// Association metadata only. Secrets belong to server-side secret storage.
final class TrackerAssociation {
  TrackerAssociation({
    required this.trackerId,
    required this.vehicleId,
    required this.providerId,
    required this.externalDeviceId,
    required this.enabled,
  }) {
    for (final id in [trackerId, vehicleId, providerId, externalDeviceId]) {
      _requireId(id);
    }
  }
  final String trackerId;
  final String vehicleId;
  final String providerId;
  final String externalDeviceId;
  final bool enabled;
}

/// Normalized WGS84 location. Speed, when supplied, is metres per second.
final class TrackingFix {
  TrackingFix({
    required this.latitude,
    required this.longitude,
    required DateTime reportedAt,
    this.speed,
    this.ignition,
  }) : reportedAt = reportedAt.toUtc() {
    if (!latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180) {
      throw ArgumentError('Coordinates must be valid WGS84 degrees.');
    }
    if (speed != null && (!speed!.isFinite || speed! < 0)) {
      throw ArgumentError('Speed must be finite and nonnegative.');
    }
  }
  final double latitude;
  final double longitude;
  final DateTime reportedAt;
  final double? speed;
  final bool? ignition;

  DataFreshness freshness(DateTime now, Duration staleAfter) {
    if (staleAfter <= Duration.zero) {
      throw ArgumentError('Freshness threshold must be positive.');
    }
    final age = now.toUtc().difference(reportedAt);
    if (age.isNegative) return DataFreshness.futureTimestamp;
    return age > staleAfter ? DataFreshness.stale : DataFreshness.fresh;
  }
}

/// Availability describes retrieval. A fix can remain as last-known data when
/// retrieval is unavailable. Connectivity is only provider-reported.
final class VehicleTracking {
  VehicleTracking({
    this.association,
    this.fix,
    required this.availability,
    this.connectivity = ProviderConnectivity.unknown,
  }) {
    if (association != null &&
        ((availability == TrackingAvailability.disabled) !=
            !association!.enabled)) {
      throw ArgumentError('Disabled availability must match the association.');
    }
    if (availability == TrackingAvailability.notConfigured &&
        (association != null || fix != null)) {
      throw ArgumentError('Unconfigured vehicles cannot have tracker data.');
    }
    if (availability != TrackingAvailability.notConfigured &&
        association == null) {
      throw ArgumentError('Configured tracking requires an association.');
    }
    if (availability == TrackingAvailability.available &&
        (fix == null || !association!.enabled)) {
      throw ArgumentError(
        'Available tracking needs an enabled tracker and fix.',
      );
    }
  }
  final TrackerAssociation? association;
  final TrackingFix? fix;
  final TrackingAvailability availability;
  final ProviderConnectivity connectivity;
}
