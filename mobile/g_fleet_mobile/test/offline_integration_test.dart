import 'customer_profile_test_support.dart';
import 'map_test_support.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/app/router/app_router.dart';
import 'package:g_fleet_mobile/core/connectivity/connectivity_controller.dart';
import 'package:g_fleet_mobile/core/connectivity/connectivity_indicator.dart';
import 'package:g_fleet_mobile/core/connectivity/connectivity_service.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_scope.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';
import 'package:g_fleet_mobile/features/home/presentation/home_screen.dart';
import 'package:g_fleet_mobile/features/messages/presentation/chat_screen.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_screen.dart';

import 'connectivity_test.dart' show FakeConnectivity;
import 'booking_form_test.dart' show tapVisible;
import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'home_screen_test.dart' show chooseTab;
import 'phone_location_integration_test.dart' show LocationFake;

void main() {
  testWidgets(
    'offline local bookings and drafts survive restoration without automatic actions',
    (tester) async {
      final source = FakeConnectivity()
        ..result = NetworkInterfaceState.unavailable;
      final auth = MockCustomerAuthRepository();
      addTearDown(source.events.close);
      await pumpMapWidget(
        tester,
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: auth,
          connectivityService: source,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline: no network interface'), findsOneWidget);
      await enterCustomerHome(tester);
      final store = currentStore(tester);
      await store.confirm(exampleDraft(), visitId: store.visitId);
      await chooseTab(tester, 'Messages');
      await tapVisible(tester, find.text('SGT Car Rentals'));
      final c = tester.widget<ChatScreen>(find.byType(ChatScreen)).controller;
      await tester.enterText(
        find.byKey(const Key('message-input')),
        'unsent draft',
      );
      addTearDown(tester.view.resetViewInsets);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(find.text('Offline: no network interface'), findsNothing);
      expect(c.draft, 'unsent draft');
      expect(
        tester.widget<ChatScreen>(find.byType(ChatScreen)).controller,
        same(c),
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Offline: no network interface'), findsOneWidget);
      expect(c.draft, 'unsent draft');
      source.events.add(NetworkInterfaceState.available);
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(c.isDisposed, isFalse);
      expect(c.draft, 'unsent draft');
      expect(c.messages, isEmpty);
      expect(store.bookings.length, 1);
      expect(auth.establishCalls, 1);
      expect(auth.restoreCalls, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      source.events.add(NetworkInterfaceState.unavailable);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('SGT Car Rentals'));
      expect(find.text('unsent draft'), findsOneWidget);
      await tester.tap(find.byTooltip('Save message locally'));
      await tester.pumpAndSettle();
      expect(c.messages.length, 1);
      source.events.add(NetworkInterfaceState.available);
      source.events.add(NetworkInterfaceState.unavailable);
      await tester.pumpAndSettle();
      expect(c.messages.length, 1);
      expect(find.text('Saved locally'), findsOneWidget);
      expect(find.text('Local only. No staff delivery.'), findsOneWidget);
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'network loss does not replace backend owner or reconfigure external services',
    (tester) async {
      final source = FakeConnectivity()
        ..result = NetworkInterfaceState.available;
      final auth = MockCustomerAuthRepository(
        identity: const CustomerIdentity('owner-a', isBackend: true),
      );
      addTearDown(source.events.close);
      await pumpMapWidget(
        tester,
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: auth,
          connectivityService: source,
        ),
      );
      await tester.pumpAndSettle();
      await enterCustomerHome(tester);
      await chooseTab(tester, 'Messages');
      expect(
        find.textContaining('not connected to the rental shop'),
        findsOneWidget,
      );
      source.events.add(NetworkInterfaceState.unavailable);
      auth.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.text('Customer access required'), findsOneWidget);
      expect(auth.identity!.userId, 'owner-a');
      source.events.add(NetworkInterfaceState.available);
      await tester.pumpAndSettle();
      expect(auth.establishCalls, 0);
      expect(auth.restoreCalls, 1);
      // Connectivity restoration alone must not restore verified access.
      expect(find.text('Customer access required'), findsOneWidget);
      auth.emit(const CustomerIdentity('owner-a', isBackend: true));
      await tester.pumpAndSettle();
      await chooseTab(tester, 'Home');
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Notification service unavailable'), findsOneWidget);
      expect(find.textContaining('history is not configured'), findsOneWidget);
      auth.emit(const CustomerIdentity('owner-b', isBackend: true));
      await tester.pumpAndSettle();
      expect(find.text('Vehicle service unavailable'), findsOneWidget);
      expect(find.textContaining('owner-a'), findsNothing);
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'app background and settings return only recheck interface without retrying auth',
    (tester) async {
      final source = FakeConnectivity()
        ..result = NetworkInterfaceState.unavailable;
      final auth = MockCustomerAuthRepository(
        failure: const CustomerAuthFailure(
          CustomerAuthStatus.networkUnavailable,
        ),
      );
      addTearDown(source.events.close);
      await pumpMapWidget(
        tester,
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: auth,
          connectivityService: source,
        ),
      );
      await tester.pumpAndSettle();
      expect(source.listens, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(source.cancels, 1);
      source.result = NetworkInterfaceState.available;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        // StreamSubscription.cancel can return a root-zone completed future.
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(source.listens, 2);
      expect(source.checks, 2);
      expect(auth.restoreCalls, 1);
      expect(auth.establishCalls, 0);
      await pumpMapWidget(tester, const SizedBox());
    },
  );

  testWidgets(
    'offline SOS preparation and explicit GPS stay independent of unavailable maps',
    (tester) async {
      final source = FakeConnectivity()
        ..result = NetworkInterfaceState.unavailable;
      final network = ConnectivityController(source);
      final store = BookingStore();
      final gps = LocationFake()
        ..result = PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: PhoneLocationFix(
            latitude: 14.7,
            longitude: 121.2,
            capturedAt: DateTime.now(),
            source: LocationSource.phone,
          ),
        );
      addTearDown(network.dispose);
      addTearDown(store.dispose);
      addTearDown(source.events.close);
      await network.setForeground(true);
      await pumpMapWidget(
        tester,
        await withCompletedCustomerProfile(
          tester,
          BookingScope(
            store: store,
            child: MaterialApp(
              builder: (context, child) =>
                  ConnectivityIndicator(controller: network, child: child!),
              routes: {...AppRouter.routes}..remove('/'),
              home: HomeScreen(locationService: gps),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(gps.calls, 0);
      await tester.tap(find.byTooltip('Emergency assistance'));
      await tester.pumpAndSettle();
      final c = tester
          .widget<EmergencyScreen>(find.byType(EmergencyScreen))
          .controller;
      c.setDescription('offline preparation');
      await c.prepareLocation();
      await c.save();
      await tester.pumpAndSettle();
      expect(c.requests.single.location!.latitude, 14.7);
      expect(gps.calls, 1);
      source.events.add(NetworkInterfaceState.available);
      await tester.pumpAndSettle();
      expect(c.requests.length, 1);
      expect(gps.calls, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Navigation'));
      await tester.pumpAndSettle();
      final nav = tester
          .widget<NavigationScreen>(find.byType(NavigationScreen))
          .arguments
          .controller;
      nav.editInput('anywhere');
      nav.search();
      expect(nav.inputError, 'Real destination search is not configured.');
      expect(nav.route, isNull);
      expect(gps.calls, 2);
      expect(
        find.textContaining(
          'Destination search and driving routes are not configured',
        ),
        findsOneWidget,
      );
      await pumpMapWidget(tester, const SizedBox());
    },
  );
}
