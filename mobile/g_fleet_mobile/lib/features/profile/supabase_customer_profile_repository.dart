import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/customer_auth.dart';
import 'customer_profile.dart';
import 'customer_profile_repository.dart';
import '../../core/references/sgt_reference.dart';

/// Backend ownership is checked against the SDK session, never stored contacts.
final class SupabaseCustomerProfileRepository
    implements CustomerProfileRepository {
  SupabaseCustomerProfileRepository({required this.client});

  // Resolve after auth initialization; constructing the app must not touch the
  // Supabase singleton or start authentication/profile traffic.
  final SupabaseClient Function() client;
  final _creates = <String, Future<CustomerProfile>>{};
  static const _fields =
      'user_id,auth_user_id,name,email,phone_number,role,is_active,created_at,updated_at';
  static final _uuid = RegExp(
    r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
  );

  void _checkOwner(SupabaseClient client, CustomerIdentity owner) {
    final session = client.auth.currentSession;
    if (!owner.isBackend ||
        !_uuid.hasMatch(owner.userId) ||
        session == null ||
        session.expiresAt == null ||
        session.isExpired ||
        !session.user.isAnonymous ||
        session.user.id != owner.userId ||
        client.auth.currentUser?.id != owner.userId) {
      throw const CustomerProfileUnavailable();
    }
  }

  Future<T> _guard<T>(
    CustomerIdentity owner,
    Future<T> Function(SupabaseClient) operation,
  ) async {
    try {
      final sdk = client();
      _checkOwner(sdk, owner);
      final result = await operation(sdk).timeout(const Duration(seconds: 20));
      _checkOwner(sdk, owner);
      return result;
    } catch (_) {
      // Raw HTTP, PostgREST and parsing errors may contain customer information.
      throw const CustomerProfileUnavailable();
    }
  }

  @override
  Future<CustomerIdentity> restoreLocalIdentity() =>
      Future.error(const CustomerProfileUnavailable());

  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) =>
      _guard(owner, (client) async {
        final rows = await client
            .from('USERS')
            .select(_fields)
            .eq('auth_user_id', owner.userId);
        // Do not filter role/active: an unexpected visible profile is rejected.
        if (rows.isEmpty) return null;
        if (rows.length != 1) throw const CustomerProfileUnavailable();
        return _profile(rows.single, owner);
      });

  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) {
    if (!owner.isBackend) {
      return Future.error(const CustomerProfileUnavailable());
    }
    return _creates[owner.userId] ??=
        _guard(owner, (client) async {
          final details = registration.normalized;
          final result = await client.rpc(
            'gfleet_customer_register',
            params: {
              'p_name': details.name,
              'p_email': details.email,
              'p_phone_number': details.phone,
            },
          );
          // Proposed SETOF response: a successful create/retry returns exactly one row.
          if (result is! List || result.length != 1 || result.single is! Map) {
            throw const CustomerProfileUnavailable();
          }
          return _profile(
            Map<String, dynamic>.from(result.single as Map),
            owner,
          );
        }).whenComplete(() {
          _creates.remove(owner.userId);
        });
  }

  CustomerProfile _profile(Map<String, dynamic> row, CustomerIdentity owner) {
    if (row['role'] != 'customer' || row['is_active'] != true) {
      throw const CustomerProfileUnavailable();
    }
    // Local persistence has a required prototype marker and UTC timestamps;
    // database data needs an explicit, separate mapping at this trust boundary.
    final profile = CustomerProfile(
      userId: row['user_id'] as String,
      authUserId: row['auth_user_id'] as String,
      name: row['name'] as String,
      email: row['email'] as String,
      phoneNumber: row['phone_number'] as String,
      createdAt: _timestamp(row['created_at'], manila: true),
      updatedAt: _timestamp(row['updated_at'], manila: false),
      isActive: true,
      isLocal: false,
      referenceId: SgtReference.readOptional(
        row['reference_id'],
        ReferenceKind.customer,
      ),
    );
    if (!profile.belongsTo(owner)) throw const CustomerProfileUnavailable();
    return profile;
  }

  DateTime _timestamp(Object? value, {required bool manila}) {
    if (value is! String) throw const CustomerProfileUnavailable();
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?(Z|[+-]\d{2}:\d{2})?$',
    ).firstMatch(value);
    if (match == null || (match[8] == null) != manila) {
      throw const CustomerProfileUnavailable();
    }
    final parts = [for (var i = 1; i <= 6; i++) int.parse(match[i]!)];
    final micros = int.parse((match[7] ?? '').padRight(6, '0'));
    final wall = DateTime.utc(
      parts[0],
      parts[1],
      parts[2],
      parts[3],
      parts[4],
      parts[5],
      micros ~/ 1000,
      micros % 1000,
    );
    // DateTime.parse normalizes invalid dates (e.g. February 30); reject them.
    if (wall.year != parts[0] ||
        wall.month != parts[1] ||
        wall.day != parts[2] ||
        wall.hour != parts[3] ||
        wall.minute != parts[4] ||
        wall.second != parts[5]) {
      throw const CustomerProfileUnavailable();
    }
    if (manila) return wall.subtract(const Duration(hours: 8));
    final zone = match[8]!;
    if (zone != 'Z' &&
        (int.parse(zone.substring(1, 3)) > 23 ||
            int.parse(zone.substring(4, 6)) > 59)) {
      throw const CustomerProfileUnavailable();
    }
    return DateTime.parse(value).toUtc();
  }
}

/// Local preview and backend owners use separate repositories, with no fallback.
final class RoutedCustomerProfileRepository
    implements CustomerProfileRepository {
  RoutedCustomerProfileRepository({required this.local, this.backend});
  final CustomerProfileRepository local;
  final CustomerProfileRepository? backend;

  CustomerProfileRepository _for(CustomerIdentity owner) {
    if (!owner.isBackend) return local;
    return backend ?? (throw const CustomerProfileUnavailable());
  }

  @override
  Future<CustomerIdentity> restoreLocalIdentity() =>
      local.restoreLocalIdentity();
  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) async =>
      _for(owner).retrieve(owner);
  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) async => _for(owner).create(owner, registration);
}
