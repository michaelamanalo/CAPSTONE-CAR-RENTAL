import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../auth/customer_auth.dart';
import 'customer_profile.dart';
import '../../core/references/local_reference_registry.dart';
import '../../core/references/sgt_reference.dart';

final class CustomerProfileUnavailable implements Exception {
  const CustomerProfileUnavailable();
}

/// Future backend implementation must derive ownership and role on the server.
abstract interface class CustomerProfileRepository {
  Future<CustomerIdentity> restoreLocalIdentity();
  Future<CustomerProfile?> retrieve(CustomerIdentity owner);

  /// Idempotent for an owner. Existing registration must not be overwritten.
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  );
}

/// App-private, UNENCRYPTED development storage. No credentials or SDK tokens.
/// A real backend owner deliberately has no local profile fallback.
final class LocalCustomerProfileRepository
    implements CustomerProfileRepository {
  LocalCustomerProfileRepository({LocalReferenceRegistry? references})
    : _references = references ?? LocalReferenceRegistry();
  final LocalReferenceRegistry _references;
  Future<CustomerIdentity>? _identity;
  final _creates = <String, Future<CustomerProfile>>{};
  static const _identityKey = 'g_fleet.local_customer_identity.v1';
  String _profileKey(CustomerIdentity owner) =>
      'g_fleet.local_customer_profile.v1.local.${owner.userId}';

  @override
  Future<CustomerIdentity> restoreLocalIdentity() =>
      _identity ??= _restoreIdentity().catchError((Object error) {
        _identity = null;
        throw error;
      });
  Future<CustomerIdentity> _restoreIdentity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_identityKey);
      if (id == null) {
        id = _uuid();
        if (!await prefs.setString(_identityKey, id)) {
          throw const CustomerProfileUnavailable();
        }
      }
      if (!RegExp(
        r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
      ).hasMatch(id)) {
        throw const CustomerProfileUnavailable();
      }
      return CustomerIdentity(id, isBackend: false);
    } catch (_) {
      throw const CustomerProfileUnavailable();
    }
  }

  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) async {
    if (owner.isBackend) throw const CustomerProfileUnavailable();
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_profileKey(owner));
      if (stored == null) return null;
      var profile = CustomerProfile.fromJson(
        jsonDecode(stored) as Map<String, dynamic>,
      );
      if (!profile.belongsTo(owner)) throw const CustomerProfileUnavailable();
      final reference = await _references.assign(
        ReferenceKind.customer,
        profile.userId,
        existingReference: profile.referenceId,
      );
      if (profile.referenceId == null) {
        profile = profile.withReference(reference);
        if (!await prefs.setString(
          _profileKey(owner),
          jsonEncode(profile.toJson()),
        )) {
          throw const CustomerProfileUnavailable();
        }
      }
      return profile;
    } catch (_) {
      throw const CustomerProfileUnavailable();
    }
  }

  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) {
    if (owner.isBackend) {
      return Future.error(const CustomerProfileUnavailable());
    }
    final key = _profileKey(owner);
    return _creates[key] ??= _create(owner, registration).whenComplete(() {
      _creates.remove(key);
    });
  }

  Future<CustomerProfile> _create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) async {
    final existing = await retrieve(owner);
    if (existing != null) return existing;
    final details = registration.normalized;
    final now = DateTime.now().toUtc();
    final internalId = _uuid();
    final reference = await _references.assign(
      ReferenceKind.customer,
      internalId,
    );
    final profile = CustomerProfile(
      userId: internalId,
      authUserId: owner.userId,
      name: details.name,
      email: details.email,
      phoneNumber: details.phone,
      createdAt: now,
      updatedAt: now,
      isActive: true,
      isLocal: true,
      referenceId: reference,
    );
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(
      _profileKey(owner),
      jsonEncode(profile.toJson()),
    )) {
      throw const CustomerProfileUnavailable();
    }
    return profile;
  }
}

String _uuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
