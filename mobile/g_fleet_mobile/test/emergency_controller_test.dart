import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/core/development/development_seed_controller.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/emergency/data/emergency_repository.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_controller.dart';

class FakeLocation implements PhoneLocationService {
  PhoneLocationResult result = const PhoneLocationResult(
    PhoneLocationStatus.unavailable,
  );
  Completer<PhoneLocationResult>? pending;
  int calls = 0;
  int cancellations = 0;
  @override
  Future<PhoneLocationResult> requestCurrentLocation() async {
    calls++;
    return pending == null ? result : pending!.future;
  }

  @override
  Future<bool> openAppSettings() async => false;
  @override
  Future<bool> openLocationSettings() async => false;
  @override
  void cancelPending() {
    cancellations++;
  }
}

class FailingEmergencyRepository implements EmergencyRepository {
  bool fail = true;
  int calls = 0;
  Completer<EmergencyRequest>? pending;
  @override
  Future<EmergencyRequest> save(EmergencyRequest request) async {
    calls++;
    if (fail) throw StateError('Local failure');
    return pending == null
        ? request.withState(LocalEmergencyState.savedLocally)
        : pending!.future;
  }
}

final testNow = DateTime(2026, 11, 27, 12);

class UncertainEmergencyRepository implements EmergencyRepository {
  final pending = Completer<EmergencyRequest>();
  final requests = <EmergencyRequest>[];
  @override
  Future<EmergencyRequest> save(EmergencyRequest request) {
    requests.add(request);
    if (requests.length == 1) return pending.future;
    if (requests.length == 2) return Future.error(StateError('Retry failed'));
    return pending.future;
  }
}

PhoneLocationFix fix({double latitude = 10, DateTime? at}) => PhoneLocationFix(
  latitude: latitude,
  longitude: 20,
  capturedAt: at ?? testNow,
  source: LocationSource.phone,
  accuracyMeters: 25,
);
EmergencyController controller({
  EmergencyRepository? repository,
  PhoneLocationService? service,
  bool Function()? active,
  bool Function()? local,
  bool Function(String)? bookingExists,
}) => EmergencyController(
  repository: repository ?? LocalEmergencyRepository(),
  locationService: service ?? FakeLocation(),
  customerReference: 'owner-a',
  isOwnerActive: active ?? () => true,
  canUseLocal: local ?? () => true,
  bookingExists: bookingExists ?? (_) => false,
  clock: () => testNow,
);

