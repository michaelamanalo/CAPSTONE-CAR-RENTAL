import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_controller.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';

const ownerA = CustomerIdentity('local-a', isBackend: false);
const ownerB = CustomerIdentity('local-b', isBackend: false);
const input = CustomerRegistration(
  name: '  Alex Cruz  ',
  email: ' alex@example.com ',
  phone: '0917 123-4567',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'PH mobile normalization accepts local and international formatting',
    () {
      for (final phone in [
        '09171234567',
        ' 0917 123-4567 ',
        '+63 917-123-4567',
      ]) {
        expect(CustomerRegistration.normalizePhone(phone), '+639171234567');
      }
      for (final phone in [
        '',
        '08171234567',
        '+63917123456',
        '+649171234567',
        '0917abc4567',
        '639171234567',
      ]) {
        expect(CustomerRegistration.normalizePhone(phone), isNull);
      }
      expect(input.normalized.name, 'Alex Cruz');
      expect(input.normalized.email, 'alex@example.com');
      expect(input.normalized.phone, '+639171234567');
    },
  );

  test(
    'local identity and idempotent profile survive repository recreation',
    () async {
      final repository = LocalCustomerProfileRepository();
      final owner = await repository.restoreLocalIdentity();
      final profile = await repository.create(owner, input);
      expect(profile.userId, isNot(owner.userId));
      expect(profile.authUserId, owner.userId);
      expect(profile.role, 'customer');
      expect(profile.isLocal, isTrue);
      expect(profile.isActive, isTrue);
      expect(profile.name, 'Alex Cruz');
      expect(profile.createdAt, profile.updatedAt);
      final restored = LocalCustomerProfileRepository();
      expect((await restored.restoreLocalIdentity()).userId, owner.userId);
      expect((await restored.retrieve(owner))?.userId, profile.userId);
      expect(
        (await restored.create(
          owner,
          const CustomerRegistration(
            name: 'Other',
            email: 'other@example.com',
            phone: '09991234567',
          ),
        )).userId,
        profile.userId,
      );
      expect(await restored.retrieve(ownerB), isNull);
      expect(
        () => restored.create(
          const CustomerIdentity('local-a', isBackend: true),
          input,
        ),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
    },
  );

  test(
    'corrupt, foreign and inactive stored profiles cannot reveal personal data',
    () async {
      final repository = LocalCustomerProfileRepository();
      final profile = await repository.create(ownerA, input);
      final prefs = await SharedPreferences.getInstance();
      final key = prefs.getKeys().singleWhere((key) => key.contains('profile'));
      for (final invalid in [
        '{broken',
        jsonEncode({...profile.toJson(), 'auth_user_id': 'someone-else'}),
        jsonEncode({...profile.toJson(), 'is_active': false}),
        jsonEncode({...profile.toJson(), 'role': 'admin'}),
      ]) {
        await prefs.setString(key, invalid);
        expect(
          () => repository.retrieve(ownerA),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        expect(
          () => repository.create(ownerA, input),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
      }
    },
  );
  test(
    'default backend profile repository never creates local backend profiles',
    () async {
      final repository = LocalCustomerProfileRepository();
      const backend = CustomerIdentity('backend-a', isBackend: true);
      expect(
        () => repository.retrieve(backend),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
      expect(
        () => repository.create(backend, input),
        throwsA(isA<CustomerProfileUnavailable>()),
      );
    },
  );

  test(
    'same owner refresh retains details without repeating profile retrieval',
    () async {
      final repository = ScriptedProfileRepository()
        ..result = sampleProfile(ownerA);
      final controller = CustomerProfileController(repository)
        ..accessAllowed = true;
      await controller.setOwner(ownerA);
      await controller.setOwner(
        const CustomerIdentity('local-a', isBackend: false),
      );
      expect(repository.reads, 1);
      expect(controller.profile?.name, 'Alex Cruz');
      await controller.setOwner(
        const CustomerIdentity('local-a', isBackend: true),
      );
      expect(controller.profile, isNull);
      expect(controller.error, isNotNull);
      controller.dispose();
    },
  );

  test('profile failures stay bounded and explicit retry can restore without new identity', () async {
    final repository = ScriptedProfileRepository()..fail = true;
    final controller = CustomerProfileController(repository)
      ..accessAllowed = true;
    await controller.setOwner(ownerA);
    expect(controller.error, isNotNull);
    expect(controller.profile, isNull);
    repository
      ..fail = false
      ..result = sampleProfile(ownerA);
    await controller.retry();
    expect(controller.profile?.authUserId, 'local-a');
    controller.dispose();
  });

  testWidgets(
    'profile submission timeout ignores late result and permits retry',
    (tester) async {
      final repository = PendingProfileRepository();
      final controller = CustomerProfileController(repository)
        ..accessAllowed = true;
      await controller.setOwner(ownerA);
      final save = controller.submit(input);
      await tester.pump(const Duration(seconds: 21));
      await save;
      expect(controller.saving, isFalse);
      expect(controller.error, isNotNull);
      repository.pending.complete(sampleProfile(ownerA));
      await tester.pump();
      expect(controller.profile, isNull);
      controller.dispose();
    },
  );
  test(
    'duplicate submit is bounded and stale owner cannot expose pending profile',
    () async {
      final repository = PendingProfileRepository();
      final controller = CustomerProfileController(repository)
        ..accessAllowed = true;
      await controller.setOwner(ownerA);
      final first = controller.submit(input);
      final second = controller.submit(input);
      expect(controller.saving, isTrue);
      expect(repository.creates, 1);
      await controller.setOwner(ownerB);
      repository.pending.complete(sampleProfile(ownerA));
      await Future.wait([first, second]);
      expect(controller.profile, isNull);
      expect(controller.owner?.userId, ownerB.userId);
      expect(controller.saving, isFalse);
      controller.dispose();
    },
  );
}

CustomerProfile sampleProfile(CustomerIdentity owner) => CustomerProfile(
  userId: '11111111-1111-4111-8111-111111111111',
  authUserId: owner.userId,
  name: 'Alex Cruz',
  email: 'alex@example.com',
  phoneNumber: '+639171234567',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  isActive: true,
  isLocal: !owner.isBackend,
);

class PendingProfileRepository implements CustomerProfileRepository {
  final pending = Completer<CustomerProfile>();
  int creates = 0;
  @override
  Future<CustomerIdentity> restoreLocalIdentity() async => ownerA;
  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) async => null;
  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) {
    creates++;
    return pending.future;
  }
}

class ScriptedProfileRepository implements CustomerProfileRepository {
  CustomerProfile? result;
  bool fail = false;
  int reads = 0;
  @override
  Future<CustomerIdentity> restoreLocalIdentity() async => ownerA;
  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) async {
    reads++;
    if (fail) throw const CustomerProfileUnavailable();
    return result;
  }

  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) async {
    if (fail) throw const CustomerProfileUnavailable();
    return result ?? sampleProfile(owner);
  }
}
