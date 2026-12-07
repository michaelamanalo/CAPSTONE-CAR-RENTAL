import 'booking_review_test.dart' show referenceFor;
import 'customer_profile_test_support.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/notifications/presentation/notification_center_screen.dart';
import 'package:g_fleet_mobile/features/notifications/domain/customer_notification.dart';
import 'package:g_fleet_mobile/features/profile/presentation/customer_profile_screen.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_details_screen.dart';
import 'package:g_fleet_mobile/features/messages/presentation/chat_screen.dart';

import 'package:g_fleet_mobile/features/emergency/presentation/emergency_controller.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';

import 'home_screen_test.dart' show openHome, chooseTab;
import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'booking_form_test.dart' show tapVisible;
import 'demo_customer_test.dart' show openDemo;

Future<NotificationCenterScreen> openCenter(WidgetTester tester) async {
  await tapVisible(tester, find.byTooltip('Notifications'));
  return tester.widget<NotificationCenterScreen>(
    find.byType(NotificationCenterScreen),
  );
}

Future<CustomerProfileScreen> profile(WidgetTester tester) async {
  await chooseTab(tester, 'Profile');
  return tester.widget<CustomerProfileScreen>(
    find.byType(CustomerProfileScreen),
  );
}

void main() {
  testWidgets(
    'opening saved assistance A preserves a newer draft B and shows only A',
    (tester) async {
      await openHome(tester);
      final p = await profile(tester);
      p.emergency!.setDescription('Saved incident A');
      await p.emergency!.save();
      p.emergency!.newRequest();
      p.emergency!.setDescription('Unsubmitted draft B');
      await tester.pumpAndSettle();
      await chooseTab(tester, 'Home');
      final center = await openCenter(tester);
      final opening = center.onOpen(center.controller.notifications.single);
      await tester.pumpAndSettle();
      expect(find.text('Saved incident A'), findsOneWidget);
      expect(find.text('Local state: Saved locally'), findsOneWidget);
      expect(find.text('Unsubmitted draft B'), findsNothing);
      expect(p.emergency!.description, 'Unsubmitted draft B');
      expect(p.emergency!.current, isNull);
      final close = tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Close'))
          .onPressed!;
      close();
      close();
      await tester.pumpAndSettle();
      await opening;
      expect(find.byType(NotificationCenterScreen), findsOneWidget);
    },
  );
  testWidgets(
    'successful mock save creates one unread notice and guarded booking route',
    (tester) async {
      await openHome(tester);
      final store = currentStore(tester);
      final draft = exampleDraft();
      await store.confirm(draft, visitId: store.visitId);
      await store.confirm(draft, visitId: store.visitId);
      await tester.pumpAndSettle();
      final center = await openCenter(tester);
      expect(center.controller.unreadCount, 1);
      final open = tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Open associated record'),
          )
          .onPressed!;
      open();
      open();
      await tester.pumpAndSettle();
      expect(find.byType(BookingDetailsScreen), findsOneWidget);
      expect(
        find.textContaining(referenceFor(tester, 'MOCK-000001')),
        findsWidgets,
      );
      expect(center.controller.unreadCount, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NotificationCenterScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDestination), findsNWidgets(5));
    },
  );
  testWidgets(
    'opted fixtures navigate to shop conversation and reject cleared records',
    (tester) async {
      await openHome(tester);
      final p = await profile(tester);
      p.development!.selectNotificationScenario(
        DevelopmentNotificationScenario.message,
      );
      p.development!.load();
      await tester.pumpAndSettle();
      await chooseTab(tester, 'Home');
      final center = await openCenter(tester);
      await tapVisible(tester, find.text('Open associated record'));
      expect(find.byType(ChatScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final stale = center.controller.notifications.single;
      p.development!.clear();
      await tester.pumpAndSettle();
      expect(await center.onOpen(stale), isFalse);
      expect(center.controller.notifications, isEmpty);
      expect(find.byType(ChatScreen), findsNothing);
    },
  );
  testWidgets(
    'missing destination explains unavailable without pushing a route',
    (tester) async {
      await openHome(tester);
      final p = await profile(tester);
      p.development!.selectNotificationScenario(
        DevelopmentNotificationScenario.missingRecord,
      );
      p.development!.load();
      await tester.pumpAndSettle();
      await chooseTab(tester, 'Home');
      await openCenter(tester);
      await tapVisible(tester, find.text('Open associated record'));
      expect(
        find.textContaining('Associated record unavailable'),
        findsOneWidget,
      );
      expect(find.byType(BookingDetailsScreen), findsNothing);
    },
  );
  testWidgets(
    'local SOS and fictional incoming messages notify once with honest provenance',
    (tester) async {
      await openHome(tester);
      final p = await profile(tester);
      p.development!.selectNotificationScenario(
        DevelopmentNotificationScenario.empty,
      );
      p.development!.load();
      p.messaging!.simulateIncoming();
      await p.emergency!.save();
      await p.emergency!.save();
      await tester.pumpAndSettle();
      await chooseTab(tester, 'Home');
      final center = await openCenter(tester);
      expect(center.controller.notifications.length, 2);
      expect(center.controller.notifications.where((n) => n.seeded).length, 1);
      final sos = center.controller.notifications.firstWhere(
        (n) => n.category == NotificationCategory.emergency,
      );
      final opening = center.onOpen(sos);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.textContaining('No staff or emergency services are contacted'),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await opening;
      await tapVisible(tester, find.text('Mark all as read'));
      expect(center.controller.unreadCount, 0);
      p.development!.reset();
      await tester.pumpAndSettle();
      expect(
        center.controller.notifications.single.id,
        startsWith('emergency-'),
      );
      p.development!.clear();
      await tester.pumpAndSettle();
      expect(
        center.controller.notifications.single.id,
        startsWith('emergency-'),
      );
    },
  );
  testWidgets(
    'fictional acknowledgment opens only an existing local emergency sample',
    (tester) async {
      await openHome(tester);
      final p = await profile(tester);
      p.development!.selectNotificationScenario(
        DevelopmentNotificationScenario.fictionalEmergency,
      );
      p.development!.selectEmergencyScenario(
        DevelopmentEmergencyScenario.fictionalAcknowledgment,
      );
      p.development!.load();
      await tester.pumpAndSettle();
      await chooseTab(tester, 'Home');
      await openCenter(tester);
      await tapVisible(tester, find.text('Open associated record'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.textContaining('Fictional staff acknowledgment sample'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'same owner refresh keeps notices while new owner and new visit detach them',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        identity: const CustomerIdentity('a', isBackend: false),
      );
      await tester.pumpWidget(
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: repo,
        ),
      );
      await tester.pumpAndSettle();
      await enterCustomerHome(tester);
      final store = currentStore(tester);
      await store.confirm(exampleDraft(), visitId: store.visitId);
      await tester.pumpAndSettle();
      final old = await openCenter(tester);
      repo.emit(const CustomerIdentity('a', isBackend: false));
      await tester.pumpAndSettle();
      expect(old.controller.notifications.length, 1);
      repo.emit(const CustomerIdentity('b', isBackend: false));
      await tester.pumpAndSettle();
      expect(old.controller.notifications, isEmpty);
      await enterCustomerHome(tester);
      final fresh = await openCenter(tester);
      expect(fresh.controller.notifications, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(fresh.controller.available, isFalse);
      await enterCustomerHome(tester);
      expect((await openCenter(tester)).controller.notifications, isEmpty);
    },
  );
  testWidgets(
    'backend identity remains unavailable through recoverable network failure',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        identity: const CustomerIdentity('real', isBackend: true),
      );
      await tester.pumpWidget(
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: repo,
        ),
      );
      await tester.pumpAndSettle();
      await enterCustomerHome(tester);
      final center = await openCenter(tester);
      expect(find.text('Notification service unavailable'), findsOneWidget);
      repo.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(center.controller.available, isFalse);
      expect(center.controller.notifications, isEmpty);
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'Home DEMO SOS Navigation and bell remain reachable at320px2x ${dark ? 'dark' : 'light'}',
      (tester) async {
        await openDemo(tester);
        final p = await profile(tester);
        p.emergency!.setDescription(
          List.filled(
            8,
            'Fictional saved incident for enlarged text review.',
          ).join(' '),
        );
        await p.emergency!.save();
        await tester.pumpAndSettle();
        await chooseTab(tester, 'Home');
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpAndSettle();
        expect(find.text('DEMO').hitTestable(), findsOneWidget);
        expect(
          find.byTooltip('Emergency assistance').hitTestable(),
          findsOneWidget,
        );
        expect(find.byTooltip('Navigation').hitTestable(), findsOneWidget);
        expect(find.byTooltip('Notifications').hitTestable(), findsOneWidget);
        await openCenter(tester);
        expect(find.text('DEMO').hitTestable(), findsOneWidget);
        await tapVisible(tester, find.text('Open associated record'));
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.ensureVisible(find.text('Close'));
        expect(find.text('Close').hitTestable(), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(NotificationCenterScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
