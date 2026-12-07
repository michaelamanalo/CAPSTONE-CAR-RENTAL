import 'customer_profile_test_support.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';

import 'home_screen_test.dart' show openHome, chooseTab;
import 'booking_form_test.dart' show tapVisible;
import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'booking_details_test.dart' show openStoredBooking;
import 'emergency_controller_test.dart' show controller, FakeLocation, fix;

final description = find.byKey(const Key('emergency-description'));
Future<void> beginSos(
  WidgetTester tester, {
  String incident = 'Vehicle breakdown',
}) async {
  await tapVisible(tester, find.text('SOS'));
  await tapVisible(tester, find.text(incident));
}

Future<void> review(WidgetTester tester) async =>
    tapVisible(tester, find.text('Review request'));

void main() {
  testWidgets('Home provides general emergency preparation without a booking', (
    tester,
  ) async {
    await openHome(tester);
    await tester.tap(find.byTooltip('Emergency assistance'));
    await tester.pumpAndSettle();
    expect(find.text('Emergency assistance'), findsOneWidget);
    expect(
      find.textContaining('No staff or emergency services are contacted'),
      findsOneWidget,
    );
    expect(find.text('SOS'), findsOneWidget);
    expect(description, findsNothing);
    expect(find.text('What happened?'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });
  testWidgets(
    'friendly incident, optional description, confirmation cancel and rapid callbacks are safe',
    (tester) async {
      await openHome(tester);
      await tester.tap(find.byTooltip('Emergency assistance'));
      await tester.pumpAndSettle();
      await beginSos(tester, incident: 'Accident');
      await tester.enterText(description, 'Tyre issue');
      await review(tester);
      final c = tester
          .widget<EmergencyScreen>(find.byType(EmergencyScreen))
          .controller;
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Tyre issue'), findsWidgets);
      final cancel = tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
          .onPressed!;
      cancel();
      cancel();
      await tester.pumpAndSettle();
      expect(c.requests, isEmpty);
      expect(
        tester.widget<TextField>(description).controller!.text,
        'Tyre issue',
      );
      await review(tester);
      final save = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Save locally'),
          )
          .onPressed!;
      save();
      save();
      await tester.pumpAndSettle();
      expect(c.requests, hasLength(1));
      expect(c.current!.category, AssistanceCategory.accident);
      expect(c.current!.description, 'Tyre issue');
      expect(c.current!.referenceId, 'SGT-SOS-00002');
      expect(find.text('SOS reference: SGT-SOS-00002'), findsOneWidget);
      expect(find.text('Saved locally. No staff delivery.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );
  testWidgets(
    'Booking Details opens same controller with legitimate local reference',
    (tester) async {
      await openHome(tester);
      final store = currentStore(tester);
      await store.confirm(exampleDraft(), visitId: store.visitId);
      await chooseTab(tester, 'Bookings');
      await openStoredBooking(tester, 'MOCK-000001');
      await tapVisible(tester, find.text('Emergency assistance'));
      expect(find.text('Booking reference: SGT-Booking-00005'), findsOneWidget);
      await beginSos(tester);
      await review(tester);
      expect(find.text('Booking reference: SGT-Booking-00005'), findsWidgets);
      await tester.tap(find.text('Save locally'));
      await tester.pumpAndSettle();
      final c = tester
          .widget<EmergencyScreen>(find.byType(EmergencyScreen))
          .controller;
      expect(c.current!.bookingReference, 'MOCK-000001');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Booking details'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'stale snapshot is labeled and unavailable can still save after SOS',
    (tester) async {
      final gps = FakeLocation()
        ..result = PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: fix(),
        );
      final c = controller(service: gps);
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(home: EmergencyScreen(controller: c)),
      );
      await beginSos(tester);
      expect(find.textContaining('Latitude: 10.0'), findsOneWidget);
      expect(find.textContaining('Accuracy estimate: 25.0'), findsOneWidget);
      expect(find.textContaining('stale'), findsOneWidget);
      gps.result = const PhoneLocationResult(PhoneLocationStatus.unavailable);
      await tapVisible(tester, find.text('Use my location'));
      await review(tester);
      expect(find.textContaining('You can continue without GPS'), findsWidgets);
      await tester.tap(find.text('Save locally'));
      await tester.pumpAndSettle();
      expect(c.current!.location, isNull);
    },
  );
  testWidgets(
    'owner switch clears drafts and backend outage retains submission restriction',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        identity: const CustomerIdentity('local-a', isBackend: false),
      );
      await tester.pumpWidget(
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: repo,
        ),
      );
      await tester.pumpAndSettle();
      await enterCustomerHome(tester);
      await tester.tap(find.byTooltip('Emergency assistance'));
      await tester.pumpAndSettle();
      await beginSos(tester);
      await tester.enterText(description, 'private emergency');
      repo.emit(const CustomerIdentity('local-b', isBackend: false));
      await tester.pumpAndSettle();
      expect(find.byType(EmergencyScreen), findsNothing);
      await enterCustomerHome(tester);
      await tester.tap(find.byTooltip('Emergency assistance'));
      await tester.pumpAndSettle();
      await beginSos(tester);
      expect(tester.widget<TextField>(description).controller!.text, isEmpty);
      repo.emit(const CustomerIdentity('real-customer', isBackend: true));
      await tester.pumpAndSettle();
      await enterCustomerHome(tester);
      await tester.tap(find.byTooltip('Emergency assistance'));
      await tester.pumpAndSettle();
      expect(find.text(unavailableEmergencyNotice), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'SOS'))
            .onPressed,
        isNull,
      );
      repo.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.text('Customer access required'), findsOneWidget);
      expect(find.byType(EmergencyScreen), findsNothing);
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'SOS picker and confirmation fit 320px at 2x text in ${brightness.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpWidget(
          const GFleetApp(profileRepository: CompletedCustomerProfiles()),
        );
        await enterCustomerHome(tester);
        await tester.tap(find.byTooltip('Emergency assistance'));
        await tester.pumpAndSettle();
        await beginSos(tester, incident: 'Medical emergency');
        await tester.ensureVisible(description);
        await tester.enterText(description, 'Optional details');
        await review(tester);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tapVisible(tester, find.text('Cancel'));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
