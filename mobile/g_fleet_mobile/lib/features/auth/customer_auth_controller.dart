import 'dart:async';

import 'package:flutter/foundation.dart';

import 'customer_auth.dart';

final class CustomerAuthController extends ChangeNotifier {
  CustomerAuthController(this.repository);
  final CustomerAuthRepository repository;
  CustomerAuthStatus status = CustomerAuthStatus.initializing;
  CustomerIdentity? identity;
  int identityEpoch = 0;
  int _eventRevision = 0;
  bool _disposed = false;
  bool _initialized = false;
  bool _identityMayExist = false;
  bool _customerLogoutPending = false;
  Future<void>? _pending;
  StreamSubscription<CustomerIdentity?>? _subscription;

  String? get verifiedUserId =>
      status == CustomerAuthStatus.authenticated && identity?.isBackend == true
      ? identity!.userId
      : null;

  Future<void> start() =>
      _pending ??= _run().whenComplete(() => _pending = null);

  /// Customer UI may end sessions only in debug. Internal invalidation and
  /// provider sign-out remain separate from this build-mode restriction.
  bool get canCustomerSignOut =>
      kDebugMode &&
      !_disposed &&
      (verifiedUserId != null ||
          identity?.isBackend == false ||
          (identity == null &&
              repository is UnconfiguredAuthRepository &&
              status == CustomerAuthStatus.configurationUnavailable));

  Future<bool> signOutFromCustomer({required int expectedIdentityEpoch}) async {
    if (!canCustomerSignOut ||
        _customerLogoutPending ||
        identityEpoch != expectedIdentityEpoch) {
      return false;
    }
    _customerLogoutPending = true;
    try {
      if (identity == null) {
        // Local preview has no provider session. Invalidate presentation only;
        // persisted local profile/bookings/receipts/reference history is retained.
        _accept(null);
        return true;
      }
      return await signOut();
    } finally {
      _customerLogoutPending = false;
    }
  }

  Future<bool> signOut() async {
    if (identity == null) return true;
    try {
      await repository.signOut();
      if (identity != null) _accept(null);
      return true;
    } on CustomerAuthFailure catch (failure) {
      _setStatus(failure.status);
      return false;
    } catch (_) {
      _setStatus(CustomerAuthStatus.error);
      return false;
    }
  }

  void _setStatus(CustomerAuthStatus value) {
    if (_disposed) return;
    status = value;
    notifyListeners();
  }

  void _accept(CustomerIdentity? next) {
    if (_disposed) return;
    _eventRevision++;
    final changed =
        identity?.userId != next?.userId ||
        identity?.isBackend != next?.isBackend;
    if (changed) identityEpoch++;
    identity = next;
    if (next != null) _identityMayExist = true;
    _setStatus(
      next == null
          ? CustomerAuthStatus.recoveryRequired
          : next.isBackend
          ? CustomerAuthStatus.authenticated
          : CustomerAuthStatus.preview,
    );
  }

  Future<void> _run() async {
    if (verifiedUserId != null) return;
    if (repository is UnconfiguredAuthRepository) {
      _setStatus(CustomerAuthStatus.configurationUnavailable);
      return;
    }
    try {
      _setStatus(CustomerAuthStatus.initializing);
      if (!_initialized) {
        await repository.initialize().timeout(const Duration(seconds: 20));
        if (_disposed) return;
        _subscription = repository.changes.listen(
          _accept,
          onError: (Object error) {
            if (error is CustomerAuthFailure) {
              if (error.identityInvalidated) _accept(null);
              _setStatus(error.status);
            } else {
              _setStatus(CustomerAuthStatus.networkUnavailable);
            }
          },
        );
        _initialized = true;
      }
      _setStatus(CustomerAuthStatus.restoring);
      final restoreRevision = _eventRevision;
      final existing = await repository.restore().timeout(
        const Duration(seconds: 20),
      );
      if (_disposed) return;
      if (restoreRevision != _eventRevision) return;
      if (existing != null) {
        _accept(existing);
        return;
      }
      if (_identityMayExist) {
        _setStatus(CustomerAuthStatus.recoveryRequired);
        return;
      }
      _setStatus(CustomerAuthStatus.establishing);
      // From this point a server may have created an identity even if the
      // response is lost. A retry must restore, never issue another signup.
      _identityMayExist = true;
      final establishRevision = _eventRevision;
      final created = await repository.establish().timeout(
        const Duration(minutes: 5),
      );
      if (establishRevision == _eventRevision) _accept(created);
    } on TimeoutException {
      _setStatus(CustomerAuthStatus.networkUnavailable);
    } on CustomerAuthFailure catch (failure) {
      if (failure.identityInvalidated) _accept(null);
      if (failure.signupRejected) _identityMayExist = false;
      _setStatus(failure.status);
    } catch (_) {
      _setStatus(CustomerAuthStatus.error);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    unawaited(repository.dispose());
    super.dispose();
  }
}
