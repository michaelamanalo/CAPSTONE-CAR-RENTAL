import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/tracking/domain/vehicle_tracking.dart';
import 'package:g_fleet_mobile/features/tracking/data/mock_tracking_repository.dart';

void main() {
  final now = DateTime.utc(2026, 11, 27, 12);
  final tracker = TrackerAssociation(
    trackerId: 'tracker-1',
    vehicleId: 'vehicle-1',
    providerId: 'mock',
    externalDeviceId: 'device-1',
    enabled: true,
  );
  TrackingFix fix(DateTime time) =>
      TrackingFix(latitude: 14, longitude: 121, reportedAt: time);
  test('Replacement retains vehicle identity and validates identifiers', () {
    final replacement = TrackerAssociation(
      trackerId: 'tracker-2',
      vehicleId: tracker.vehicleId,
      providerId: 'mock',
      externalDeviceId: 'device-2',
      enabled: true,
    );
    expect(replacement.vehicleId, tracker.vehicleId);
    expect(replacement.trackerId, isNot(tracker.trackerId));
    expect(
      () => TrackerAssociation(
        trackerId: '',
        vehicleId: 'v',
        providerId: 'p',
        externalDeviceId: 'd',
        enabled: true,
      ),
      throwsArgumentError,
    );
  });
  test('Coordinates reject nonfinite and out-of-range values', () {
    for (final speed in [-1.0, double.nan, double.infinity]) {
      expect(
        () => TrackingFix(
          latitude: 0,
          longitude: 0,
          reportedAt: now,
          speed: speed,
        ),
        throwsArgumentError,
      );
    }
    expect(fix(now.toLocal()).reportedAt.isUtc, isTrue);
    expect(fix(now.toLocal()).reportedAt, now);
    for (final coordinate in [double.nan, double.infinity, 91.0, -91.0]) {
      expect(
        () => TrackingFix(latitude: coordinate, longitude: 0, reportedAt: now),
        throwsArgumentError,
      );
    }
    expect(
      () => TrackingFix(latitude: 0, longitude: 181, reportedAt: now),
      throwsArgumentError,
    );
    expect(
      TrackingFix(latitude: -90, longitude: 180, reportedAt: now).speed,
      isNull,
    );
    expect(fix(now).ignition, isNull);
  });
  test(
    'Mock snapshots fixtures and rejects mismatched vehicle associations',
    () async {
      final record = VehicleTracking(
        association: tracker,
        fix: fix(now),
        availability: TrackingAvailability.available,
      );
      final fixtures = {'vehicle-1': record};
      final repo = MockTrackingRepository(fixtures);
      fixtures.clear();
      expect(await repo.getVehicleTracking('vehicle-1'), same(record));
      expect(
        () => MockTrackingRepository({'other': record}),
        throwsArgumentError,
      );
      expect(
        () => VehicleTracking(availability: TrackingAvailability.available),
        throwsArgumentError,
      );
      expect(
        () => VehicleTracking(
          availability: TrackingAvailability.notConfigured,
          association: tracker,
        ),
        throwsArgumentError,
      );
    },
  );
  test(
    'Freshness uses explicit time and handles boundary and future timestamps',
    () {
      final sample = fix(now);
      expect(
        sample.freshness(now, const Duration(minutes: 5)),
        DataFreshness.fresh,
      );
      expect(
        sample.freshness(
          now.add(const Duration(minutes: 5)),
          const Duration(minutes: 5),
        ),
        DataFreshness.fresh,
      );
      expect(
        sample.freshness(
          now.add(const Duration(minutes: 6)),
          const Duration(minutes: 5),
        ),
        DataFreshness.stale,
      );
      expect(
        sample.freshness(
          now.subtract(const Duration(seconds: 1)),
          const Duration(minutes: 5),
        ),
        DataFreshness.futureTimestamp,
      );
      expect(() => sample.freshness(now, Duration.zero), throwsArgumentError);
    },
  );
  test('Mock handles missing, disabled, unavailable and error states deterministically', () async {
    final repo = MockTrackingRepository({
      'vehicle-1': VehicleTracking(
        association: tracker,
        fix: fix(now),
        availability: TrackingAvailability.available,
        connectivity: ProviderConnectivity.online,
      ),
    });
    final found = await repo.getVehicleTracking('vehicle-1');
    expect(found.association?.vehicleId, 'vehicle-1');
    expect(found.fix?.reportedAt, now);
    expect(found.connectivity, ProviderConnectivity.online);
    final missing = await repo.getVehicleTracking('missing');
    expect(missing.availability, TrackingAvailability.notConfigured);
    expect(missing.fix, isNull);
    for (final state in [
      TrackingAvailability.disabled,
      TrackingAvailability.unavailable,
      TrackingAvailability.integrationError,
    ]) {
      final result = VehicleTracking(
        association: state == TrackingAvailability.disabled
            ? TrackerAssociation(
                trackerId: 'tracker-1',
                vehicleId: 'vehicle-1',
                providerId: 'mock',
                externalDeviceId: 'device-1',
                enabled: false,
              )
            : tracker,
        availability: state,
      );
      expect(result.fix, isNull);
      expect(result.connectivity, ProviderConnectivity.unknown);
    }
    expect(() => repo.getVehicleTracking(''), throwsArgumentError);
    expect(
      () => VehicleTracking(
        association: tracker,
        availability: TrackingAvailability.disabled,
      ),
      throwsArgumentError,
    );
  });
  test('Stale last-known location retains provider connectivity and optional telemetry', () {
    final result = VehicleTracking(
      association: tracker,
      availability: TrackingAvailability.unavailable,
      connectivity: ProviderConnectivity.unknown,
      fix: TrackingFix(
        latitude: 0,
        longitude: 0,
        reportedAt: now.subtract(const Duration(days: 1)),
        speed: 0,
        ignition: false,
      ),
    );
    expect(
      result.fix!.freshness(now, const Duration(minutes: 5)),
      DataFreshness.stale,
    );
    expect(result.connectivity, ProviderConnectivity.unknown);
    expect(result.fix!.speed, 0);
    expect(result.fix!.ignition, isFalse);
  });
}
