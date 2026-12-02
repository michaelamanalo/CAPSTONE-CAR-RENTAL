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
  verificationCancelled,
}

/// Supplies a short-lived provider token for a new backend identity only.
/// Implementations must return null when the customer cancels verification.
abstract interface class CaptchaTokenSupplier {
  Future<String?> requestToken();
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
    this.retrySafe = false,
  });
  final CustomerAuthStatus status;
  final bool signupRejected;
  final bool identityInvalidated;

  /// True only when no signup request could have created an identity.
  final bool retrySafe;
}

/// Implementations must preserve existing identity on recoverable failures.
abstract interface class CustomerAuthRepository {
  Stream<CustomerIdentity?> get changes;
  Future<void> initialize();
  Future<CustomerIdentity?> restore();
  Future<CustomerIdentity> establish();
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
  Future<void> dispose() async {}
}
