import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_controller.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_screen.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/widgets/current_phone_map.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';

import 'emergency_controller_test.dart' show controller;
import 'phone_location_integration_test.dart' show LocationFake;
import 'map_test_support.dart';
import 'booking_form_test.dart' show tapVisible;

void main() {
  testWidgets('paused map defers changed snapshot camera until visible again', (
    tester,
  ) async {
    final gps = LocationFake();
    final nav = NavigationController(
      locationService: gps,
      isOwnerActive: () => true,
      canUseDevelopment: () => false,
    );
    addTearDown(nav.dispose);
    bool active = true;
    late StateSetter setHost;
    await pumpMapWidget(
      tester,
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            setHost = setState;
            return Scaffold(
              body: ListenableBuilder(
                listenable: nav,
                builder: (_, _) =>
                    CurrentPhoneMap(controller: nav, active: active),
              ),
            );
          },
        ),
      ),
    );
    gps.result = PhoneLocationResult(
      PhoneLocationStatus.available,
      fix: PhoneLocationFix(
        latitude: 14,
        longitude: 121,
        capturedAt: DateTime.now(),
        source: LocationSource.phone,
      ),
    );
    await nav.prepareLocation();
    await tester.pumpAndSettle();
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    expect(map.camera.center.latitude, closeTo(14, .00001));
    setHost(() => active = false);
    await tester.pumpAndSettle();
    gps.result = PhoneLocationResult(
      PhoneLocationStatus.available,
      fix: PhoneLocationFix(
        latitude: 15,
        longitude: 122,
        capturedAt: DateTime.now(),
        source: LocationSource.phone,
      ),
    );
    await nav.prepareLocation();
    await tester.pumpAndSettle();
    expect(map.camera.center.latitude, closeTo(14, .00001));
    setHost(() => active = true);
    await tester.pumpAndSettle();
    expect(map.camera.center.latitude, closeTo(15, .00001));
    expect(map.camera.center.longitude, closeTo(122, .00001));
    await pumpMapWidget(tester, const SizedBox());
  });
  testWidgets(
    'real map camera and marker use exact fresh phone coordinates; recenter restores view',
    (tester) async {
      final gps = LocationFake()
        ..result = PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: PhoneLocationFix(
            latitude: 14.7,
            longitude: 121.2,
            capturedAt: DateTime.now(),
            source: LocationSource.phone,
            accuracyMeters: 30,
          ),
        );
      final nav = NavigationController(
        locationService: gps,
        isOwnerActive: () => true,
        canUseDevelopment: () => false,
      );
      final emergency = controller(service: gps);
      addTearDown(nav.dispose);
      addTearDown(emergency.dispose);
      await pumpMapWidget(
        tester,
        MaterialApp(
          home: NavigationScreen(
            arguments: NavigationRouteArguments(nav, emergency),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final map = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!;
      expect(map.camera.center.latitude, closeTo(14.7, 0.00001));
      expect(map.camera.center.longitude, closeTo(121.2, 0.00001));
      final marker = tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .single;
      expect(marker.point.latitude, 14.7);
      expect(marker.point.longitude, 121.2);
      await tester.drag(find.byType(FlutterMap), const Offset(60, 50));
      await tester.pumpAndSettle();
      expect(map.camera.center.latitude, isNot(closeTo(14.7, 0.00001)));
      nav.recenter();
      await tester.pumpAndSettle();
      expect(map.camera.center.latitude, closeTo(14.7, 0.00001));
      expect(gps.calls, 1);
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'background detaches tiles and resume creates fresh provider without GPS prompt loop',
    (tester) async {
      final gps = LocationFake();
      final nav = NavigationController(
        locationService: gps,
        isOwnerActive: () => true,
        canUseDevelopment: () => false,
      );
      final emergency = controller(service: gps);
      final providers = <MemoryTileProvider>[];
      addTearDown(nav.dispose);
      addTearDown(emergency.dispose);
      await tester.pumpWidget(
        MapTileProviderScope(
          create: () {
            final provider = MemoryTileProvider();
            providers.add(provider);
            return provider;
          },
          child: MaterialApp(
            home: NavigationScreen(
              arguments: NavigationRouteArguments(nav, emergency),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(providers, hasLength(1));
      expect(providers.single.requests, greaterThan(0));
      final oldError = tester
          .widget<TileLayer>(find.byType(TileLayer))
          .errorTileCallback!;
      final errorTile = TileImage(
        vsync: tester,
        coordinates: const TileCoordinates(0, 0, 2),
        imageProvider: MemoryImage(TileProvider.transparentImage),
        onLoadComplete: (_) {},
        onLoadError: (_, _, _) {},
        tileDisplay: const TileDisplay.instantaneous(),
        errorImage: null,
        cancelLoading: Completer<void>(),
      );
      addTearDown(errorTile.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pumpAndSettle();
      expect(providers.first.disposed, isTrue);
      expect(providers.first.disposals, 1);
      final requests = providers.first.requests;
      await tester.pump(const Duration(seconds: 1));
      expect(providers.first.requests, requests);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(providers, hasLength(2));
      expect(find.byType(TileLayer), findsOneWidget);
      expect(gps.calls, 1);
      oldError(errorTile, StateError('obsolete tile'), null);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Map tiles unavailable.'), findsNothing);
      final currentError = tester
          .widget<TileLayer>(find.byType(TileLayer))
          .errorTileCallback!;
      currentError(errorTile, StateError('current tile'), null);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Map tiles unavailable.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(providers.last.disposed, isTrue);
      expect(providers.every((provider) => provider.disposals == 1), isTrue);
    },
  );

  testWidgets(
    'background during SOS capture rejects late completion; confirmation cannot save after pause',
    (tester) async {
      final gps = LocationFake()..pending = Completer<PhoneLocationResult>();
      final emergency = controller(service: gps);
      addTearDown(emergency.dispose);
      await tester.pumpWidget(
        MaterialApp(home: EmergencyScreen(controller: emergency)),
      );
      await tester.tap(find.text('SOS'));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      gps.pending!.complete(
        const PhoneLocationResult(PhoneLocationStatus.unavailable),
      );
      await tester.pumpAndSettle();
      expect(find.text('What happened?'), findsNothing);
      expect(gps.cancels, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      gps.pending = null;
      await tapVisible(tester, find.text('SOS'));
      await tapVisible(tester, find.text('Other'));
      await tapVisible(tester, find.text('Review request'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(find.text('Save locally'));
      await tester.pumpAndSettle();
      expect(emergency.requests, isEmpty);
      expect(find.byType(EmergencyScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
