import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/customer_identity_history.dart';
import 'package:g_fleet_mobile/features/auth/data/supabase_customer_auth_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Nonsecret history survives repository recreation and denies silent replacement', () async {
    SharedPreferences.setMockInitialValues({});
    final history = await CustomerIdentityHistory.load('test-project');
    expect(history.mayExist, isFalse);
    await history.recordAttempt();
    final reopened = await CustomerIdentityHistory.load('test-project');
    expect(reopened.mayExist, isTrue);
    final repo = SupabaseCustomerAuthRepository.withClient(
      SupabaseClient(
        'https://unused.invalid',
        'public-placeholder',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
      history: reopened,
    );
    addTearDown(repo.dispose);
    await expectLater(
      repo.restore(),
      throwsA(
        isA<CustomerAuthFailure>().having(
          (e) => e.status,
          'status',
          CustomerAuthStatus.recoveryRequired,
        ),
      ),
    );
    await reopened.rejectAttempt();
    expect(await repo.restore(), isNull);
    expect(
      (await CustomerIdentityHistory.load('other-project')).mayExist,
      isFalse,
    );
  });
}
