import '../domain/emergency_request.dart';

abstract interface class EmergencyRepository {
  Future<EmergencyRequest> save(EmergencyRequest request);
}

/// Memory only. No transport, backend client, or notification mechanism.
final class LocalEmergencyRepository implements EmergencyRepository {
  final Map<String, EmergencyRequest> _requests = {};
  @override
  Future<EmergencyRequest> save(EmergencyRequest request) async =>
      _requests.putIfAbsent(
        request.id,
        () => request.withState(LocalEmergencyState.savedLocally),
      );
}
