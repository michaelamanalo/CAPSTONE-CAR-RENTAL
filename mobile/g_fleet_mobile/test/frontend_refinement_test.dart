import 'customer_profile_test_support.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/core/development/development_tools.dart';
import 'package:g_fleet_mobile/core/location/location_preview.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/features/auth/presentation/login_screen.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_details_screen.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_form_screen.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/widgets/booking_card.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_controller.dart';
import 'package:g_fleet_mobile/features/home/data/sample_vehicles.dart';
import 'package:g_fleet_mobile/features/home/presentation/home_screen.dart';
import 'package:g_fleet_mobile/features/home/presentation/widgets/vehicle_dashboard.dart';
import 'package:g_fleet_mobile/features/messages/presentation/chat_screen.dart';
import 'package:g_fleet_mobile/features/messages/presentation/messaging_controller.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_screen.dart';
import 'package:g_fleet_mobile/features/navigation/domain/navigation_models.dart';
import 'package:g_fleet_mobile/features/profile/presentation/customer_profile_screen.dart';
import 'package:g_fleet_mobile/features/vehicles/presentation/vehicle_details_screen.dart';

import 'booking_form_test.dart' show tapVisible;
import 'booking_details_test.dart' show openStoredBooking;
import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'customer_auth_test.dart' show DelayedInitialization;
import 'emergency_controller_test.dart' as emergency;
import 'home_screen_test.dart' show openHome, chooseTab;
import 'offline_recovery_test.dart' show PendingMessages;
import 'vehicle_details_test.dart' show openVehicle;

VoidCallback filledAction(WidgetTester tester, String label) => tester
    .widget<FilledButton>(find.widgetWithText(FilledButton, label))
    .onPressed!;

