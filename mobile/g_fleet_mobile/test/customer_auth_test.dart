import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth_controller.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/auth/data/supabase_customer_auth_repository.dart';

const validPublishableKey = 'sb_publishable_0123456789abcdefghijklmnopqrstuv';

class FakeBackend extends MockCustomerAuthRepository {
  FakeBackend({super.identity, super.failure});
  @override
  Future<CustomerIdentity> establish() async {
    establishCalls++;
    if (failure != null) throw failure!;
    return identity = const CustomerIdentity('provider-a', isBackend: true);
  }
}

void main() {
  test('Late restoration cannot overwrite a newer auth event', () async {
    final repo = SlowRestore();
    final controller = CustomerAuthController(repo);
    addTearDown(controller.dispose);
    final starting = controller.start();
    await Future<void>.delayed(Duration.zero);
    repo.emit(const CustomerIdentity('new-owner', isBackend: true));
    await Future<void>.delayed(Duration.zero);
    repo.restored.complete(
      const CustomerIdentity('old-owner', isBackend: true),
    );
    await starting;
    expect(controller.verifiedUserId, 'new-owner');
    expect(repo.establishCalls, 0);
  });
  test('Definite signup rejection permits controlled retry', () async {
    final repo = RejectedSignup();
    final controller = CustomerAuthController(repo);
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.status, CustomerAuthStatus.error);
    await controller.start();
    expect(repo.establishCalls, 2);
    expect(controller.verifiedUserId, 'recovered');
  });
  test(
    'Initialization failure can retry without duplicate listeners',
    () async {
      final repo = FailedInitialization();
      final controller = CustomerAuthController(repo);
      addTearDown(controller.dispose);
      await controller.start();
      expect(controller.status, CustomerAuthStatus.error);
      await controller.start();
      expect(repo.initializations, 2);
      expect(repo.establishCalls, 1);
    },
  );
  test('configuration requires HTTPS, a public key, and explicit approval', () {
    expect(const SupabaseAuthConfiguration.environment().usable, isFalse);
    for (final url in [
      '',
      'http://example.test',
      'not a url',
      'https://user@example.test',
      'https://example.test/path',
      'https://example.test?query=1',
    ]) {
      expect(
        SupabaseAuthConfiguration(
          url: url,
          publicKey: validPublishableKey,
          approved: true,
        ).usable,
        isFalse,
      );
    }
    for (final key in [
      '',
      'sb_secret_private',
      'sb_publishable_short',
      'sb_publishable_contains spaces and punctuation! 123456789',
      'service-role',
    ]) {
      expect(
        SupabaseAuthConfiguration(
          url: 'https://example.test',
          publicKey: key,
          approved: true,
        ).usable,
        isFalse,
      );
    }
    expect(
      const SupabaseAuthConfiguration(
        url: 'https://example.test',
        publicKey: validPublishableKey,
        approved: false,
      ).usable,
      isFalse,
    );
    expect(
      const SupabaseAuthConfiguration(
        url: 'https://example.test',
        publicKey: validPublishableKey,
        approved: true,
      ).usable,
      isTrue,
    );
    expect(
      const SupabaseAuthConfiguration(
        url: 'https://example.test',
        publicKey: validPublishableKey,
        approved: true,
      ).createRepository(),
      isA<SupabaseCustomerAuthRepository>(),
    );
    final anonJwt = base64Url.encode(utf8.encode('{"role":"anon"}'));
    expect(
      SupabaseAuthConfiguration(
        url: 'https://example.test',
        publicKey: 'header.${anonJwt.replaceAll('=', '')}.signature',
        approved: true,
      ).usable,
      isTrue,
    );
    final serviceJwt = base64Url.encode(utf8.encode('{"role":"service_role"}'));
    expect(
      SupabaseAuthConfiguration(
        url: 'https://example.test',
        publicKey: 'header.${serviceJwt.replaceAll('=', '')}.signature',
        approved: true,
      ).usable,
      isFalse,
    );
    expect(
      const SupabaseAuthConfiguration(
        url: 'http://example.test',
        publicKey: validPublishableKey,
        approved: true,
      ).usable,
      isFalse,
    );
  });
  test('Restored identity avoids signup and repeated/concurrent startup is single-flight', () async {
    final repo = FakeBackend(
      identity: const CustomerIdentity('existing', isBackend: true),
    );
    final controller = CustomerAuthController(repo);
    addTearDown(controller.dispose);
    await Future.wait([
      controller.start(),
      controller.start(),
      controller.start(),
    ]);
    await controller.start();
    expect(repo.establishCalls, 0);
    expect(repo.restoreCalls, 1);
    expect(controller.verifiedUserId, 'existing');
  });
  test(
    'First launch establishes once and SDK state changes invalidate identity',
    () async {
      final repo = FakeBackend();
      final controller = CustomerAuthController(repo);
      addTearDown(controller.dispose);
      await controller.start();
      expect(repo.establishCalls, 1);
      expect(controller.verifiedUserId, 'provider-a');
      repo.emit(const CustomerIdentity('provider-b', isBackend: true));
      await Future<void>.delayed(Duration.zero);
      expect(controller.verifiedUserId, 'provider-b');
      repo.emit(null);
      await Future<void>.delayed(Duration.zero);
      expect(controller.verifiedUserId, isNull);
      await controller.start();
      expect(repo.establishCalls, 1);
      expect(controller.status, CustomerAuthStatus.recoveryRequired);
    },
  );
  test('Mock identity never authorizes backend access', () async {
    final controller = CustomerAuthController(MockCustomerAuthRepository());
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.status, CustomerAuthStatus.preview);
    expect(controller.verifiedUserId, isNull);
  });
  test('Network restore failure retries same identity without creating replacement', () async {
    final repo = FakeBackend(
      identity: const CustomerIdentity('old', isBackend: true),
      failure: const CustomerAuthFailure(CustomerAuthStatus.networkUnavailable),
    );
    final controller = CustomerAuthController(repo);
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.status, CustomerAuthStatus.networkUnavailable);
    expect(controller.verifiedUserId, isNull);
    repo.failure = null;
    await controller.start();
    expect(controller.verifiedUserId, 'old');
    expect(repo.establishCalls, 0);
  });
  test('Ambiguous signup failure never retries account creation', () async {
    final repo = AmbiguousSignup();
    final controller = CustomerAuthController(repo);
    addTearDown(controller.dispose);
    await controller.start();
    expect(controller.status, CustomerAuthStatus.error);
    await controller.start();
    expect(repo.establishCalls, 1);
    expect(controller.status, CustomerAuthStatus.recoveryRequired);
  });
  test(
    'Missing config remains explicit and disposed initialization is safe',
    () async {
      final controller = CustomerAuthController(
        const UnconfiguredAuthRepository(),
      );
      await controller.start();
      expect(controller.status, CustomerAuthStatus.configurationUnavailable);
      expect(controller.verifiedUserId, isNull);
      controller.dispose();
      final repo = DelayedInitialization();
      final delayed = CustomerAuthController(repo);
      final starting = delayed.start();
      delayed.dispose();
      repo.ready.complete();
      await starting;
      expect(repo.restoreCalls, 0);
    },
  );
}

class AmbiguousSignup extends FakeBackend {
  @override
  Future<CustomerIdentity> establish() async {
    establishCalls++;
    throw const CustomerAuthFailure(CustomerAuthStatus.error);
  }
}

class DelayedInitialization extends FakeBackend {
  final ready = Completer<void>();
  @override
  Future<void> initialize() => ready.future;
}

class RejectedSignup extends FakeBackend {
  @override
  Future<CustomerIdentity> establish() async {
    establishCalls++;
    if (establishCalls == 1) {
      throw const CustomerAuthFailure(
        CustomerAuthStatus.error,
        signupRejected: true,
      );
    }
    return identity = const CustomerIdentity('recovered', isBackend: true);
  }
}

class FailedInitialization extends FakeBackend {
  int initializations = 0;
  @override
  Future<void> initialize() async {
    if (++initializations == 1) {
      throw StateError('simulated initialization failure');
    }
  }
}

class SlowRestore extends FakeBackend {
  final restored = Completer<CustomerIdentity?>();
  @override
  Future<CustomerIdentity?> restore() => restored.future;
}
