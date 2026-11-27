import 'package:connectivity_plus/connectivity_plus.dart';

/// Interface availability only: never proof of internet or backend access.
enum NetworkInterfaceState { available, unavailable, unknown }

abstract interface class ConnectivityService {
  Future<NetworkInterfaceState> check();
  Stream<NetworkInterfaceState> get changes;
}

final class PlatformConnectivityService implements ConnectivityService {
  NetworkInterfaceState _state(List<ConnectivityResult> results) {
    if (results.isEmpty) return NetworkInterfaceState.unknown;
    if (results.every((value) => value == ConnectivityResult.none)) {
      return NetworkInterfaceState.unavailable;
    }
    return NetworkInterfaceState.available;
  }

  @override
  Future<NetworkInterfaceState> check() async =>
      _state(await Connectivity().checkConnectivity());

  @override
  Stream<NetworkInterfaceState> get changes =>
      Connectivity().onConnectivityChanged.map(_state);
}
