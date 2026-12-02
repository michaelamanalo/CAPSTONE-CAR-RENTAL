import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/supabase_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/auth/data/customer_identity_history.dart';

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
  test('SDK persisted session restores across client recreation without another signup', () async {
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
    // SDK persistence listener is asynchronous.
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
  test('SDK adapter establishes anonymous identity, restores and refreshes without signup duplication', () async {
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
    final supplier = _TestCaptchaSupplier('test-token');
    final repo = SupabaseCustomerAuthRepository.withClient(
      client,
      captchaTokenSupplier: supplier,
    );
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
    expect(supplier.calls, 1);
  });
  test(
    'SDK adapter forwards an ephemeral captcha token only to signup',
    () async {
      SharedPreferences.setMockInitialValues({});
      final bodies = <Map<String, dynamic>>[];
      final client = SupabaseClient(
        'https://unused.invalid',
        'public-placeholder',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/signup')) {
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          }
          return http.Response(
            jsonEncode(response()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final supplier = _TestCaptchaSupplier('one-time-test-token');
      final repo = SupabaseCustomerAuthRepository.withClient(
        client,
        captchaTokenSupplier: supplier,
      );
      addTearDown(repo.dispose);
      await repo.initialize();
      expect(await repo.restore(), isNull);
      await repo.establish();
      expect(supplier.calls, 1);
      expect(bodies.single['gotrue_meta_security'], {
        'captcha_token': 'one-time-test-token',
      });
      expect((await repo.restore())!.isBackend, isTrue);
      expect(supplier.calls, 1);
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getKeys().map(preferences.get);
      expect(stored, isNot(contains('one-time-test-token')));
    },
  );
  test(
    'a rejected or expired token is replaced on explicit signup retry',
    () async {
      SharedPreferences.setMockInitialValues({});
      var signupCount = 0;
      final tokens = _SequenceCaptchaSupplier(['expired-token', 'fresh-token']);
      final bodies = <Map<String, dynamic>>[];
      final client = SupabaseClient(
        'https://unused.invalid',
        'public-placeholder',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/signup')) {
            signupCount++;
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            if (signupCount == 1) {
              return http.Response(jsonEncode({'msg': 'captcha expired'}), 400);
            }
          }
          return http.Response(
            jsonEncode(response()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final repo = SupabaseCustomerAuthRepository.withClient(
        client,
        captchaTokenSupplier: tokens,
      );
      addTearDown(repo.dispose);
      await repo.initialize();
      await expectLater(repo.establish(), throwsA(isA<CustomerAuthFailure>()));
      await repo.establish();
      expect(tokens.calls, 2);
      expect(signupCount, 2);
      expect(
        bodies.map(
          (body) => (body['gotrue_meta_security'] as Map)['captcha_token'],
        ),
        ['expired-token', 'fresh-token'],
      );
    },
  );
  test(
    'cancelled challenge does not record an ambiguous signup attempt',
    () async {
      SharedPreferences.setMockInitialValues({});
      final client = SupabaseClient(
        'https://unused.invalid',
        'public-placeholder',
        httpClient: MockClient((_) async {
          fail('signup must not be sent when challenge is cancelled');
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final repo = SupabaseCustomerAuthRepository.withClient(
        client,
        history: await CustomerIdentityHistory.load('cancel-test'),
        captchaTokenSupplier: _TestCaptchaSupplier(null),
      );
      addTearDown(repo.dispose);
      await repo.initialize();
      await expectLater(repo.establish(), throwsA(isA<CustomerAuthFailure>()));
      expect(repo.history!.mayExist, isFalse);
    },
  );
  test(
    'SDK adapter sanitizes disabled/rate-limited authentication errors',
    () async {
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
      final repo = SupabaseCustomerAuthRepository.withClient(
        client,
        captchaTokenSupplier: _TestCaptchaSupplier('test-token'),
      );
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
    },
  );
  test('SDK adapter denies non-anonymous identities', () async {
    final client = SupabaseClient(
      'https://unused.invalid',
      'public-placeholder',
      httpClient: MockClient(
        (_) async => http.Response(jsonEncode(response(anonymous: false)), 200),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repo = SupabaseCustomerAuthRepository.withClient(
      client,
      captchaTokenSupplier: _TestCaptchaSupplier('test-token'),
    );
    addTearDown(repo.dispose);
    await expectLater(repo.establish(), throwsA(isA<CustomerAuthFailure>()));
  });
  test(
    'SDK adapter maps connectivity failure without exposing diagnostics',
    () async {
      final client = SupabaseClient(
        'https://unused.invalid',
        'public-placeholder',
        httpClient: MockClient(
          (_) async => throw const SocketException('private diagnostic'),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final repo = SupabaseCustomerAuthRepository.withClient(
        client,
        captchaTokenSupplier: _TestCaptchaSupplier('test-token'),
      );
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
    },
  );
}

class _TestCaptchaSupplier implements CaptchaTokenSupplier {
  _TestCaptchaSupplier(this.token);
  final String? token;
  int calls = 0;

  @override
  Future<String?> requestToken() async {
    calls++;
    return token;
  }
}

class _SequenceCaptchaSupplier implements CaptchaTokenSupplier {
  _SequenceCaptchaSupplier(this.tokens);
  final List<String> tokens;
  var calls = 0;

  @override
  Future<String?> requestToken() async => tokens[calls++];
}
