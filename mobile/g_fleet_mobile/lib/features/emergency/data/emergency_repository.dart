import '../domain/emergency_request.dart';
import '../../../core/references/local_reference_registry.dart';
import '../../../core/references/sgt_reference.dart';

abstract interface class EmergencyRepository {
  Future<EmergencyRequest> save(EmergencyRequest request);
}

/// Memory only. No transport, backend client, or notification mechanism.
final class LocalEmergencyRepository implements EmergencyRepository {
  LocalEmergencyRepository({this.references});
  final LocalReferenceRegistry? references;
  final Map<String, String> _referenceKeys = {};
  final Map<String, Future<EmergencyRequest>> _pending = {};
  final Map<String, EmergencyRequest> _requests = {};
  @override
  Future<EmergencyRequest> save(EmergencyRequest request) {
    if (!request.isLocal) {
      return Future.error(
        StateError('Backend emergency records have no local fallback.'),
      );
    }
    return _pending[request.id] ??= _save(request).whenComplete(() {
      _pending.remove(request.id);
    });
  }

  Future<EmergencyRequest> _save(EmergencyRequest request) async {
    if (_requests.containsKey(request.id)) return _requests[request.id]!;
    final key =
        request.localReferenceKey ??
        _referenceKeys.putIfAbsent(
          request.id,
          LocalReferenceRegistry.newLocalKey,
        );
    var saved = request;
    if (references != null && !request.seeded) {
      final value = await references!.assign(
        ReferenceKind.sos,
        key,
        existingReference: request.referenceId,
      );
      saved = request.withReference(value, key);
    } else if (request.localReferenceKey == null) {
      saved = request.withReference(request.referenceId, key);
    }
    saved = saved.withState(LocalEmergencyState.savedLocally);
    _requests[request.id] = saved;
    return saved;
  }
}