void main() {
  testWidgets(
    'timeout followed by ordinary error retains frozen payload and deduplicates late save',
    (tester) async {
      final repository = UncertainEmergencyRepository();
      final gps = FakeLocation()
        ..result = PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: fix(),
        );
      final c = controller(repository: repository, service: gps);
      addTearDown(c.dispose);
      c.setDescription('Original incident');
      await c.prepareLocation();
      final first = c.save();
      await tester.pump(const Duration(seconds: 16));
      await first;
      expect(c.saveTimedOut, isTrue);
      await c.save();
      expect(c.saveTimedOut, isTrue);
      c.setDescription('Changed after uncertain write');
      c.setCategory(AssistanceCategory.accident);
      await c.prepareLocation();
      expect(gps.calls, 1);
      expect(c.description, 'Original incident');
      repository.pending.complete(
        repository.requests.first.withState(LocalEmergencyState.savedLocally),
      );
      await c.save();
      expect(c.requests, hasLength(1));
      expect(c.requests.single.description, 'Original incident');
      expect(c.requests.single.location, same(gps.result.fix));
      expect(repository.requests.map((r) => r.id).toSet(), hasLength(1));
      expect(repository.requests.map((r) => r.description).toSet(), {
        'Original incident',
      });
    },
  );
  testWidgets('obsolete location timeout cannot cancel a newer request', (
    tester,
  ) async {
    final gps = FakeLocation()..pending = Completer<PhoneLocationResult>();
    final c = controller(service: gps);
    addTearDown(c.dispose);
    final oldRequest = c.prepareLocation();
    await tester.pump(const Duration(seconds: 10));
    c.cancelLocation();
    gps.pending = Completer<PhoneLocationResult>();
    final newerRequest = c.prepareLocation();
    await tester.pump(const Duration(seconds: 6));
    expect(await oldRequest, isFalse);
    expect(gps.cancellations, 1);
    expect(c.busy, isTrue);
    gps.pending!.complete(
      PhoneLocationResult(PhoneLocationStatus.available, fix: fix()),
    );
    await tester.pump();
    expect(await newerRequest, isTrue);
    expect(c.location.fix, isNotNull);
  });
  test('single-flight save and retry retain details and stable ID with fresh confirmed location', () async {
    final repository = FailingEmergencyRepository();
    final gps = FakeLocation();
    final c = controller(repository: repository, service: gps);
    addTearDown(c.dispose);
    c.setDescription('incident');
    c.setCategory(AssistanceCategory.accident);
    await c.prepareLocation();
    await c.save();
    final id = c.current!.id;
    expect(c.state, LocalEmergencyState.localSaveFailed);
    expect(c.description, 'incident');
    expect(c.current!.location, isNull);
    repository.fail = false;
    gps.result = PhoneLocationResult(PhoneLocationStatus.available, fix: fix());
    await c.prepareLocation();
    await Future.wait([c.save(), c.save()]);
    expect(c.current!.id, id);
    expect(c.current!.location, gps.result.fix);
    expect(c.current!.category, AssistanceCategory.accident);
    expect(c.requests.single.description, 'incident');
    await c.save();
    expect(repository.calls, 2);
  });
  test(
    'local booking is revalidated before save without requiring any booking',
    () async {
      var exists = true;
      final c = controller(bookingExists: (_) => exists);
      addTearDown(c.dispose);
      c.associateBooking('DEV-1');
      exists = false;
      await c.save();
      expect(c.current!.bookingReference, isNull);
    },
  );
  test(
    'owner invalidation suppresses delayed saves and hides records',
    () async {
      var active = true;
      final repository = FailingEmergencyRepository()
        ..fail = false
        ..pending = Completer();
      final c = controller(repository: repository, active: () => active);
      addTearDown(c.dispose);
      c.setDescription('private');
      final pending = c.save();
      await Future<void>.value();
      active = false;
      repository.pending!.complete(
        c.current!.withState(LocalEmergencyState.savedLocally),
      );
      await pending;
      expect(c.requests, isEmpty);
      expect(c.state, LocalEmergencyState.savingLocally);
    },
  );
  test('editing and new request cannot overwrite in-flight save', () async {
    final repository = FailingEmergencyRepository()
      ..fail = false
      ..pending = Completer();
    final c = controller(repository: repository);
    addTearDown(c.dispose);
    c.setDescription('submitted');
    final pending = c.save();
    await Future<void>.value();
    c.newRequest();
    c.setDescription('newer');
    expect(c.description, 'submitted');
    repository.pending!.complete(
      c.current!.withState(LocalEmergencyState.savedLocally),
    );
    await pending;
    c.newRequest();
    c.setDescription('newer');
    expect(c.description, 'newer');
    expect(c.state, LocalEmergencyState.draft);
  });
  test('backend identity may prepare but cannot save', () async {
    final c = controller(local: () => false);
    addTearDown(c.dispose);
    c.setDescription('prepare only');
    await c.prepareLocation();
    await c.save();
    expect(c.description, 'prepare only');
    expect(c.requests, isEmpty);
    expect(c.current, isNull);
  });
  test(
    'cancellation resets loading and rejects obsolete location completion',
    () async {
      final gps = FakeLocation()..pending = Completer();
      final c = controller(service: gps);
      addTearDown(c.dispose);
      var changes = 0;
      c.addListener(() => changes++);
      final pending = c.prepareLocation();
      c.cancelLocation();
      expect(c.busy, isFalse);
      expect(changes, 2);
      gps.pending!.complete(
        PhoneLocationResult(PhoneLocationStatus.available, fix: fix()),
      );
      expect(await pending, isFalse);
      expect(c.location.fix, isNull);
    },
  );
  test('invalid coordinates, future timestamps, and available without fix are rejected', () async {
    final gps = FakeLocation();
    final c = controller(service: gps);
    addTearDown(c.dispose);
    for (final result in [
      PhoneLocationResult(
        PhoneLocationStatus.available,
        fix: fix(latitude: 91),
      ),
      PhoneLocationResult(
        PhoneLocationStatus.available,
        fix: fix(at: testNow.add(const Duration(seconds: 1))),
      ),
      const PhoneLocationResult(PhoneLocationStatus.available),
    ]) {
      gps.result = result;
      await c.prepareLocation();
      expect(c.location.status, PhoneLocationStatus.error);
      expect(c.location.fix, isNull);
    }
    expect(
      fix(at: testNow.subtract(const Duration(minutes: 3))).isStale(testNow),
      isTrue,
    );
  });
  test('opted fixtures and Clear preserve manual records while removing fixture location', () async {
    final store = BookingStore();
    final visit = store.startVisit(developmentAllowed: () => true);
    final seed = DevelopmentSeedController(
      bookings: store,
      visitId: visit,
      referenceTime: testNow,
      canSeed: () => true,
    );
    final c = controller();
    addTearDown(() {
      c.dispose();
      seed.dispose();
      store.dispose();
    });
    c.applyDevelopment(seed);
    expect(c.requests, isEmpty);
    seed.selectEmergencyScenario(
      DevelopmentEmergencyScenario.fictionalAcknowledgment,
    );
    seed.load();
    c.applyDevelopment(seed);
    expect(c.requests.single.fictionalAcknowledgment, isTrue);
    await c.prepareLocation();
    expect(c.location.fix!.source, LocationSource.developmentFixture);
    await c.save();
    final manual = c.current!;
    seed.reset();
    c.applyDevelopment(seed);
    seed.clear();
    c.applyDevelopment(seed);
    expect(c.requests.single, manual);
    expect(manual.location, isNotNull);
    expect(c.location.fix, isNull);
  });
  test('SOS scenario change does not increment message revision', () {
    final store = BookingStore();
    final visit = store.startVisit(developmentAllowed: () => true);
    final seed = DevelopmentSeedController(
      bookings: store,
      visitId: visit,
      referenceTime: testNow,
      canSeed: () => true,
    );
    addTearDown(() {
      seed.dispose();
      store.dispose();
    });
    seed.load();
    final revision = seed.revision;
    final emergencyRevision = seed.emergencyRevision;
    seed.selectEmergencyScenario(DevelopmentEmergencyScenario.saved);
    expect(seed.revision, revision);
    expect(seed.emergencyRevision, emergencyRevision + 1);
  });
}
