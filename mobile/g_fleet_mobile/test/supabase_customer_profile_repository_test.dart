import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';
import 'package:g_fleet_mobile/features/profile/supabase_customer_profile_repository.dart';

const backendOwner = CustomerIdentity(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  isBackend: true,
);
const registration = CustomerRegistration(
  name: '  Maria Santos  ',
  email: ' maria@example.com ',
  phone: '0917 123-4567',
);

Map<String, Object?> backendProfile() => {
  'user_id': 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'auth_user_id': backendOwner.userId,
  'name': 'Maria Santos',
  'email': 'maria@example.com',
  'phone_number': '+639171234567',
  'role': 'customer',
  'is_active': true,
  'created_at': '2026-12-02T12:30:00.123456',
  'updated_at': '2026-12-02T04:30:01+00:00',
};

http.Response jsonResponse(Object? value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, Object?> authResponse({String? id, bool anonymous = true}) => {
  'access_token':
      'eyJhbGciOiJub25lIn0.${base64Url.encode(utf8.encode(jsonEncode({'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600}))).replaceAll('=', '')}.synthetic-test-signature',
  'refresh_token': 'synthetic-test-refresh',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': {
    'id': id ?? backendOwner.userId,
    'app_metadata': <String, Object?>{},
    'user_metadata': <String, Object?>{},
    'aud': 'authenticated',
    'created_at': '2026-12-02T00:00:00Z',
    'is_anonymous': anonymous,
  },
};

Future<SupabaseClient> profileClient(
  Future<http.Response> Function(http.Request) handler, {
  bool signedIn = true,
  bool anonymous = true,
  bool disposeClient = true,
}) async {
  final client = SupabaseClient(
    'https://unused.invalid',
    'public-placeholder',
    httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/signup')) {
        return jsonResponse(authResponse(anonymous: anonymous));
      }
      final response = await handler(request);
      return http.Response.bytes(
        response.bodyBytes,
        response.statusCode,
        headers: response.headers,
        request: request,
      );
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    postgrestOptions: const PostgrestClientOptions(),
  );
  if (disposeClient) addTearDown(client.dispose);
  if (signedIn) await client.auth.signInAnonymously();
  return client;
}

