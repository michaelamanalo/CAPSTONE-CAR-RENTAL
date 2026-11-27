import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:g_fleet_mobile/core/development/development_seed_controller.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_controller.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_screen.dart';
import 'package:g_fleet_mobile/features/navigation/domain/navigation_models.dart';
import 'package:g_fleet_mobile/features/navigation/data/navigation_repository.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/widgets/illustrative_map.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_controller.dart';
import 'package:g_fleet_mobile/features/emergency/data/emergency_repository.dart';

import 'booking_form_test.dart' show tapVisible;
import 'home_screen_test.dart' show openHome, chooseTab;
import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'booking_details_test.dart' show openStoredBooking;
import 'phone_location_integration_test.dart'
    show tapNavigationAction, tapNavigationFinder;

class ControlledLocation implements PhoneLocationService {
  int calls = 0, cancels = 0;
  final pending = <Completer<PhoneLocationResult>>[];
  @override
  Future<PhoneLocationResult> requestCurrentLocation() {
    calls++;
    final c = Completer<PhoneLocationResult>();
    pending.add(c);
    return c.future;
  }

  @override
  void cancelPending() {
    cancels++;
  }

  @override
  Future<bool> openAppSettings() async => false;
  @override
  Future<bool> openLocationSettings() async => false;
}

Future<void> openNavigation(WidgetTester tester) async {
  await tester.pumpWidget(const GFleetApp());
  await tapVisible(tester, find.text('Continue'));
  await tester.tap(find.byTooltip('Navigation'));
  await tester.pumpAndSettle();
}

NavigationController currentNavigation(WidgetTester tester) => tester
    .widget<NavigationScreen>(find.byType(NavigationScreen))
    .arguments
    .controller;
