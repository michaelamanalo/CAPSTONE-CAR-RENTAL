import 'dart:async';

import '../customer_auth.dart';

/// Injectable local fake. Identities from this repository never authorize APIs.
class MockCustomerAuthRepository implements CustomerAuthRepository {
  MockCustomerAuthRepository({this.identity, this.failure});
  CustomerIdentity? identity;
  CustomerAuthFailure? failure;
  int restoreCalls = 0;
  int establishCalls = 0;
  final _changes = StreamController<CustomerIdentity?>.broadcast();
  @override
  Stream<CustomerIdentity?> get changes => _changes.stream;
  @override
  Future<void> initialize() async {}
  @override
  Future<CustomerIdentity?> restore() async {
    restoreCalls++;
    if (failure != null) throw failure!;
    return identity;
  }

  @override
  Future<CustomerIdentity> establish() async {
    establishCalls++;
    if (failure != null) throw failure!;
    return identity = const CustomerIdentity('MOCK-CUSTOMER', isBackend: false);
  }

  @override
  Future<void> signOut() async => emit(null);

  void emit(CustomerIdentity? value) {
    identity = value;
    _changes.add(value);
  }

  void emitNetworkFailure() => _changes.addError(
    const CustomerAuthFailure(CustomerAuthStatus.networkUnavailable),
  );

  @override
  Future<void> dispose() => _changes.close();
}
