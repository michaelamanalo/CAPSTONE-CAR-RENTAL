import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:g_fleet_mobile/app/theme/app_theme.dart';
import 'package:g_fleet_mobile/features/notifications/domain/customer_notification.dart';
import 'package:g_fleet_mobile/features/emergency/presentation/emergency_screen.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/navigation_screen.dart';
import 'package:g_fleet_mobile/features/notifications/presentation/notification_center_screen.dart';

import 'ui_redesign_test.dart' show loadUiCaptureFonts;
import 'home_screen_test.dart' show openHome, chooseTab;
import 'phone_location_integration_test.dart' show LocationFake, mountHome;

void main() {
  setUpAll(loadUiCaptureFonts);
  test('Role shapes distinguish cards, inputs, buttons, pills and dialogs', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(
        (theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(16),
      );
      expect(
        (theme.inputDecorationTheme.border! as OutlineInputBorder).borderRadius,
        BorderRadius.circular(14),
      );
      expect(
        (theme.filledButtonTheme.style!.shape!.resolve({})!
                as RoundedRectangleBorder)
            .borderRadius,
        BorderRadius.circular(12),
      );
      expect(
        (theme.dialogTheme.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(20),
      );
      expect(theme.chipTheme.shape, isA<StadiumBorder>());
      expect(theme.navigationBarTheme.indicatorShape, isA<StadiumBorder>());
    }
  });

  testWidgets(
    'Shared bell retains unread state on every main destination and Profile',
    (tester) async {
      await openHome(tester);
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      final controller = tester
          .widget<NotificationCenterScreen>(
            find.byType(NotificationCenterScreen),
          )
          .controller;
      controller.recordLocal(
        id: 'shell-notice',
        category: NotificationCategory.general,
        title: 'Local notice',
        body: 'Visit only',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      for (final tab in ['Home', 'Bookings', 'Messages', 'Profile']) {
        await chooseTab(tester, tab);
        final badge = tester.widget<Badge>(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(Badge),
          ),
        );
        expect(badge.isLabelVisible, isTrue);
        expect((badge.label! as Text).data, '1');
      }
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      controller.markRead('shell-notice');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
      expect(find.text('Customer Profile'), findsOneWidget);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'Five labels and shell targets retain 2x scaling at320px with keyboard ${brightness.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await openHome(tester);
        await tester.showKeyboard(find.byType(TextField));
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        final paintedLabels = <Rect>[];
        double? iconCenterY;
        for (final label in ['Home', 'Bookings', 'Messages', 'Map', 'SOS']) {
          final destination = find.widgetWithText(NavigationDestination, label);
          expect(destination.hitTestable(), findsOneWidget);
          final size = tester.getSize(destination);
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
          final paragraph = tester.renderObject<RenderParagraph>(
            find
                .descendant(of: destination, matching: find.byType(RichText))
                .last,
          );
          expect(paragraph.didExceedMaxLines, isFalse);
          expect(
            paragraph.text.style!.fontSize! * paragraph.textScaler.scale(1),
            closeTo(24, .01),
          );
          final slot = tester.getRect(destination);
          final icon = tester.getRect(
            find.descendant(of: destination, matching: find.byType(Icon)).first,
          );
          iconCenterY ??= icon.center.dy;
          expect(
            icon.center.dy,
            closeTo(iconCenterY, .01),
            reason: '$label icon shares the navigation row',
          );
          for (final box in paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: label.length),
          )) {
            final painted = box.toRect().shift(
              paragraph.localToGlobal(Offset.zero),
            );
            // Font selection boxes can overhang by a fraction of a pixel
            // (Ahem:0.1px). Neighbour/label-icon overlap stays strictly forbidden.
            expect(
              slot.inflate(.5).contains(painted.topLeft),
              isTrue,
              reason: '$label starts inside its destination',
            );
            expect(
              slot.inflate(.5).contains(painted.bottomRight),
              isTrue,
              reason: '$label ends inside its destination',
            );
            expect(
              painted.overlaps(icon),
              isFalse,
              reason: '$label does not overlap its icon',
            );
            for (final previous in paintedLabels) {
              expect(
                painted.overlaps(previous),
                isFalse,
                reason: '$label does not overlap another label',
              );
            }
            paintedLabels.add(painted);
          }
        }
        for (final tooltip in ['Profile', 'Notifications']) {
          final target = find.byTooltip(tooltip);
          expect(target.hitTestable(), findsOneWidget);
          expect(tester.getSize(target).shortestSide, greaterThanOrEqualTo(48));
        }
        await tester.tap(find.byTooltip('Profile'));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(find.text('Customer Profile'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Customer shell has Profile left, centered brand, bell right and five destinations',
    (tester) async {
      await openHome(tester);
      expect(
        tester
            .widgetList<NavigationDestination>(
              find.byType(NavigationDestination),
            )
            .map((w) => w.label),
        ['Home', 'Bookings', 'Messages', 'Map', 'SOS'],
      );
      final appBar = find.byType(AppBar);
      expect(
        find.descendant(of: appBar, matching: find.byTooltip('Profile')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBar, matching: find.byTooltip('Notifications')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: appBar, matching: find.byIcon(Icons.map_outlined)),
        findsNothing,
      );
      expect(
        tester.getCenter(find.text('G-FLEET')).dx,
        closeTo(
          tester.view.physicalSize.width / tester.view.devicePixelRatio / 2,
          1,
        ),
      );
      expect(
        tester.getCenter(find.byTooltip('Profile')).dx,
        lessThan(tester.getRect(find.text('G-FLEET')).left),
      );
      expect(
        tester.getCenter(find.byTooltip('Notifications')).dx,
        greaterThan(tester.getRect(find.text('G-FLEET')).right),
      );
      for (final tab in ['Bookings', 'Messages', 'Profile']) {
        await chooseTab(tester, tab);
        expect(find.byTooltip('Notifications').hitTestable(), findsOneWidget);
        await tester.tap(find.byTooltip('Notifications'));
        await tester.pumpAndSettle();
        expect(find.byType(NotificationCenterScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'Profile toggle restores previous tab, Map and SOS keep it and never request location or submit',
    (tester) async {
      final location = LocationFake();
      await mountHome(tester, location);
      await chooseTab(tester, 'Messages');
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Customer Profile'), findsOneWidget);
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      final select = tester
          .widget<NavigationBar>(find.byType(NavigationBar))
          .onDestinationSelected!;
      select(3);
      select(3);
      select(4);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationScreen), findsOneWidget);
      expect(find.byType(EmergencyScreen), findsNothing);
      expect(location.calls, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      await chooseTab(tester, 'SOS');
      expect(find.byType(EmergencyScreen), findsOneWidget);
      expect(
        tester
            .widget<EmergencyScreen>(find.byType(EmergencyScreen))
            .controller
            .requests,
        isEmpty,
      );
      expect(location.calls, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
    },
  );
}