void main() {
  final now = DateTime.utc(2026, 11, 27, 12);
  NavigationController create({
    PhoneLocationService? location,
    bool Function()? owner,
    bool Function()? development,
  }) => NavigationController(
    locationService: location ?? const UnavailablePhoneLocationService(),
    isOwnerActive: owner ?? () => true,
    canUseDevelopment: development ?? () => true,
    clock: () => now,
  );
  test('normal text remains unavailable and clear validates without GPS', () {
    final service = ControlledLocation();
    final c = create(location: service);
    c.search();
    expect(c.inputError, 'Enter a destination.');
    c.editInput('Real address');
    c.search();
    c.previewRoute();
    expect(c.route, isNull);
    expect(c.routeState, NavigationRouteState.serviceUnavailable);
    expect(c.destination, isNull);
    c.recenter();
    expect(service.calls, 0);
    c.clearDestination();
    expect(c.input, isEmpty);
    expect(c.inputError, isNull);
    c.selectDevelopmentDestination(
      LocalNavigationRepository.destinations.first,
    );
    expect(c.destination, isNull);
    c.dispose();
  });
  test('fixtures require explicit eligible seed, isolate revisions and preserve manual input', () {
    final store = BookingStore();
    final visit = store.startVisit(developmentAllowed: () => true);
    final seed = DevelopmentSeedController(
      bookings: store,
      visitId: visit,
      referenceTime: now,
      canSeed: () => true,
    );
    final c = create();
    c.applyDevelopment(seed);
    expect(c.developmentActive, isFalse);
    seed.selectNavigationScenario(DevelopmentNavigationScenario.routePreview);
    c.applyDevelopment(seed);
    expect(c.route, isNull);
    seed.load();
    c.applyDevelopment(seed);
    expect(c.route, isNotNull);
    expect(c.hasFreshLocation, isTrue);
    final revision = seed.navigationRevision;
    final emergencyRevision = seed.emergencyRevision;
    seed.selectNavigationScenario(
      DevelopmentNavigationScenario.locationAvailable,
    );
    expect(seed.emergencyRevision, emergencyRevision);
    expect(seed.navigationRevision, greaterThan(revision));
    c.editInput('Keep my text');
    c.applyDevelopment(seed);
    expect(c.input, 'Keep my text');
    seed.reset();
    c.applyDevelopment(seed);
    expect(c.input, 'Keep my text');
    c.selectDevelopmentDestination(LocalNavigationRepository.destinations.last);
    c.previewRoute();
    expect(c.route, isNotNull);
    c.editInput('Actual destination');
    expect(c.route, isNull);
    expect(c.destination, isNull);
    seed.clear();
    c.applyDevelopment(seed);
    expect(c.input, 'Actual destination');
    expect(c.developmentActive, isFalse);
    expect(c.location.fix, isNull);
    c.dispose();
    seed.dispose();
    store.dispose();
  });
  test(
    'all deterministic fixture scenarios and real identities remain isolated',
    () {
      final store = BookingStore();
      final visit = store.startVisit(developmentAllowed: () => true);
      final seed = DevelopmentSeedController(
        bookings: store,
        visitId: visit,
        referenceTime: now,
        canSeed: () => true,
      )..load();
      final c = create();
      final denied = create(development: () => false);
      for (final scenario in DevelopmentNavigationScenario.values) {
        seed.selectNavigationScenario(scenario);
        c.applyDevelopment(seed);
        denied.applyDevelopment(seed);
        expect(denied.developmentActive, isFalse);
        expect(denied.route, isNull);
        expect(denied.location.fix, isNull);
        if (scenario == DevelopmentNavigationScenario.integrationError) {
          expect(c.routeState, NavigationRouteState.integrationError);
        }
        if (scenario == DevelopmentNavigationScenario.routeUnavailable) {
          expect(c.routeState, NavigationRouteState.serviceUnavailable);
        }
      }
      seed.clear();
      c.applyDevelopment(seed);
      expect(c.routeState, NavigationRouteState.destinationNotSelected);
      c.dispose();
      denied.dispose();
      seed.dispose();
      store.dispose();
    },
  );
  testWidgets(
    'location availability, permissions, stale and invalid readings are separate from routes',
    (tester) async {
      final service = ControlledLocation();
      final c = create(location: service);
      for (final status in PhoneLocationStatus.values) {
        final operation = c.prepareLocation();
        expect(c.locating, isTrue);
        service.pending.last.complete(PhoneLocationResult(status));
        await operation;
        expect(
          c.location.status,
          status == PhoneLocationStatus.available
              ? PhoneLocationStatus.error
              : status,
        );
        expect(c.hasFreshLocation, isFalse);
        expect(c.route, isNull);
      }
      final operation = c.prepareLocation();
      service.pending.last.complete(
        PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: PhoneLocationFix(
            latitude: 14,
            longitude: 120,
            capturedAt: now.subtract(const Duration(minutes: 5)),
            source: LocationSource.phone,
          ),
        ),
      );
      await operation;
      expect(c.hasFreshLocation, isFalse);
      final invalid = c.prepareLocation();
      service.pending.last.complete(
        PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: PhoneLocationFix(
            latitude: 100,
            longitude: 120,
            capturedAt: now,
            source: LocationSource.phone,
          ),
        ),
      );
      await invalid;
      expect(c.location.status, PhoneLocationStatus.error);
      c.dispose();
    },
  );
  testWidgets(
    'contradictory results cannot expose coordinates or claim available',
    (tester) async {
      final service = ControlledLocation();
      final c = create(location: service);
      final fix = PhoneLocationFix(
        latitude: 14,
        longitude: 120,
        capturedAt: now,
        source: LocationSource.phone,
      );
      final first = c.prepareLocation();
      service.pending.last.complete(
        PhoneLocationResult(PhoneLocationStatus.permissionDenied, fix: fix),
      );
      await first;
      expect(c.location.fix, isNull);
      final second = c.prepareLocation();
      service.pending.last.complete(
        const PhoneLocationResult(PhoneLocationStatus.available),
      );
      await second;
      expect(c.location.status, PhoneLocationStatus.error);
      c.dispose();
    },
  );
  testWidgets(
    'seed replacement invalidates old location while idle SOS cannot cancel navigation',
    (tester) async {
      final service = ControlledLocation();
      final c = create(location: service);
      final emergency = EmergencyController(
        repository: LocalEmergencyRepository(),
        locationService: service,
        customerReference: 'test',
        isOwnerActive: () => true,
        canUseLocal: () => true,
        bookingExists: (_) => false,
      );
      final request = c.prepareLocation();
      emergency.cancelLocation();
      expect(service.cancels, 0);
      final store = BookingStore();
      final visit = store.startVisit(developmentAllowed: () => true);
      final seed = DevelopmentSeedController(
        bookings: store,
        visitId: visit,
        referenceTime: now,
        canSeed: () => true,
      );
      seed.selectNavigationScenario(
        DevelopmentNavigationScenario.locationAvailable,
      );
      seed.load();
      c.applyDevelopment(seed);
      expect(c.location.fix?.source, LocationSource.developmentFixture);
      service.pending.last.complete(
        const PhoneLocationResult(PhoneLocationStatus.permissionDenied),
      );
      expect(await request, isFalse);
      expect(c.location.fix?.source, LocationSource.developmentFixture);
      emergency.dispose();
      c.dispose();
      seed.dispose();
      store.dispose();
    },
  );
  testWidgets(
    'obsolete navigation timeout cannot cancel newer shared request',
    (tester) async {
      final service = ControlledLocation();
      final c = create(location: service);
      final old = c.prepareLocation();
      await tester.pump(const Duration(seconds: 5));
      c.cancelLocation();
      final newer = c.prepareLocation();
      final cancels = service.cancels;
      await tester.pump(const Duration(seconds: 10));
      expect(await old, isFalse);
      expect(service.cancels, cancels);
      expect(c.locating, isTrue);
      service.pending.last.complete(
        const PhoneLocationResult(PhoneLocationStatus.permissionDenied),
      );
      expect(await newer, isTrue);
      expect(c.location.status, PhoneLocationStatus.permissionDenied);
      c.dispose();
    },
  );
  testWidgets(
    'owner changes and lifecycle cancellation reject pending readings',
    (tester) async {
      var owner = true;
      final service = ControlledLocation();
      final c = create(location: service, owner: () => owner);
      final pending = c.prepareLocation();
      owner = false;
      service.pending.last.complete(
        const PhoneLocationResult(PhoneLocationStatus.available),
      );
      expect(await pending, isFalse);
      expect(c.location.status, PhoneLocationStatus.unavailable);
      c.dispose();
      expect(c.active, isFalse);
    },
  );
  testWidgets('Home exposes navigation preparation', (tester) async {
    await tester.pumpWidget(const GFleetApp());
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Navigation'), findsOneWidget);
    await tester.tap(find.byTooltip('Navigation'));
    await tester.pumpAndSettle();
    expect(find.text('Illustrative map — not geographic'), findsOneWidget);
  });
  testWidgets(
    'fixture route is visibly fictional and lifecycle cancels only pending navigation',
    (tester) async {
      final service = ControlledLocation();
      final c = create(location: service);
      final emergency = EmergencyController(
        repository: LocalEmergencyRepository(),
        locationService: service,
        customerReference: 'test',
        isOwnerActive: () => true,
        canUseLocal: () => true,
        bookingExists: (_) => false,
      );
      final store = BookingStore();
      final visit = store.startVisit(developmentAllowed: () => true);
      final seed = DevelopmentSeedController(
        bookings: store,
        visitId: visit,
        referenceTime: now,
        canSeed: () => true,
      );
      seed.selectNavigationScenario(DevelopmentNavigationScenario.routePreview);
      seed.load();
      c.applyDevelopment(seed);
      await tester.pumpWidget(
        MaterialApp(
          home: NavigationScreen(
            arguments: NavigationRouteArguments(c, emergency),
          ),
        ),
      );
      expect(
        tester.widget<IllustrativeMap>(find.byType(IllustrativeMap)).showRoute,
        isTrue,
      );
      await tester.scrollUntilVisible(
        find.text('Fictional example: 2 km'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Fictional example: 8 min'), findsOneWidget);
      final request = c.prepareLocation();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(c.locating, isFalse);
      expect(service.cancels, 1);
      service.pending.last.complete(
        const PhoneLocationResult(PhoneLocationStatus.permissionDenied),
      );
      expect(await request, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      emergency.dispose();
      seed.dispose();
      store.dispose();
    },
  );
  testWidgets(
    'input validation, clear, recenter and SOS return preserve state',
    (tester) async {
      await openNavigation(tester);
      expect(find.byType(IllustrativeMap), findsOneWidget);
      await tapNavigationAction(tester, 'Search destination');
      expect(find.text('Enter a destination.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'A real address');
      await tapNavigationAction(tester, 'Search destination');
      expect(
        find.text('Real destination search is not configured.'),
        findsOneWidget,
      );
      await tapNavigationAction(tester, 'Preview route');
      expect(find.textContaining('Route service unavailable.'), findsOneWidget);
      await tapNavigationAction(tester, 'Recenter illustration');
      expect(currentNavigation(tester).recenterRevision, 1);
      await tapNavigationAction(tester, 'Emergency assistance');
      expect(find.byType(EmergencyScreen), findsOneWidget);
      final emergency = tester
          .widget<EmergencyScreen>(find.byType(EmergencyScreen))
          .controller;
      expect(emergency.requests, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(currentNavigation(tester).input, 'A real address');
      expect(currentNavigation(tester).recenterRevision, 1);
      await tapNavigationFinder(tester, find.byTooltip('Clear destination'));
      expect(currentNavigation(tester).input, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );
  testWidgets(
    'booking details opens navigation with same graph and optional local reference',
    (tester) async {
      await openHome(tester);
      final store = currentStore(tester);
      store.confirm(exampleDraft(), visitId: store.visitId);
      await chooseTab(tester, 'Bookings');
      await openStoredBooking(tester, store.bookings.single.id);
      await tapVisible(tester, find.text('Open navigation'));
      final args = tester
          .widget<NavigationScreen>(find.byType(NavigationScreen))
          .arguments;
      expect(args.bookingReference, store.bookings.single.id);
      expect(
        args.controller.locationService,
        same(args.emergency.locationService),
      );
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets('navigation fits 320px with 2x text in ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await openNavigation(tester);
      expect(
        Theme.of(tester.element(find.byType(NavigationScreen))).brightness,
        brightness,
      );
      final pageScroll = find
          .descendant(
            of: find.byType(NavigationScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Preview route'),
        300,
        scrollable: pageScroll,
      );
      await tapVisible(tester, find.text('Preview route'));
      await tester.scrollUntilVisible(
        find.text('Emergency assistance'),
        300,
        scrollable: pageScroll,
      );
      await tapVisible(tester, find.text('Emergency assistance'));
      expect(tester.takeException(), isNull);
    });
  }
}
