import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/supabase_customer_auth_repository.dart';

Map<String, Object?> response({bool anonymous = true}) => {
  'access_token': 'synthetic-test-access',
  'refresh_token': 'synthetic-test-refresh',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': {
    'id': 'test-provider-id',
    'app_metadata': <String, Object?>{},
    'user_metadata': <String, Object?>{},
    'aud': 'authenticated',
    'created_at': '2026-11-27T00:00:00Z',
    'is_anonymous': anonymous,
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SDK persisted session restores without another signup', () async {
    SharedPreferences.setMockInitialValues({});
    var signups = 0;
    final transport = MockClient((request) async {
      if (request.url.path.endsWith('/signup')) signups++;
      return http.Response(
        jsonEncode(response()),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    Future<void> initialize() async {
      await Supabase.initialize(
        url: 'https://unused.invalid',
        publishableKey: 'public-placeholder',
        httpClient: transport,
        debug: false,
        authOptions: FlutterAuthClientOptions(
          detectSessionInUri: false,
          autoRefreshToken: false,
          localStorage: SharedPreferencesLocalStorage(
            persistSessionKey: 'test-sdk-session',
          ),
        ),
      );
    }

    await initialize();
    await Supabase.instance.client.auth.signInAnonymously();
    await Future<void>.delayed(Duration.zero);
    await Supabase.instance.dispose();
    await initialize();
    addTearDown(() => Supabase.instance.dispose());
    expect(
      Supabase.instance.client.auth.currentSession!.user.id,
      'test-provider-id',
    );
    expect(signups, 1);
  });

  test('adapter signs in anonymously without a CAPTCHA token', () async {
    SharedPreferences.setMockInitialValues({});
    final signupBodies = <Map<String, dynamic>>[];
    final client = SupabaseClient(
      'https://unused.invalid',
      'public-placeholder',
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/signup')) {
          signupBodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response(
          jsonEncode(response()),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repo = SupabaseCustomerAuthRepository.withClient(client);
    addTearDown(repo.dispose);
    await repo.initialize();
    expect(await repo.restore(), isNull);
    expect((await repo.establish()).userId, 'test-provider-id');
    expect(signupBodies, hasLength(1));
    expect(
      (signupBodies.single['gotrue_meta_security'] as Map)['captcha_token'],
      isNull,
    );
    expect((await repo.restore())!.isBackend, isTrue);
  });

  test('restores and refreshes an identity without duplicate signup', () async {
    var signups = 0;
    var refreshes = 0;
    final transport = MockClient((request) async {
      if (request.url.path.endsWith('/signup')) signups++;
      if (request.url.path.endsWith('/token')) refreshes++;
      return http.Response(
        jsonEncode(response()),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = SupabaseClient(
      'https://unused.invalid',
      'public-placeholder',
      httpClient: transport,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repo = SupabaseCustomerAuthRepository.withClient(client);
    addTearDown(repo.dispose);
    await repo.initialize();
    expect(await repo.restore(), isNull);
    expect((await repo.establish()).userId, 'test-provider-id');
    expect((await repo.restore())!.isBackend, isTrue);
    expect(signups, 1);
    client.auth.currentSession!.expiresAt = 1;
    expect((await repo.restore())!.userId, 'test-provider-id');
    expect(refreshes, 1);
    expect(signups, 1);
  });

  test('sanitizes disabled and rate-limited authentication errors', () async {
    final client = SupabaseClient(
      'https://unused.invalid',
      'public-placeholder',
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({'msg': 'private backend diagnostic'}),
          429,
        ),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repo = SupabaseCustomerAuthRepository.withClient(client);
    addTearDown(repo.dispose);
    await expectLater(
      repo.establish(),
      throwsA(
        isA<CustomerAuthFailure>().having(
          (e) => e.status,
          'status',
          CustomerAuthStatus.error,
        ),
      ),
    );
  });

  test('rejects non-anonymous identities', () async {
    final client = SupabaseClient(
      'https://unused.invalid',
      'public-placeholder',
      httpClient: MockClient(
        (_) async => http.Response(jsonEncode(response(anonymous: false)), 200),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repo = SupabaseCustomerAuthRepository.withClient(client);
    addTearDown(repo.dispose);
    await expectLater(repo.establish(), throwsA(isA<CustomerAuthFailure>()));
  });

  test('maps connectivity failures without exposing diagnostics', () async {
    final client = SupabaseClient(
      'https://unused.invalid',
      'public-placeholder',
      httpClient: MockClient(
        (_) async => throw const SocketException('private diagnostic'),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repo = SupabaseCustomerAuthRepository.withClient(client);
    addTearDown(repo.dispose);
    await expectLater(
      repo.establish(),
      throwsA(
        isA<CustomerAuthFailure>().having(
          (e) => e.status,
          'status',
          CustomerAuthStatus.networkUnavailable,
        ),
      ),
    );
  });
}