Future<void> pop(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void expectAnnouncement(WidgetTester tester, String text) {
  final semantics = tester.getSemantics(find.text(text)).getSemanticsData();
  expect(
    semantics.flagsCollection.isLiveRegion,
    isTrue,
    reason: 'The changing status must be announced: $text',
  );
  expect(semantics.label, contains(text));
}

void main() {
  testWidgets(
    'queued Continue cannot create another Home or clear its booking visit',
    (tester) async {
      await tester.pumpWidget(
        const GFleetApp(profileRepository: CompletedCustomerProfiles()),
      );
      final enter = filledAction(tester, 'Continue');
      enter();
      enter();
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget);
      final store = currentStore(tester);
      final visit = store.visitId;
      await store.confirm(exampleDraft(), visitId: visit);
      enter(); // A queued callback retained from Landing while Home is active.
      await tester.pumpAndSettle();
      expect(store.visitId, visit);
      expect(store.bookings, hasLength(1));
      await pop(tester);
      expect(find.text('Welcome to G-FLEET'), findsOneWidget);
      enter();
      await tester.pumpAndSettle();
      expect(store.bookings, hasLength(1));
      expect(store.visitId, isNot(visit));
    },
  );

  testWidgets('queued Development Login opens one login route', (tester) async {
    await tester.pumpWidget(
      const GFleetApp(profileRepository: CompletedCustomerProfiles()),
    );
    final enter = tester
        .widget<TextButton>(
          find.widgetWithText(TextButton, 'Development Login'),
        )
        .onPressed!;
    enter();
    enter();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen, skipOffstage: false), findsOneWidget);
    await pop(tester);
    expect(find.text('Welcome to G-FLEET'), findsOneWidget);
  });

  testWidgets('queued demo entry keeps one Home and one active demo session', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GFleetApp(profileRepository: CompletedCustomerProfiles()),
    );
    await tapVisible(tester, find.text('Development Login'));
    final enter = tester
        .widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Continue as Demo Customer'),
        )
        .onPressed!;
    enter();
    enter();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget);
    final session = tester
        .widget<HomeScreen>(find.byType(HomeScreen))
        .demoSession!;
    expect(session.customer, isNotNull);
    await pop(tester);
    expect(session.customer, isNull);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets(
    'queued vehicle selection opens one details route and preserves visit',
    (tester) async {
      await openHome(tester);
      final store = currentStore(tester);
      await store.confirm(exampleDraft(), visitId: store.visitId);
      final select = tester
          .widget<VehicleDashboard>(find.byType(VehicleDashboard))
          .onVehicleSelected;
      select(sampleVehicles.first);
      select(sampleVehicles.first);
      await tester.pumpAndSettle();
      expect(
        find.byType(VehicleDetailsScreen, skipOffstage: false),
        findsOneWidget,
      );
      await pop(tester);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(store.bookings, hasLength(1));
    },
  );

  testWidgets(
    'queued booking entry opens one form and returns to vehicle details',
    (tester) async {
      await openHome(tester);
      await openVehicle(tester, 'Toyota Vios');
      final enter = filledAction(tester, 'Book This Vehicle');
      enter();
      enter();
      await tester.pumpAndSettle();
      expect(
        find.byType(BookingFormScreen, skipOffstage: false),
        findsOneWidget,
      );
      await pop(tester);
      expect(find.byType(VehicleDetailsScreen), findsOneWidget);
    },
  );

  testWidgets('queued booking card opens one details route', (tester) async {
    await openHome(tester);
    final store = currentStore(tester);
    await store.confirm(exampleDraft(), visitId: store.visitId);
    await chooseTab(tester, 'Bookings');
    final enter = tester
        .widget<InkWell>(
          find
              .descendant(
                of: find.byType(BookingCard),
                matching: find.byType(InkWell),
              )
              .first,
        )
        .onTap!;
    enter();
    enter();
    await tester.pumpAndSettle();
    expect(
      find.byType(BookingDetailsScreen, skipOffstage: false),
      findsOneWidget,
    );
    await pop(tester);
    expect(find.byType(BookingCard), findsOneWidget);
    expect(store.bookings, hasLength(1));
  });

  for (final shortcut in ['Open navigation', 'Emergency assistance']) {
    testWidgets(
      'queued booking $shortcut opens one route and preserves booking',
      (tester) async {
        await openHome(tester);
        final store = currentStore(tester);
        await store.confirm(exampleDraft(), visitId: store.visitId);
        await chooseTab(tester, 'Bookings');
        await openStoredBooking(tester, 'MOCK-000001');
        final enter = tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, shortcut),
            )
            .onPressed!;
        enter();
        enter();
        await tester.pumpAndSettle();
        expect(
          find.byType(
            shortcut == 'Open navigation' ? NavigationScreen : EmergencyScreen,
            skipOffstage: false,
          ),
          findsOneWidget,
        );
        await pop(tester);
        expect(find.byType(BookingDetailsScreen), findsOneWidget);
        expect(store.bookings, hasLength(1));
      },
    );
  }

  testWidgets(
    'auth startup and recoverable failure announce meaningful statuses',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final repo = DelayedInitialization();
      await tester.pumpWidget(
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: repo,
        ),
      );
      await tester.pump();
      expectAnnouncement(tester, 'Preparing customer access…');
      await tester.pump(const Duration(seconds: 21));
      await tester.pump();
      expectAnnouncement(
        tester,
        'Connection unavailable. You can browse local samples and retry.',
      );
      repo.ready.complete();
      await tester.pumpAndSettle();
      semantics.dispose();
    },
  );

  testWidgets('message loading saving and failure announce local-only status', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repo = PendingMessages();
    final c = MessagingController(repository: repo, canUseLocal: () => true);
    addTearDown(c.dispose);
    final loading = c.load();
    await tester.pumpWidget(MaterialApp(home: ChatScreen(controller: c)));
    await tester.pump();
    expectAnnouncement(tester, 'Loading local conversation…');
    repo.loads.single.complete([]);
    await loading;
    c.setDraft('Preserve this local text');
    final saving = c.send();
    await tester.pump();
    expectAnnouncement(tester, 'Saving locally…');
    repo.saves.single.completeError(StateError('local storage failure'));
    await saving;
    await tester.pump();
    expectAnnouncement(tester, 'Local save failed');
    expect(c.draft, 'Preserve this local text');
    semantics.dispose();
  });

  testWidgets('SOS saving and failure announce retained preparation', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final repo = emergency.FailingEmergencyRepository()
      ..fail = false
      ..pending = Completer<EmergencyRequest>();
    final c = emergency.controller(repository: repo);
    addTearDown(c.dispose);
    c.setDescription('Keep this preparation');
    await tester.pumpWidget(MaterialApp(home: EmergencyScreen(controller: c)));
    final saving = c.save();
    await tester.pump();
    expectAnnouncement(tester, 'Saving locally');
    repo.pending!.completeError(StateError('local failure'));
    await saving;
    await tester.pump();
    expectAnnouncement(tester, 'Local save failed. Your details are retained.');
    expect(c.description, 'Keep this preparation');
    semantics.dispose();
  });

  testWidgets('phone GPS headings use readable permission and timeout states', (
    tester,
  ) async {
    for (final example in [
      (
        PhoneLocationStatus.permissionPermanentlyDenied,
        'Location: Permission blocked',
      ),
      (PhoneLocationStatus.servicesDisabled, 'Location: Location services off'),
      (PhoneLocationStatus.timedOut, 'Location: Request timed out'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LocationPreview(result: PhoneLocationResult(example.$1)),
          ),
        ),
      );
      expect(find.text(example.$2), findsOneWidget);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'Developer Tools long scenarios fit320px2x ${brightness.name}',
      (tester) async {
        await openHome(tester);
        await chooseTab(tester, 'Profile');
        final p = tester.widget<CustomerProfileScreen>(
          find.byType(CustomerProfileScreen),
        );
        p.development!.selectNotificationScenario(
          DevelopmentNotificationScenario.fictionalEmergency,
        );
        p.development!.selectNavigationScenario(
          DevelopmentNavigationScenario.locationUnavailable,
        );
        p.development!.selectEmergencyScenario(
          DevelopmentEmergencyScenario.fictionalAcknowledgment,
        );
        p.development!.selectMessageScenario(
          DevelopmentMessageScenario.longConversation,
        );
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpAndSettle();
        for (final example in [
          (
            DropdownButtonFormField<DevelopmentNotificationScenario>,
            'fictionalEmergency',
          ),
          (
            DropdownButtonFormField<DevelopmentNavigationScenario>,
            'locationUnavailable',
          ),
          (
            DropdownButtonFormField<DevelopmentEmergencyScenario>,
            'fictionalAcknowledgment',
          ),
          (
            DropdownButtonFormField<DevelopmentMessageScenario>,
            'longConversation',
          ),
        ]) {
          final field = find.byType(example.$1);
          await tester.ensureVisible(field);
          await tester.tap(field);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final label = find.text(example.$2).last;
          await Scrollable.ensureVisible(tester.element(label), alignment: 0.5);
          await tester.pumpAndSettle();
          final element = tester.element(label);
          final actualSize = tester.getSize(label);
          final painter = TextPainter(
            text: TextSpan(
              text: example.$2,
              style: DefaultTextStyle.of(element).style,
            ),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(element),
          )..layout(maxWidth: actualSize.width);
          expect(
            actualSize.height,
            greaterThanOrEqualTo(painter.height),
            reason: 'Scenario text must fit its menu item without clipping',
          );
          painter.dispose();
          await pop(tester);
        }
        expect(find.byType(DevelopmentTools), findsOneWidget);
      },
    );
  }
}
