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
  testWidgets('Startup timeout ends loading and permits local browsing', (
    tester,
  ) async {
    final repo = DelayedInitialization();
    await tester.pumpWidget(GFleetApp(authRepository: repo));
    await tester.pump();
    expect(find.text('Preparing customer access…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 21));
    await tester.pump();
    expect(find.textContaining('Connection unavailable'), findsOneWidget);
    await tapVisible(tester, find.text('Continue'));
    expect(find.text('Find your next ride'), findsOneWidget);
    repo.ready.complete();
    await tester.pumpAndSettle();
  });
  testWidgets(
    'Authenticated Profile displays identity and identity change clears all local routes',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        identity: const CustomerIdentity('provider-a', isBackend: true),
      );
      await tester.pumpWidget(GFleetApp(authRepository: repo));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Continue'));
      final store = currentStore(tester);
      store.confirm(exampleDraft(), visitId: store.visitId);
      await chooseTab(tester, 'Profile');
      expect(find.text('Authentication user ID: provider-a'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(store.bookings.length, 1);
      repo.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(store.bookings.length, 1);
      expect(find.text('Customer Profile'), findsOneWidget);
      await tapVisible(tester, find.text('Retry customer access'));
      expect(store.bookings.length, 1);
      expect(find.text('Authentication user ID: provider-a'), findsOneWidget);
      repo.emit(const CustomerIdentity('provider-b', isBackend: true));
      await tester.pumpAndSettle();
      expect(find.text('Welcome to G-FLEET'), findsOneWidget);
      expect(store.bookings, isEmpty);
      await tapVisible(tester, find.text('Continue'));
      await chooseTab(tester, 'Profile');
      expect(find.text('Authentication user ID: provider-b'), findsOneWidget);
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
    'Auth failure allows explicit local browsing and controlled retry',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        failure: const CustomerAuthFailure(
          CustomerAuthStatus.networkUnavailable,
        ),
      );
      await tester.pumpWidget(GFleetApp(authRepository: repo));
      await tester.pumpAndSettle();
      expect(find.textContaining('Connection unavailable'), findsOneWidget);
      repo.failure = null;
      await tapVisible(tester, find.text('Retry customer access'));
      expect(repo.establishCalls, 1);
      expect(find.textContaining('No backend authentication'), findsOneWidget);
      await tapVisible(tester, find.text('Continue'));
      await chooseTab(tester, 'Profile');
      expect(find.text('Local preview session'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Welcome to G-FLEET'), findsOneWidget);
    },
  );
}
