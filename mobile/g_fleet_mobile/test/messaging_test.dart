import 'customer_profile_test_support.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/app/router/app_router.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/core/development/development_tools.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/messages/data/messaging_repository.dart';
import 'package:g_fleet_mobile/features/messages/presentation/chat_screen.dart';
import 'package:g_fleet_mobile/features/messages/presentation/messages_screen.dart';
import 'package:g_fleet_mobile/features/messages/presentation/messaging_controller.dart';

import 'home_screen_test.dart' show openHome, chooseTab;
import 'booking_form_test.dart' show tapVisible;
import 'demo_customer_test.dart' show openDemo;

final messageInput = find.byKey(const Key('message-input'));

Future<void> openChat(WidgetTester tester) async {
  await chooseTab(tester, 'Messages');
  await tapVisible(tester, find.text('SGT Car Rentals'));
}

void main() {
  testWidgets('demo chat retains DEMO and Exit clears messages and drafts', (
    tester,
  ) async {
    await openDemo(tester);
    await openChat(tester);
    expect(find.text('DEMO').hitTestable(), findsOneWidget);
    await tester.enterText(messageInput, 'demo private message');
    await tester.pump();
    await tester.tap(find.byTooltip('Save message locally'));
    await tester.pumpAndSettle();
    await tester.enterText(messageInput, 'demo draft');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await chooseTab(tester, 'Profile');
    await tapVisible(tester, find.text('Exit Demo'));
    await tapVisible(tester, find.text('Continue as Demo Customer'));
    await openChat(tester);
    expect(find.text('demo private message'), findsNothing);
    expect(tester.widget<TextField>(messageInput).controller!.text, isEmpty);
  });
  testWidgets(
    'Messages opens an empty local shop chat and saves original text',
    (tester) async {
      await openHome(tester);
      await chooseTab(tester, 'Messages');
      expect(find.text('SGT Car Rentals'), findsOneWidget);
      expect(find.text('No local messages yet'), findsOneWidget);
      await tester.tap(find.text('SGT Car Rentals'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No message is sent to rental shop staff'),
        findsOneWidget,
      );
      final input = find.byKey(const Key('message-input'));
      await tester.enterText(input, '  Pickup question\nplease  ');
      await tester.pump();
      await tester.tap(find.byTooltip('Save message locally'));
      await tester.pumpAndSettle();
      expect(find.text('  Pickup question\nplease  '), findsOneWidget);
      expect(find.text('Saved locally'), findsOneWidget);
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('  Pickup question\nplease  '), findsOneWidget);
    },
  );
  testWidgets(
    'draft survives Back and tab changes without duplicate chat routes',
    (tester) async {
      await openHome(tester);
      await chooseTab(tester, 'Messages');
      final tile = find.text('SGT Car Rentals');
      await tester.tap(tile);
      await tester.tap(tile, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget);
      await tester.enterText(messageInput, 'draft survives');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      await chooseTab(tester, 'Home');
      await openChat(tester);
      expect(
        tester.widget<TextField>(messageInput).controller!.text,
        'draft survives',
      );
      await tester.enterText(messageInput, ' \n ');
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Save message locally',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Saved locally'), findsNothing);
    },
  );

  testWidgets(
    'development scenario selector provides unread staff and retry UI, Clear preserves manual',
    (tester) async {
      await openHome(tester);
      await chooseTab(tester, 'Profile');
      final tools = tester.widget<DevelopmentTools>(
        find.byType(DevelopmentTools),
      );
      final selector = find.byType(
        DropdownButtonFormField<DevelopmentMessageScenario>,
      );
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('unread').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Load development sample data'));
      await chooseTab(tester, 'Messages');
      expect(find.text('1 unread sample messages'), findsOneWidget);
      await tester.tap(find.text('SGT Car Rentals'));
      await tester.pumpAndSettle();
      expect(find.text('Shop sample (fictional)'), findsWidgets);
      expect(find.text('You'), findsOneWidget);
      expect(tools.messaging!.unreadCount, 0);
      tools.messaging!.simulateIncoming();
      await tester.pumpAndSettle();
      expect(tools.messaging!.unreadCount, 0);
      expect(find.textContaining('Fictional shop sample:'), findsOneWidget);
      tools.messaging!.simulateNextFailure();
      await tester.enterText(messageInput, 'manual survives');
      await tester.pump();
      await tester.tap(find.byTooltip('Save message locally'));
      await tester.pumpAndSettle();
      expect(find.text('Local save failed'), findsOneWidget);
      expect(
        tester.widget<TextField>(messageInput).controller!.text,
        'manual survives',
      );
      await tester.tap(find.text('Retry local save'));
      await tester.pumpAndSettle();
      expect(find.text('Local save failed'), findsNothing);
      expect(tester.widget<TextField>(messageInput).controller!.text, isEmpty);
      await tester.enterText(messageInput, 'draft also survives');
      await tester.pageBack();
      await tester.pumpAndSettle();
      tools.messaging!.simulateIncoming();
      await tester.pumpAndSettle();
      expect(find.text('1 unread sample messages'), findsOneWidget);
      tools.controller.reset();
      tools.controller.clear();
      await tester.pumpAndSettle();
      expect(tools.messaging!.messages.single.text, 'manual survives');
      await openChat(tester);
      expect(
        tester.widget<TextField>(messageInput).controller!.text,
        'draft also survives',
      );
      expect(find.text('Shop sample (fictional)'), findsNothing);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'chat wraps long history with keyboard at 320px and 2x text in ${brightness.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          const GFleetApp(profileRepository: CompletedCustomerProfiles()),
        );
        await enterCustomerHome(tester);
        await chooseTab(tester, 'Profile');
        final tools = tester.widget<DevelopmentTools>(
          find.byType(DevelopmentTools),
        );
        tools.controller.selectMessageScenario(
          DevelopmentMessageScenario.longConversation,
        );
        tools.controller.load();
        await openChat(tester);
        expect(Theme.of(tester.element(messageInput)).brightness, brightness);
        final longText = List.filled(
          20,
          'A long local message must wrap safely.',
        ).join(' ');
        await tester.showKeyboard(messageInput);
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.enterText(messageInput, longText);
        await tester.pumpAndSettle();
        expect(messageInput.hitTestable(), findsOneWidget);
        expect(
          find.byTooltip('Save message locally').hitTestable(),
          findsOneWidget,
        );
        expect(
          find.text('Local only. No staff delivery.').hitTestable(),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Save message locally'));
        await tester.pumpAndSettle();
        expect(find.text(longText), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(ListView), const Offset(0, 350));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'same local owner refresh and outage preserve active chat, owner change clears private state',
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
      await openChat(tester);
      await tester.enterText(messageInput, 'private a');
      repo.emit(const CustomerIdentity('local-a', isBackend: false));
      await tester.pumpAndSettle();
      repo.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(messageInput).controller!.text,
        'private a',
      );
      repo.emit(const CustomerIdentity('local-b', isBackend: false));
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsNothing);
      expect(find.text('Find your next ride'), findsOneWidget);
      await enterCustomerHome(tester);
      await openChat(tester);
      expect(tester.widget<TextField>(messageInput).controller!.text, isEmpty);
      expect(find.text('private a'), findsNothing);
      repo.emit(const CustomerIdentity('real-customer', isBackend: true));
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsNothing);
      await enterCustomerHome(tester);
      await openChat(tester);
      expect(find.text(unavailableMessagingNotice), findsOneWidget);
      expect(messageInput, findsNothing);
      repo.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.text('Customer access required'), findsOneWidget);
      expect(messageInput, findsNothing);
      repo.emit(
        const CustomerIdentity('another-real-customer', isBackend: true),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('expired controller route is safely unavailable', (tester) async {
    final controller = MessagingController(
      repository: LocalMessagingRepository(),
      canUseLocal: () => true,
    );
    controller.dispose();
    await tester.pumpWidget(
      await withCompletedCustomerProfile(
        tester,
        MaterialApp(
          routes: {AppRouter.chat: AppRouter.routes[AppRouter.chat]!},
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).pushNamed(
                AppRouter.chat,
                arguments: ChatRouteArguments(controller),
              ),
              child: const Text('Open expired chat'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open expired chat'));
    await tester.pumpAndSettle();
    expect(find.text('Messaging service unavailable'), findsOneWidget);
    expect(messageInput, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
