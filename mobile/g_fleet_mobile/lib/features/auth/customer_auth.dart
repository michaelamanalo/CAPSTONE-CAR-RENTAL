import 'dart:async';

enum CustomerAuthStatus {
  initializing,
  restoring,
  establishing,
  authenticated,
  preview,
  configurationUnavailable,
  networkUnavailable,
  error,
  recoveryRequired,
}

/// Token-free provider identity. Real authorization remains server-enforced.
final class CustomerIdentity {
  const CustomerIdentity(this.userId, {required this.isBackend});
  final String userId;
  final bool isBackend;
}

final class CustomerAuthFailure implements Exception {
  const CustomerAuthFailure(
    this.status, {
    this.signupRejected = false,
    this.identityInvalidated = false,
  });
  final CustomerAuthStatus status;
  final bool signupRejected;
  final bool identityInvalidated;
}

/// Implementations must preserve existing identity on recoverable failures.
abstract interface class CustomerAuthRepository {
  Stream<CustomerIdentity?> get changes;
  Future<void> initialize();
  Future<CustomerIdentity?> restore();
  Future<CustomerIdentity> establish();
  Future<void> signOut();
  Future<void> dispose();
}

final class UnconfiguredAuthRepository implements CustomerAuthRepository {
  const UnconfiguredAuthRepository();
  @override
  Stream<CustomerIdentity?> get changes => const Stream.empty();
  @override
  Future<void> initialize() async => throw const CustomerAuthFailure(
    CustomerAuthStatus.configurationUnavailable,
  );
  @override
  Future<CustomerIdentity?> restore() async => null;
  @override
  Future<CustomerIdentity> establish() async => throw const CustomerAuthFailure(
    CustomerAuthStatus.configurationUnavailable,
  );
  @override
  Future<void> signOut() async {}
  @override
  Future<void> dispose() async {}
}
