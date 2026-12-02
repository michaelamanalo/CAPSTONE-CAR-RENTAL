import 'emergency_test.dart' show beginSos;
import 'customer_profile_test_support.dart';
import 'map_test_support.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/router/app_router.dart';
import 'package:g_fleet_mobile/app/theme/app_theme.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_scope.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';
import 'package:g_fleet_mobile/features/home/presentation/home_screen.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_screen.dart';

import 'booking_form_test.dart' show tapVisible;

class LocationFake implements PhoneLocationService {
  int calls = 0, cancels = 0, appSettings = 0, deviceSettings = 0;
  bool settingsResult = true;
  PhoneLocationResult result = const PhoneLocationResult(
    PhoneLocationStatus.permissionDenied,
  );
  Completer<PhoneLocationResult>? pending;
  @override
  Future<PhoneLocationResult> requestCurrentLocation() async {
    calls++;
    return pending == null ? result : await pending!.future;
  }

  @override
  void cancelPending() => cancels++;
  @override
  Future<bool> openAppSettings() async {
    appSettings++;
    return settingsResult;
  }

  @override
  Future<bool> openLocationSettings() async {
    deviceSettings++;
    return settingsResult;
  }
}

Future<void> mountHome(WidgetTester tester, LocationFake service) async {
  final store = BookingStore();
  addTearDown(store.dispose);
  await pumpMapWidget(
    tester,
    await withCompletedCustomerProfile(
      tester,
      BookingScope(
        store: store,
        child: MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          routes: {...AppRouter.routes}..remove('/'),
          home: HomeScreen(locationService: service),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapNavigationAction(WidgetTester tester, String label) async {
  await tapNavigationFinder(tester, find.text(label));
}

Future<void> tapNavigationFinder(WidgetTester tester, Finder target) async {
  final scroll = find
      .descendant(
        of: find.byType(NavigationScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  final position = tester.state<ScrollableState>(scroll).position;
  position.jumpTo(0);
  await tester.pumpAndSettle();
  for (var i = 0; i < 60 && target.hitTestable().evaluate().isEmpty; i++) {
    final above =
        target.evaluate().isNotEmpty && tester.getCenter(target).dy < 100;
    position.jumpTo(
      (position.pixels + (above ? -180 : 180)).clamp(
        0,
        position.maxScrollExtent,
      ),
    );
    await tester.pumpAndSettle();
  }
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target.hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('SOS confirmation attaches the exact local phone snapshot', (
    tester,
  ) async {
    final fix = PhoneLocationFix(
      latitude: 14.7,
      longitude: 121.2,
      capturedAt: DateTime.now(),
      source: LocationSource.phone,
      accuracyMeters: 18,
    );
    final service = LocationFake()
      ..result = PhoneLocationResult(PhoneLocationStatus.available, fix: fix);
    await mountHome(tester, service);
    await tester.tap(find.byTooltip('Emergency assistance'));
    await tester.pumpAndSettle();
    await beginSos(tester);
    await tapVisible(tester, find.text('Review request'));
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(
        of: dialog,
        matching: find.textContaining('Latitude: 14.7'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.text('Accuracy estimate: 18.0 m'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Save locally'));
    await tester.pumpAndSettle();
    final c = tester
        .widget<EmergencyScreen>(find.byType(EmergencyScreen))
        .controller;
    expect(c.requests.single.location, same(fix));
    expect(service.calls, 1);
    await pumpMapWidget(tester, const SizedBox());
    expect(c.requests, isEmpty);
  });

  testWidgets(
    'closing navigation rejects late GPS and new Home has no private snapshot',
    (tester) async {
      final service = LocationFake()
        ..pending = Completer<PhoneLocationResult>();
      await mountHome(tester, service);
      await tester.tap(find.byTooltip('Navigation'));
      await tester.pumpAndSettle();
      final c = tester
          .widget<NavigationScreen>(find.byType(NavigationScreen))
          .arguments
          .controller;
      final request = c.prepareLocation();
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(service.cancels, 1);
      service.pending?.complete(
        PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: PhoneLocationFix(
            latitude: 14,
            longitude: 120,
            capturedAt: DateTime.now(),
            source: LocationSource.phone,
          ),
        ),
      );
      expect(await request, isFalse);
      expect(c.location.fix, isNull);
      await pumpMapWidget(tester, const SizedBox());
      expect(c.isDisposed, isTrue);
      service.pending = Completer<PhoneLocationResult>();
      await mountHome(tester, service);
      await tester.tap(find.byTooltip('Navigation'));
      await tester.pumpAndSettle();
      final next = tester
          .widget<NavigationScreen>(find.byType(NavigationScreen))
          .arguments
          .controller;
      expect(next, isNot(same(c)));
      expect(next.location.fix, isNull);
      expect(service.calls, 2);
      service.pending?.complete(
        const PhoneLocationResult(PhoneLocationStatus.unavailable),
      );
      await tester.pump();
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'permanently denied guidance handles settings failure without auto retry',
    (tester) async {
      final service = LocationFake()
        ..result = const PhoneLocationResult(
          PhoneLocationStatus.permissionPermanentlyDenied,
        )
        ..settingsResult = false;
      await mountHome(tester, service);
      await tester.tap(find.byTooltip('Navigation'));
      await tester.pumpAndSettle();
      await tapNavigationAction(tester, 'Open app settings');
      expect(
        find.textContaining('Settings could not be opened.'),
        findsOneWidget,
      );
      expect(service.calls, 1);
      expect(service.appSettings, 1);
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'Home browsing never acquires GPS; navigation explicitly requests and retries',
    (tester) async {
      final service = LocationFake();
      await mountHome(tester, service);
      expect(service.calls, 0);
      await tester.tap(find.byTooltip('Navigation'));
      await tester.pumpAndSettle();
      expect(service.calls, 1);
      await tapNavigationAction(tester, 'Open app settings');
      expect(find.textContaining('Permission denied.'), findsOneWidget);
      expect(service.appSettings, 1);
      service.result = PhoneLocationResult(
        PhoneLocationStatus.available,
        fix: PhoneLocationFix(
          latitude: 14.5,
          longitude: 121,
          capturedAt: DateTime.now(),
          source: LocationSource.phone,
          accuracyMeters: 75,
          approximate: true,
        ),
      );
      await tapNavigationAction(tester, 'Use my location');
      expect(service.calls, 2);
      expect(find.textContaining('Latitude: 14.5'), findsOneWidget);
      expect(find.textContaining('Approximate location'), findsOneWidget);
      await tapNavigationAction(tester, 'Recenter map');
      expect(service.calls, 2);
      service.pending?.complete(
        const PhoneLocationResult(PhoneLocationStatus.unavailable),
      );
      await tester.pump();
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'SOS review captures snapshot locally and still confirms without GPS',
    (tester) async {
      final service = LocationFake();
      await mountHome(tester, service);
      await tester.tap(find.byTooltip('Emergency assistance'));
      await tester.pumpAndSettle();
      expect(service.calls, 0);
      await beginSos(tester);
      await tapVisible(tester, find.text('Review request'));
      expect(service.calls, 1);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Save locally'));
      await tester.pumpAndSettle();
      final c = tester
          .widget<EmergencyScreen>(find.byType(EmergencyScreen))
          .controller;
      expect(c.requests.single.location, isNull);
      expect(
        find.textContaining('Saved locally. No staff delivery.'),
        findsOneWidget,
      );
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'permission dialog inactivity survives but background cancels and resume does not acquire',
    (tester) async {
      final service = LocationFake()
        ..pending = Completer<PhoneLocationResult>();
      await mountHome(tester, service);
      await tester.tap(find.byTooltip('Navigation'));
      await tester.pumpAndSettle();
      final c = tester
          .widget<NavigationScreen>(find.byType(NavigationScreen))
          .arguments
          .controller;
      final request = c.prepareLocation();
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(c.locating, isTrue);
      expect(service.cancels, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(c.locating, isFalse);
      expect(service.cancels, 1);
      service.pending?.complete(
        PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: PhoneLocationFix(
            latitude: 14,
            longitude: 121,
            capturedAt: DateTime(2026),
            source: LocationSource.phone,
          ),
        ),
      );
      expect(await request, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(service.calls, 1);
      expect(c.location.fix, isNull);
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'settings guidance reachable at 320px/2x in ${brightness.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final service = LocationFake()
          ..result = const PhoneLocationResult(
            PhoneLocationStatus.servicesDisabled,
          );
        await mountHome(tester, service);
        await tester.tap(find.byTooltip('Navigation'));
        await tester.pumpAndSettle();
        await tapNavigationAction(tester, 'Open location settings');
        expect(service.deviceSettings, 1);
        expect(service.calls, 1);
        expect(tester.takeException(), isNull);
        await pumpMapWidget(tester, const SizedBox());
      },
    );
  }
}
