import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth_controller.dart';
import 'package:g_fleet_mobile/features/profile/presentation/debug_customer_logout_button.dart';

import 'customer_logout_test.dart' show LogoutAuth, backendOwner, mountLogout;

class UnavailableLogoutContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Non-debug logout must return before reading auth context.',
  );
}

void main() {
  const expectedMode = String.fromEnvironment(
    'LOGOUT_MODE_EXPECTED',
    defaultValue: 'debug',
  );
  const debugAllowed = expectedMode == 'debug';
  test('compiled build mode is the requested mode', () {
    expect(kDebugMode, debugAllowed);
    expect(kProfileMode, expectedMode == 'profile');
    expect(kReleaseMode, expectedMode == 'release');
  });
  for (final backend in [false, true]) {
    test('customer action enforces build guard for backend=$backend', () async {
      final repo = LogoutAuth(
        identity: CustomerIdentity('owner', isBackend: backend),
      );
      final auth = CustomerAuthController(repo);
      addTearDown(auth.dispose);
      await auth.start();
      expect(auth.canCustomerSignOut, debugAllowed);
      expect(
        await auth.signOutFromCustomer(
          expectedIdentityEpoch: auth.identityEpoch,
        ),
        debugAllowed,
      );
      expect(repo.logoutCalls, debugAllowed ? 1 : 0);
      expect(auth.identity?.userId, debugAllowed ? null : 'owner');
    });
  }
  test(
    'provider invalidation and internal signout are not blocked by build mode',
    () async {
      final repo = LogoutAuth(identity: backendOwner);
      final auth = CustomerAuthController(repo);
      addTearDown(auth.dispose);
      await auth.start();
      repo.emit(null);
      await Future<void>.delayed(Duration.zero);
      expect(auth.identity, isNull);
      expect(auth.status, CustomerAuthStatus.recoveryRequired);
      repo.emit(backendOwner);
      await Future<void>.delayed(Duration.zero);
      expect(await auth.signOut(), isTrue);
      expect(repo.logoutCalls, 1);
    },
  );
  if (kReleaseMode) {
    test('release control builds no customer action or auth dependency', () {
      final state = const DebugCustomerLogoutButton().createState();
      // Exercise the real release early return without Flutter's debug focus tree.
      // ignore: invalid_use_of_protected_member
      expect(state.build(UnavailableLogoutContext()), isA<SizedBox>());
    });
  } else {
    testWidgets('profile logout visibility follows compiled build guard', (
      tester,
    ) async {
      await mountLogout(tester, LogoutAuth(identity: backendOwner));
      expect(
        find.widgetWithText(OutlinedButton, 'Log out'),
        debugAllowed ? findsOneWidget : findsNothing,
      );
    });
  }
}
