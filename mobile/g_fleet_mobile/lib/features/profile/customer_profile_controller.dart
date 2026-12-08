import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../auth/customer_auth.dart';
import '../auth/customer_auth_controller.dart';
import '../auth/demo/demo_customer_session.dart';
import 'customer_profile.dart';
import 'customer_profile_repository.dart';

final class CustomerProfileController extends ChangeNotifier {
  CustomerProfileController(this.repository);
  final CustomerProfileRepository repository;
  CustomerIdentity? owner;
  CustomerProfile? profile;
  String? error;
  bool loading = false, saving = false, restored = false;
  bool accessAllowed = false;
  DemoCustomerSession? demoSession;
  int _epoch = 0, _authRevision = 0;
  bool _disposed = false;
  Future<CustomerIdentity>? _localIdentity;
  bool get demoActive => kDebugMode && demoSession?.customer != null;
  bool get complete => accessAllowed && profile != null;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> syncAuth(CustomerAuthController auth) async {
    final revision = ++_authRevision;
    final next = auth.identity;
    accessAllowed = next == null
        ? auth.status == CustomerAuthStatus.configurationUnavailable &&
              auth.repository is UnconfiguredAuthRepository
        : next.isBackend
        ? auth.status == CustomerAuthStatus.authenticated
        : true; // A resolved mock owner has no backend credential to recover.
    if (next != null) {
      await setOwner(next);
    } else if (accessAllowed) {
      if (owner == null) loading = true;
      _notify();
      try {
        final local =
            await (_localIdentity ??= repository.restoreLocalIdentity())
                .timeout(const Duration(seconds: 20));
        if (_disposed || revision != _authRevision) return;
        await setOwner(local);
      } catch (_) {
        if (_disposed || revision != _authRevision) return;
        loading = false;
        error = 'Local customer storage is unavailable. Retry to continue.';
        _notify();
      }
    } else {
      await setOwner(null);
    }
    if (!_disposed && revision == _authRevision) _notify();
  }

  Future<void> setOwner(CustomerIdentity? next) async {
    if (_disposed) return;
    if (owner?.userId == next?.userId && owner?.isBackend == next?.isBackend) {
      return;
    }
    final epoch = ++_epoch;
    demoSession = null;
    owner = next;
    profile = null;
    error = null;
    saving = false;
    loading = next != null;
    restored = false;
    _notify();
    if (next != null) await _load(next, epoch);
  }

  Future<void> _load(CustomerIdentity identity, int epoch) async {
    try {
      final value = await repository
          .retrieve(identity)
          .timeout(const Duration(seconds: 20));
      if (_disposed || epoch != _epoch) return;
      if (value != null && !value.belongsTo(identity)) {
        throw const CustomerProfileUnavailable();
      }
      profile = value;
      restored = value != null;
    } catch (_) {
      if (_disposed || epoch != _epoch) return;
      error = 'Customer profile is unavailable. Your details have not been changed. Please retry.';
    } finally {
      if (!_disposed && epoch == _epoch) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> retry() async {
    if (_disposed || loading || saving) return;
    if (owner case final identity?) {
      loading = true;
      error = null;
      final epoch = ++_epoch;
      _notify();
      await _load(identity, epoch);
    } else {
      _localIdentity = null;
      _notify();
    }
  }

  Future<void> submit(CustomerRegistration registration) async {
    if (_disposed ||
        !accessAllowed ||
        saving ||
        loading ||
        profile != null ||
        owner == null ||
        !registration.valid) {
      return;
    }
    final identity = owner!;
    final epoch = ++_epoch;
    saving = true;
    error = null;
    _notify();
    try {
      final value = await repository
          .create(identity, registration.normalized)
          .timeout(const Duration(seconds: 20));
      if (_disposed || epoch != _epoch) return;
      if (!value.belongsTo(identity)) throw const CustomerProfileUnavailable();
      profile = value;
      restored = false;
    } catch (_) {
      if (_disposed || epoch != _epoch) return;
      error =
          'We could not save your profile. Your input is kept. Please retry.';
    } finally {
      if (!_disposed && epoch == _epoch) {
        saving = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _authRevision++;
    demoSession = null;
    super.dispose();
  }
}

class CustomerProfileScope
    extends InheritedNotifier<CustomerProfileController> {
  const CustomerProfileScope({
    super.key,
    required CustomerProfileController controller,
    required super.child,
  }) : super(notifier: controller);
  static CustomerProfileController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CustomerProfileScope>()
      ?.notifier;
}