void main() {
  test(
    'retrieval filters only authenticated owner and parses database timestamps',
    () async {
      final client = await profileClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/rest/v1/USERS');
        expect(
          request.url.queryParameters['auth_user_id'],
          'eq.${backendOwner.userId}',
        );
        expect(request.url.queryParameters.containsKey('role'), isFalse);
        expect(request.url.queryParameters.containsKey('is_active'), isFalse);
        return jsonResponse([backendProfile()]);
      });
      final repo = SupabaseCustomerProfileRepository(client: () => client);
      final profile = (await repo.retrieve(backendOwner))!;
      expect(profile.userId, 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
      expect(profile.authUserId, backendOwner.userId);
      expect(profile.isLocal, isFalse);
      expect(profile.belongsTo(backendOwner), isTrue);
      expect(profile.createdAt, DateTime.utc(2026, 12, 2, 4, 30, 0, 123, 456));
      expect(profile.updatedAt, DateTime.utc(2026, 12, 2, 4, 30, 1));
    },
  );

  test('missing profile requires registration', () async {
    final client = await profileClient((_) async => jsonResponse([]));
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    expect(await repo.retrieve(backendOwner), isNull);
  });

  test('registration sends exactly three normalized inputs and validates server result', () async {
    final client = await profileClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/rest/v1/rpc/gfleet_customer_register');
      expect(jsonDecode(request.body), {
        'p_name': 'Maria Santos',
        'p_email': 'maria@example.com',
        'p_phone_number': '+639171234567',
      });
      return jsonResponse([backendProfile()]);
    });
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    final profile = await repo.create(backendOwner, registration);
    expect(profile.belongsTo(backendOwner), isTrue);
    expect(profile.name, 'Maria Santos');
  });

  test('duplicate registration is single flight and retry accepts existing server profile', () async {
    final pending = Completer<http.Response>();
    var requests = 0;
    final client = await profileClient((_) {
      requests++;
      return requests == 1
          ? pending.future
          : Future.value(jsonResponse([backendProfile()]));
    });
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    final first = repo.create(backendOwner, registration);
    final duplicate = repo.create(backendOwner, registration);
    expect(identical(first, duplicate), isTrue);
    pending.complete(jsonResponse([backendProfile()]));
    expect((await first).userId, (await duplicate).userId);
    expect(requests, 1);
    expect(
      (await repo.create(backendOwner, registration)).userId,
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    );
    expect(requests, 2);
  });

  test(
    'local owner cannot join a backend registration with the same identifier',
    () async {
      final pending = Completer<http.Response>();
      final client = await profileClient((_) => pending.future);
      final repo = SupabaseCustomerProfileRepository(client: () => client);
      final backend = repo.create(backendOwner, registration);
      final local = repo.create(
        CustomerIdentity(backendOwner.userId, isBackend: false),
        registration,
      );
      final assertion = expectLater(
        local,
        throwsA(isA<CustomerProfileUnavailable>()),
      );
      pending.complete(jsonResponse([backendProfile()]));
      expect((await backend).isLocal, isFalse);
      await assertion;
    },
  );

  final invalidFields = <String, Object?>{
    'auth_user_id': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
    'user_id': backendOwner.userId,
    'role': 'staff',
    'is_active': false,
    'name': ' Maria Santos',
    'email': null,
    'phone_number': '09171234567',
    'created_at': '2026-12-02T12:30:00Z',
    'updated_at': '2026-12-02T12:30:01',
  };
  for (final field in invalidFields.entries) {
    test('rejects invalid returned ${field.key} on read and create', () async {
      final row = backendProfile()..[field.key] = field.value;
      final client = await profileClient((_) async => jsonResponse([row]));
      final repo = SupabaseCustomerProfileRepository(client: () => client);
      await expectLater(
        repo.retrieve(backendOwner),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
      await expectLater(
        repo.create(backendOwner, registration),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
    });
  }
  for (final role in ['admin', 'Customer', null]) {
    test('rejects unexpected role $role', () async {
      final client = await profileClient(
        (_) async => jsonResponse([backendProfile()..['role'] = role]),
      );
      final repo = SupabaseCustomerProfileRepository(client: () => client);
      await expectLater(
        repo.retrieve(backendOwner),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
    });
  }
  for (final malformed in <Object?>[
    null,
    {},
    [backendProfile(), backendProfile()],
    ['not a profile'],
    [backendProfile()..remove('updated_at')],
    [backendProfile()..['created_at'] = '2026-02-30T12:30:00'],
    [backendProfile()..['updated_at'] = '2026-02-30T12:30:00Z'],
    [backendProfile()..['updated_at'] = '2026-12-02T04:00:00Z'],
  ]) {
    test('rejects malformed backend result ${jsonEncode(malformed)}', () async {
      final client = await profileClient((_) async => jsonResponse(malformed));
      final repo = SupabaseCustomerProfileRepository(client: () => client);
      await expectLater(
        repo.retrieve(backendOwner),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
      await expectLater(
        repo.create(backendOwner, registration),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
    });
  }
  test('empty RPC response never counts as saved registration', () async {
    final client = await profileClient((_) async => jsonResponse([]));
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    await expectLater(
      repo.create(backendOwner, registration),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
  });

  for (final status in [401, 403, 404, 422, 500]) {
    test(
      'sanitizes $status backend failure and permits explicit retry',
      () async {
        var fail = true;
        final client = await profileClient(
          (_) async => fail
              ? jsonResponse({
                  'code': status == 404 ? 'PGRST202' : '42501',
                  'message': 'private backend details',
                }, status)
              : jsonResponse([backendProfile()]),
        );
        final repo = SupabaseCustomerProfileRepository(client: () => client);
        await expectLater(
          repo.create(backendOwner, registration),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        fail = false;
        expect(
          (await repo.create(
            backendOwner,
            registration,
          )).belongsTo(backendOwner),
          isTrue,
        );
      },
    );
  }

  test('network failures remain sanitized', () async {
    final client = await profileClient(
      (_) async => throw const SocketException('private host'),
    );
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    await expectLater(
      repo.retrieve(backendOwner),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
    await expectLater(
      repo.create(backendOwner, registration),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
  });

  test('missing SDK expiry fails closed before profile request', () async {
    var requests = 0;
    final client = await profileClient((_) async {
      requests++;
      return jsonResponse([backendProfile()]);
    });
    client.auth.currentSession!.expiresAt = null;
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    await expectLater(
      repo.retrieve(backendOwner),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
    expect(requests, 0);
  });
  for (final signedIn in [false, true]) {
    test(
      'denies ${signedIn ? 'expired' : 'missing'} authentication without profile request',
      () async {
        var requests = 0;
        final client = await profileClient((_) async {
          requests++;
          return jsonResponse([backendProfile()]);
        }, signedIn: signedIn);
        if (signedIn) client.auth.currentSession!.expiresAt = 1;
        final repo = SupabaseCustomerProfileRepository(client: () => client);
        await expectLater(
          repo.retrieve(backendOwner),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        await expectLater(
          repo.create(backendOwner, registration),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        expect(requests, 0);
      },
    );
  }
  test('denies non-anonymous identity without profile request', () async {
    var requests = 0;
    final client = await profileClient((_) async {
      requests++;
      return jsonResponse([backendProfile()]);
    }, anonymous: false);
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    await expectLater(
      repo.retrieve(backendOwner),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
    expect(requests, 0);
  });
  test(
    'rejects caller identity differing from current SDK owner before request',
    () async {
      var requests = 0;
      final client = await profileClient((_) async {
        requests++;
        return jsonResponse([backendProfile()]);
      });
      final repo = SupabaseCustomerProfileRepository(client: () => client);
      await expectLater(
        repo.create(
          const CustomerIdentity(
            'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
            isBackend: true,
          ),
          registration,
        ),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
      expect(requests, 0);
    },
  );
  for (final creating in [false, true]) {
    test(
      'rejects response after session expires during ${creating ? 'create' : 'read'}',
      () async {
        final pending = Completer<http.Response>();
        final started = Completer<void>();
        final client = await profileClient((_) {
          started.complete();
          return pending.future;
        });
        final repo = SupabaseCustomerProfileRepository(client: () => client);
        final operation = creating
            ? repo.create(backendOwner, registration)
            : repo.retrieve(backendOwner);
        final assertion = expectLater(
          operation,
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        await started.future;
        client.auth.currentSession!.expiresAt = 1;
        pending.complete(jsonResponse([backendProfile()]));
        await assertion;
      },
    );
  }

  for (final creating in [false, true]) {
    test(
      'rejects response after SDK owner changes during ${creating ? 'create' : 'read'}',
      () async {
        final pending = Completer<http.Response>();
        final started = Completer<void>();
        final client = await profileClient((_) {
          started.complete();
          return pending.future;
        });
        final repo = SupabaseCustomerProfileRepository(client: () => client);
        final operation = creating
            ? repo.create(backendOwner, registration)
            : repo.retrieve(backendOwner);
        final assertion = expectLater(
          operation,
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        await started.future;
        await client.auth.recoverSession(
          jsonEncode(authResponse(id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')),
        );
        pending.complete(jsonResponse([backendProfile()]));
        await assertion;
      },
    );
  }

  test(
    '20 second timeout ignores late RPC response and permits an explicit retry',
    () async {
      final pending = Completer<http.Response>();
      var requests = 0;
      final client = await profileClient((_) {
        requests++;
        return requests == 1
            ? pending.future
            : Future.value(jsonResponse([backendProfile()]));
      });
      final repo = SupabaseCustomerProfileRepository(client: () => client);
      final operation = repo.create(backendOwner, registration);
      final assertion = expectLater(
        operation,
        throwsA(isA<CustomerProfileUnavailable>()),
      );
      await assertion;
      pending.complete(jsonResponse([backendProfile()]));
      await Future<void>.delayed(Duration.zero);
      final retry = repo.create(backendOwner, registration);
      expect((await retry).belongsTo(backendOwner), isTrue);
      expect(requests, 2);
    },
  );

  test('invalid registration never reaches network', () async {
    var requests = 0;
    final client = await profileClient((_) async {
      requests++;
      return jsonResponse([backendProfile()]);
    });
    final repo = SupabaseCustomerProfileRepository(client: () => client);
    await expectLater(
      repo.create(
        backendOwner,
        const CustomerRegistration(name: '', email: 'bad', phone: 'x'),
      ),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
    expect(requests, 0);
  });
  test('lazy unavailable client and local identity are sanitized', () async {
    final repo = SupabaseCustomerProfileRepository(
      client: () => throw StateError('private initialization state'),
    );
    await expectLater(
      repo.retrieve(backendOwner),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
    await expectLater(
      repo.create(backendOwner, registration),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
    await expectLater(
      repo.restoreLocalIdentity(),
      throwsA(isA<CustomerProfileUnavailable>()),
    );
  });
}
