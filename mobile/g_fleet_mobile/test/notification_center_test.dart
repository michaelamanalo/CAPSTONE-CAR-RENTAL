import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/notifications/presentation/notification_center_screen.dart';
import 'package:g_fleet_mobile/features/notifications/presentation/notification_controller.dart';
import 'package:g_fleet_mobile/features/notifications/domain/customer_notification.dart';
import 'package:g_fleet_mobile/features/notifications/data/notification_repository.dart';
import 'package:g_fleet_mobile/app/theme/app_theme.dart';

import 'home_screen_test.dart' show openHome;

void main() {
  testWidgets(
    'Home bell opens a single center and Android Back preserves five destinations',
    (tester) async {
      await openHome(tester);
      final bell = find.byTooltip('Notifications');
      final open = tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Notifications',
            ),
          )
          .onPressed!;
      open();
      open();
      await tester.pumpAndSettle();
      expect(find.byType(NotificationCenterScreen), findsOneWidget);
      expect(find.text('DEMO'), findsNothing);
      expect(find.text('No notifications yet'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      expect(bell, findsOneWidget);
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'filters and read actions remain usable at 320px 2x ${dark ? 'dark' : 'light'}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final c = NotificationController(
          repository: LocalNotificationRepository(),
          ownerId: 'local',
          isOwnerActive: () => true,
          canUseLocal: () => true,
        );
        c.recordLocal(
          id: '1',
          category: NotificationCategory.general,
          title: 'Local reminder',
          body: List.filled(12, 'A longer local prototype example.').join(' '),
        );
        c.recordLocal(
          id: '2',
          category: NotificationCategory.general,
          title: 'Read sample',
          body: 'Already read',
        );
        c.markRead('2');
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: NotificationCenterScreen(
              controller: c,
              onOpen: (_) async => false,
            ),
          ),
        );
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Unread'));
        await tester.tap(find.widgetWithText(ChoiceChip, 'Unread'));
        await tester.pumpAndSettle();
        expect(find.text('Read sample'), findsNothing);
        await tester.ensureVisible(find.text('Mark as read'));
        await tester.tap(find.text('Mark as read'));
        await tester.pumpAndSettle();
        expect(c.unreadCount, 0);
        expect(find.text('No unread notifications'), findsOneWidget);
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'All'));
        await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
        await tester.pumpAndSettle();
        expect(find.text('Local reminder'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
  testWidgets('unavailable customer service has an honest state', (
    tester,
  ) async {
    final c = NotificationController(
      repository: LocalNotificationRepository(),
      ownerId: 'backend',
      isOwnerActive: () => true,
      canUseLocal: () => false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationCenterScreen(
          controller: c,
          onOpen: (_) async => false,
        ),
      ),
    );
    expect(find.text('Notification service unavailable'), findsOneWidget);
    expect(find.text('Mark all as read'), findsNothing);
    c.dispose();
  });
}
