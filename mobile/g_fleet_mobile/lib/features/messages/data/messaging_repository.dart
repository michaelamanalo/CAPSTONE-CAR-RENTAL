import '../domain/local_message.dart';

/// Future adapters must enforce customer authorization on the server.
abstract interface class MessagingRepository {
  Future<List<LocalMessage>> load();
  Future<LocalMessage> save(LocalMessage message);
}

/// Memory-only prototype: no transport, staff connection, or backend client.
final class LocalMessagingRepository implements MessagingRepository {
  final Map<String, LocalMessage> _messages = {};

  @override
  Future<List<LocalMessage>> load() async => _messages.values.toList();

  @override
  Future<LocalMessage> save(LocalMessage message) async {
    final saved = message.copyWith(state: LocalSendState.saved);
    _messages[message.id] = saved;
    return saved;
  }
}
