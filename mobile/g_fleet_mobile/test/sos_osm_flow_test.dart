import 'map_test_support.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_controller.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_screen.dart';

import 'emergency_controller_test.dart' show controller;
import 'phone_location_integration_test.dart' show LocationFake;
import 'booking_form_test.dart' show tapVisible;

void main() {
  testWidgets(
    'SOS captures once before friendly incident selection and local review',
    (tester) async {
      final fix = PhoneLocationFix(
        latitude: 14.6,
        longitude: 121,
        capturedAt: DateTime(2026, 11, 27, 12),
        source: LocationSource.phone,
        accuracyMeters: 20,
      );
      final gps = LocationFake()
        ..result = PhoneLocationResult(PhoneLocationStatus.available, fix: fix);
      final c = controller(service: gps);
      addTearDown(c.dispose);
      await pumpMapWidget(
        tester,
        MaterialApp(home: EmergencyScreen(controller: c)),
      );
      expect(find.byKey(const Key('emergency-description')), findsNothing);
      expect(gps.calls, 0);
      await tapVisible(tester, find.text('SOS'));
      expect(gps.calls, 1);
      expect(find.text('What happened?'), findsOneWidget);
      expect(find.text('Flat tire'), findsOneWidget);
      await tester.tap(find.text('Flat tire'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Review request'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Flat tire'), findsWidgets);
      expect(find.textContaining('Accuracy estimate: 20.0 m'), findsWidgets);
      await tester.tap(find.text('Save locally'));
      await tester.pumpAndSettle();
      expect(c.requests.single.location, same(fix));
      expect(gps.calls, 1);
      expect(find.text('Saved locally. No staff delivery.'), findsOneWidget);
    },
  );

  testWidgets(
    'map entry automatically acquires without inventing fallback coordinates',
    (tester) async {
      final gps = LocationFake();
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
      expect(gps.calls, 1);
      expect(find.textContaining('OpenStreetMap'), findsWidgets);
      expect(
        find.text('Default world view — no current phone location.'),
        findsOneWidget,
      );
      expect(nav.location.fix, isNull);
    },
  );
}
