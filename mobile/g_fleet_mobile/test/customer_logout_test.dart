import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth_controller.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth_scope.dart';
import 'package:g_fleet_mobile/features/auth/customer_session.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/profile/presentation/customer_profile_screen.dart';

const backendOwner = CustomerIdentity('backend-owner-a', isBackend: true);

class LogoutAuth extends MockCustomerAuthRepository {
  LogoutAuth({super.identity});
  int logoutCalls = 0;
  bool failLogout = false;
  Completer<void>? logoutGate;
  @override
  Future<void> signOut() async {
    logoutCalls++;
    await logoutGate?.future;
    if (failLogout) throw StateError('private provider failure');
    await super.signOut();
  }
}

Future<CustomerAuthController> mountLogout(
  WidgetTester tester,
  LogoutAuth repository,
) async {
  final auth = CustomerAuthController(repository);
  addTearDown(auth.dispose);
  await auth.start();
  await tester.pumpWidget(
    CustomerAuthScope(
      controller: auth,
      child: MaterialApp(
        home: Scaffold(
          body: CustomerProfileScreen(
            session: const LocalPreviewSession(1),
            onViewBookings: () {},
            onExitDemo: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> openLogout(WidgetTester tester) async {
  final action = find.widgetWithText(OutlinedButton, 'Log out');
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'debug backend logout requires confirmation and cancel keeps identity',
    (tester) async {
      final repo = LogoutAuth(identity: backendOwner);
      final auth = await mountLogout(tester, repo);
      await openLogout(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('permanently'), findsOneWidget);
      expect(
        find.textContaining('Entering the same contact details cannot restore'),
        findsOneWidget,
      );
      expect(repo.logoutCalls, 0);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(auth.verifiedUserId, 'backend-owner-a');
      expect(repo.logoutCalls, 0);
    },
  );
  testWidgets(
    'recovered local debug context keeps confirmation and controlled failure',
    (tester) async {
      final repo = LogoutAuth(
        identity: const CustomerIdentity('local-owner', isBackend: false),
      )..failLogout = true;
      final auth = await mountLogout(tester, repo);
      await openLogout(tester);
      expect(find.textContaining('Saved bookings'), findsOneWidget);
      expect(repo.logoutCalls, 0);
      await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
      await tester.pumpAndSettle();
      expect(auth.identity?.userId, 'local-owner');
      expect(repo.logoutCalls, 1);
      expect(find.text('Could not log out. Please try again.'), findsOneWidget);
      expect(find.textContaining('private provider failure'), findsNothing);
    },
  );
  testWidgets('confirmation from a previous owner cannot log out a new owner', (
    tester,
  ) async {
    final repo = LogoutAuth(identity: backendOwner);
    final auth = await mountLogout(tester, repo);
    await openLogout(tester);
    repo.emit(const CustomerIdentity('backend-owner-b', isBackend: true));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(repo.logoutCalls, 0);
    expect(auth.verifiedUserId, 'backend-owner-b');
  });
  testWidgets(
    'repeated confirmation callbacks sign out once without extra navigation',
    (tester) async {
      final repo = LogoutAuth(identity: backendOwner)
        ..logoutGate = Completer<void>();
      await mountLogout(tester, repo);
      await openLogout(tester);
      final confirm = tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Log out'))
          .onPressed!;
      confirm();
      confirm();
      await tester.pumpAndSettle();
      expect(repo.logoutCalls, 1);
      repo.logoutGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CustomerProfileScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('backend recovery context does not offer a customer logout', (
    tester,
  ) async {
    final repo = LogoutAuth(identity: backendOwner);
    await mountLogout(tester, repo);
    repo.emitNetworkFailure();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Log out'), findsNothing);
  });
}
