import 'customer_profile_test_support.dart';

import 'package:g_fleet_mobile/features/profile/customer_profile_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';

import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'home_screen_test.dart' show chooseTab;
import 'booking_form_test.dart' show tapVisible;
import 'customer_auth_test.dart' show DelayedInitialization;

void main() {
  testWidgets(
    'Startup timeout stays gated until the existing auth attempt resolves',
    (tester) async {
      final repo = DelayedInitialization();
      await tester.pumpWidget(
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: repo,
        ),
      );
      await tester.pump();
      expect(find.text('Preparing customer access…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 21));
      await tester.pump();
      expect(find.textContaining('Connection unavailable'), findsOneWidget);
      await enterCustomerHome(tester);
      expect(find.text('Find your next ride'), findsNothing);
      repo.ready.complete();
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'Authenticated Profile displays identity and identity change clears all local routes',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        identity: const CustomerIdentity('provider-a', isBackend: true),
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
      await expectLater(
        store.confirm(exampleDraft(), visitId: store.visitId),
        throwsStateError,
      );
      await chooseTab(tester, 'Profile');
      expect(
        CustomerProfileScope.maybeOf(
          tester.element(find.byType(Scaffold).first),
        )?.profile?.authUserId,
        'provider-a',
      );
      expect(find.byType(TextFormField), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(store.bookings, isEmpty);
      repo.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(store.bookings, isEmpty);
      expect(find.text('Customer Profile'), findsNothing);
      await tapVisible(tester, find.text('Retry customer access'));
      expect(store.bookings, isEmpty);
      expect(
        CustomerProfileScope.maybeOf(
          tester.element(find.byType(Scaffold).first),
        )?.profile?.authUserId,
        'provider-a',
      );
      repo.emit(const CustomerIdentity('provider-b', isBackend: true));
      await tester.pumpAndSettle();
      expect(find.text('Vehicle service unavailable'), findsOneWidget);
      expect(store.bookings, isEmpty);
      await enterCustomerHome(tester);
      await chooseTab(tester, 'Profile');
      expect(
        CustomerProfileScope.maybeOf(
          tester.element(find.byType(Scaffold).first),
        )?.profile?.authUserId,
        'provider-b',
      );
      expect(find.textContaining('provider-a'), findsNothing);
      repo.emit(null);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('previous identity could not be restored'),
        findsOneWidget,
      );
      expect(store.bookings, isEmpty);
    },
  );
  testWidgets(
    'Auth failure remains gated and controlled retry restores the same profile',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        failure: const CustomerAuthFailure(
          CustomerAuthStatus.networkUnavailable,
        ),
      );
      await tester.pumpWidget(
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: repo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Connection unavailable'), findsOneWidget);
      repo.failure = null;
      await tapVisible(tester, find.text('Retry customer access'));
      expect(repo.establishCalls, 1);
      expect(find.text('Find your next ride'), findsOneWidget);
      await enterCustomerHome(tester);
      await chooseTab(tester, 'Profile');
      expect(find.text('Local preview session'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Welcome to G-FLEET'), findsOneWidget);
    },
  );
}
