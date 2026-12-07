import 'booking_review_test.dart' show referenceFor;
import 'customer_profile_test_support.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/auth/presentation/login_screen.dart';
import 'package:g_fleet_mobile/features/profile/presentation/customer_profile_screen.dart';
import 'package:g_fleet_mobile/features/home/presentation/home_screen.dart';

import 'booking_form_test.dart' show tapVisible;
import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'demo_customer_test.dart' show openDemo;
import 'home_screen_test.dart' show openHome, chooseTab, chooseCategory;
import 'vehicle_details_test.dart' show dashboardScroll;

Future<void> openProfile(WidgetTester tester, {bool demo = false}) async {
  if (demo) {
    await openDemo(tester);
  } else {
    await openHome(tester);
  }
  await chooseTab(tester, 'Profile');
}

void main() {
  testWidgets(
    'Registered local Profile shows saved owner data without demo identity',
    (tester) async {
      await openProfile(tester);
      expect(find.text('Customer Profile'), findsOneWidget);
      expect(find.text('Local preview session'), findsOneWidget);
      expect(find.text('Test Customer'), findsOneWidget);
      expect(find.text('customer@example.com'), findsOneWidget);
      expect(find.text('+639171234567'), findsOneWidget);
      expect(find.bySemanticsLabel('Guest avatar'), findsOneWidget);
      expect(find.text('Alex Demo'), findsNothing);
      expect(find.text('customer@example.invalid'), findsNothing);
      expect(find.text('DEMO'), findsNothing);
      expect(find.text('Exit Demo'), findsNothing);
      expect(find.text('Login'), findsNothing);
      expect(find.text('Register'), findsNothing);
      expect(find.text('My Bookings'), findsOneWidget);
    },
  );

  testWidgets(
    'Preview opens without credentials and each Home visit has a fresh reference',
    (tester) async {
      await openProfile(tester);
      final session = tester
          .widget<CustomerProfileScreen>(find.byType(CustomerProfileScreen))
          .session;
      expect(session.authenticatedUserId, isNull);
      expect(find.textContaining('Customer reference:'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      final store = currentStore(tester);
      await store.confirm(exampleDraft(), visitId: store.visitId);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(store.bookings, isEmpty);
      await enterCustomerHome(tester);
      await chooseTab(tester, 'Profile');
      final next = tester
          .widget<CustomerProfileScreen>(find.byType(CustomerProfileScreen))
          .session;
      expect(next.displayReference, isNot(session.displayReference));
      expect(next.authenticatedUserId, isNull);
      expect(store.bookings, hasLength(1));
    },
  );

  testWidgets(
    'Debug demo Profile uses the established identity and Profile-only controls',
    (tester) async {
      expect(kDebugMode, isTrue);
      await openProfile(tester, demo: true);
      expect(find.text('Demo Customer'), findsOneWidget);
      expect(find.text('Alex Demo'), findsOneWidget);
      expect(find.text('customer@example.invalid'), findsOneWidget);
      expect(
        find.textContaining('Temporary local demonstration'),
        findsOneWidget,
      );
      expect(find.text('DEMO').hitTestable(), findsOneWidget);
      expect(find.text('Login'), findsNothing);
      expect(find.text('Register'), findsNothing);
      for (final tab in ['Home', 'Bookings', 'Messages']) {
        await chooseTab(tester, tab);
        expect(find.text('DEMO').hitTestable(), findsOneWidget);
        expect(find.text('Alex Demo'), findsNothing);
        expect(find.text('customer@example.invalid'), findsNothing);
        expect(find.text('Exit Demo'), findsNothing);
      }
    },
  );

  testWidgets(
    'Profile Exit Demo clears identity and records and re-entry has empty bookings',
    (tester) async {
      await openProfile(tester, demo: true);
      final session = tester
          .widget<HomeScreen>(find.byType(HomeScreen))
          .demoSession!;
      final store = currentStore(tester);
      await store.confirm(exampleDraft(), visitId: store.visitId);
      await tapVisible(tester, find.text('My Bookings'));
      expect(
        find.text('Reference: ${referenceFor(tester, 'MOCK-000001')}'),
        findsOneWidget,
      );
      await chooseTab(tester, 'Profile');
      await tapVisible(tester, find.text('Exit Demo'));
      expect(session.customer, isNull);
      expect(store.bookings, isEmpty);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Alex Demo'), findsNothing);
      await tapVisible(tester, find.text('Continue as Demo Customer'));
      await chooseTab(tester, 'Bookings');
      expect(find.text('No bookings yet'), findsOneWidget);
      await chooseTab(tester, 'Profile');
      final fresh = tester
          .widget<HomeScreen>(find.byType(HomeScreen))
          .demoSession!;
      expect(identical(fresh, session), isFalse);
      expect(find.text('Alex Demo'), findsOneWidget);
    },
  );

  testWidgets('Queued Exit Demo callbacks return to Login only once', (
    tester,
  ) async {
    await openProfile(tester, demo: true);
    final store = currentStore(tester);
    await store.confirm(exampleDraft(), visitId: store.visitId);
    final exit = tester
        .widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Exit Demo'),
        )
        .onPressed!;
    exit();
    exit();
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(store.bookings, isEmpty);
    expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
  });

  testWidgets(
    'Profile Bookings shortcut preserves bottom navigation and Home filter/scroll state',
    (tester) async {
      await openHome(tester);
      await chooseCategory(tester, 'Sedan');
      await tester.enterText(find.byType(TextField), ' o ');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Honda City'));
      await tester.pumpAndSettle();
      final offset = dashboardScroll(tester).position.pixels;
      expect(offset, greaterThan(0));
      await chooseTab(tester, 'Profile');
      await tapVisible(tester, find.text('My Bookings'));
      expect(find.text('No bookings yet'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      await chooseTab(tester, 'Home');
      expect(dashboardScroll(tester).position.pixels, closeTo(offset, 0.1));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        ' o ',
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Sedan'))
            .selected,
        isTrue,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Welcome to G-FLEET'), findsOneWidget);
    },
  );

  for (final demo in [false, true]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        '${demo ? 'Demo' : 'Guest'} Profile scrolls at 320px/2x in ${brightness.name}',
        (tester) async {
          await openProfile(tester, demo: demo);
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          await tester.pumpAndSettle();
          for (final label in ['My Bookings', if (demo) 'Exit Demo']) {
            await tester.ensureVisible(find.text(label));
            await tester.pumpAndSettle();
            expect(find.text(label).hitTestable(), findsOneWidget);
          }
          expect(
            Theme.of(tester.element(find.byType(NavigationBar))).brightness,
            brightness,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('DEMO'), demo ? findsOneWidget : findsNothing);
        },
      );
    }
  }

  for (final action in ['Login']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Development $action entry remains usable at 320px/2x in ${brightness.name}',
        (tester) async {
          await openProfile(tester);
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          Navigator.of(
            tester.element(find.byType(Scaffold)),
          ).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
          await tester.pumpAndSettle();
          if (action == 'Register') {
            await tapVisible(tester, find.text('Create an account'));
          }
          final submit = find.widgetWithText(
            FilledButton,
            action == 'Login' ? 'Login' : 'Create Account',
          );
          await tester.ensureVisible(submit);
          await tester.pumpAndSettle();
          expect(submit.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (action == 'Register') {
            await tester.pageBack();
            await tester.pumpAndSettle();
          }
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text('Welcome to G-FLEET'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
