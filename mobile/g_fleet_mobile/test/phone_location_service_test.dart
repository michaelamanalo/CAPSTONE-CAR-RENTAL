import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:g_fleet_mobile/core/location/geolocator_phone_location_service.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';

class PlatformLocation extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requested = LocationPermission.denied;
  LocationAccuracyStatus accuracy = LocationAccuracyStatus.precise;
  int prompts = 0, acquisitions = 0, cancellations = 0;
  LocationSettings? settings;
  Completer<LocationPermission>? permissionGate;
  Completer<bool>? enabledGate;
  bool synchronousFix = false;
  late StreamController<Position> positions;
  @override
  Future<bool> isLocationServiceEnabled() async =>
      enabledGate == null ? enabled : enabledGate!.future;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    prompts++;
    return permissionGate == null ? requested : permissionGate!.future;
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async => accuracy;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    acquisitions++;
    settings = locationSettings;
    if (synchronousFix) {
      return ImmediateFixStream(() {
        cancellations++;
      });
    }
    positions = StreamController<Position>(
      onCancel: () {
        cancellations++;
      },
    );
    return positions.stream;
  }

  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}

class ImmediateFixStream extends Stream<Position> {
  ImmediateFixStream(this.cancelled);
  final void Function() cancelled;
  @override
  StreamSubscription<Position> listen(
    void Function(Position)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    onData?.call(position());
    return StreamController<Position>(onCancel: cancelled).stream
        .listen((_) {});
  }
}

Future<void> flush() => Future<void>.delayed(Duration.zero);
Position position({double latitude = 14, DateTime? capturedAt}) => Position(
  latitude: latitude,
  longitude: 121,
  timestamp: capturedAt ?? DateTime.now(),
  accuracy: 20,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  test('fresh foreground snapshot is reused without retimestamping after permission recheck', () async {
    final platform = PlatformLocation();
    GeolocatorPlatform.instance = platform;
    final captured = DateTime.utc(2026, 12, 2, 9);
    final service = GeolocatorPhoneLocationService(
      clock: () => captured.add(const Duration(seconds: 30)),
    );
    final first = service.requestCurrentLocation();
    await flush();
    platform.positions.add(position(capturedAt: captured));
    final result = await first;
    final reused = await service.requestCurrentLocation();
    expect(reused.fix, same(result.fix));
    expect(reused.fix!.capturedAt, captured);
    expect(platform.acquisitions, 1);
    platform.accuracy = LocationAccuracyStatus.reduced;
    final downgraded = service.requestCurrentLocation();
    await flush();
    platform.positions.add(position(latitude: 15, capturedAt: captured));
    final reduced = await downgraded;
    expect(reduced.fix!.approximate, isTrue);
    expect(reduced.fix!.latitude, 15);
    expect(reduced.fix, isNot(same(result.fix)));
    expect(platform.acquisitions, 2);
    platform.permission = LocationPermission.deniedForever;
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.permissionPermanentlyDenied,
    );
    expect(platform.acquisitions, 2);
  });
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late PlatformLocation platform;
  late GeolocatorPlatform original;
  late GeolocatorPhoneLocationService service;
  setUp(() {
    original = GeolocatorPlatform.instance;
    platform = PlatformLocation();
    GeolocatorPlatform.instance = platform;
    service = GeolocatorPhoneLocationService();
  });
  tearDown(() {
    service.cancelPending();
    GeolocatorPlatform.instance = original;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
  test('construction does not request permission or acquire', () {
    expect(platform.prompts, 0);
    expect(platform.acquisitions, 0);
  });
  test('synchronous first fix also cancels returned subscription', () async {
    platform.synchronousFix = true;
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.available,
    );
    await flush();
    expect(platform.cancellations, 1);
  });
  test('direct request while backgrounded cannot acquire', () async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.unavailable,
    );
    expect(platform.acquisitions, 0);
    expect(platform.prompts, 0);
  });
  test(
    'backgrounding during preflight completes without acquiring or recursion',
    () async {
      platform.enabledGate = Completer<bool>();
      final pending = service.requestCurrentLocation();
      await flush();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      platform.enabledGate!.complete(true);
      expect((await pending).status, PhoneLocationStatus.unavailable);
      expect(platform.prompts, 0);
      expect(platform.acquisitions, 0);
    },
  );
  test('disabled services never acquire', () async {
    platform.enabled = false;
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.servicesDisabled,
    );
    expect(platform.acquisitions, 0);
  });
  test('denial prompts once per visit and allows settings', () async {
    platform.permission = LocationPermission.denied;
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.permissionDenied,
    );
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.permissionDenied,
    );
    expect(platform.prompts, 1);
    expect(await service.openAppSettings(), isTrue);
    expect(await service.openLocationSettings(), isTrue);
  });
  test('permanent denial never prompts', () async {
    platform.permission = LocationPermission.deniedForever;
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.permissionPermanentlyDenied,
    );
    expect(platform.prompts, 0);
  });
  test('explicit retry observes permission changed in settings', () async {
    platform.permission = LocationPermission.denied;
    await service.requestCurrentLocation();
    platform.permission = LocationPermission.whileInUse;
    final retry = service.requestCurrentLocation();
    await flush();
    platform.positions.add(position());
    expect((await retry).status, PhoneLocationStatus.available);
    expect(platform.prompts, 1);
  });
  test('permission granted by user permits one fix', () async {
    platform.permission = LocationPermission.denied;
    platform.requested = LocationPermission.whileInUse;
    final pending = service.requestCurrentLocation();
    await flush();
    platform.positions.add(position());
    expect((await pending).fix!.approximate, isFalse);
    expect(platform.prompts, 1);
  });
  test(
    'one approximate fix cancels acquisition and retains metadata',
    () async {
      platform.accuracy = LocationAccuracyStatus.reduced;
      final pending = service.requestCurrentLocation();
      await flush();
      platform.positions.add(position());
      final result = await pending;
      expect(result.status, PhoneLocationStatus.available);
      expect(result.fix!.approximate, isTrue);
      expect(result.fix!.source, LocationSource.phone);
      expect(result.fix!.accuracyMeters, 20);
      expect(platform.cancellations, 1);
      final settings = platform.settings as AndroidSettings;
      expect(settings.foregroundNotificationConfig, isNull);
      expect(settings.maxUpdateAge, Duration.zero);
    },
  );
  test('concurrent request does not replace active acquisition', () async {
    final pending = service.requestCurrentLocation();
    await flush();
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.unavailable,
    );
    expect(platform.acquisitions, 1);
    platform.positions.add(position());
    expect((await pending).status, PhoneLocationStatus.available);
  });
  test('cancel stops native subscription and permits retry', () async {
    final pending = service.requestCurrentLocation();
    await flush();
    service.cancelPending();
    expect((await pending).status, PhoneLocationStatus.unavailable);
    await flush();
    expect(platform.cancellations, 1);
    final retry = service.requestCurrentLocation();
    await flush();
    platform.positions.add(position());
    expect((await retry).status, PhoneLocationStatus.available);
  });
  test('cancel during permission dialog prevents later acquisition', () async {
    platform.permission = LocationPermission.denied;
    platform.permissionGate = Completer<LocationPermission>();
    final pending = service.requestCurrentLocation();
    await flush();
    service.cancelPending();
    platform.permissionGate!.complete(LocationPermission.whileInUse);
    await pending;
    await flush();
    expect(platform.acquisitions, 0);
  });
  test(
    'obsolete preflight cannot acquire or cancel a replacement request',
    () async {
      platform.enabledGate = Completer<bool>();
      final obsolete = service.requestCurrentLocation();
      await flush();
      service.cancelPending();
      final gate = platform.enabledGate!;
      platform.enabledGate = null;
      final current = service.requestCurrentLocation();
      await flush();
      gate.complete(true);
      await obsolete;
      await flush();
      expect(platform.acquisitions, 1);
      expect(platform.cancellations, 0);
      platform.positions.add(position());
      expect((await current).status, PhoneLocationStatus.available);
    },
  );
  test('timeout cancels acquisition', () async {
    service = GeolocatorPhoneLocationService(
      timeout: const Duration(milliseconds: 10),
    );
    expect(
      (await service.requestCurrentLocation()).status,
      PhoneLocationStatus.timedOut,
    );
    expect(platform.cancellations, 1);
  });
  test('invalid coordinates are rejected', () async {
    final pending = service.requestCurrentLocation();
    await flush();
    platform.positions.add(position(latitude: 91));
    expect((await pending).status, PhoneLocationStatus.error);
    expect(platform.cancellations, 1);
  });
  test(
    'stale capture stays visibly stale rather than being retimestamped',
    () async {
      final old = DateTime.now().subtract(const Duration(minutes: 5));
      final pending = service.requestCurrentLocation();
      await flush();
      platform.positions.add(position(capturedAt: old));
      final result = await pending;
      expect(result.fix!.capturedAt, old);
      expect(result.fix!.isStale(DateTime.now()), isTrue);
    },
  );
  test('future timestamp and platform errors cancel safely', () async {
    final pending = service.requestCurrentLocation();
    await flush();
    platform.positions.add(
      position(capturedAt: DateTime.now().add(const Duration(days: 1))),
    );
    expect((await pending).status, PhoneLocationStatus.error);
    final retry = service.requestCurrentLocation();
    await flush();
    platform.positions.addError(StateError('unavailable'));
    expect((await retry).status, PhoneLocationStatus.error);
    expect(platform.cancellations, 2);
  });
}
