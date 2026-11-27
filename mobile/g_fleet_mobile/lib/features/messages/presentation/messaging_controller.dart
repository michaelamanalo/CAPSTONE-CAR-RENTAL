import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/development/development_seed_controller.dart';
import '../data/messaging_repository.dart';
import '../domain/local_message.dart';

/// One Home visit owns the conversation and its draft, including while in chat.
final class MessagingController extends ChangeNotifier {
  MessagingController({
    required this.repository,
    required this.canUseLocal,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final MessagingRepository repository;
  final bool Function() canUseLocal;
  final DateTime Function() _clock;
  final Map<String, LocalMessage> _messages = {};
  bool _disposed = false;
  bool loading = false;
  bool loadFailed = false;
  bool loadTimedOut = false;
  bool saveTimedOut = false;
  bool sending = false;
  bool _reading = false;
  bool _failNextSave = false;
  bool developmentActive = false;
  int _nextId = 0;
  int _loadRevision = 0;
  int _seedRevision = -1;
  String _draft = '';

  bool get available => !_disposed && canUseLocal();
  bool get isDisposed => _disposed;
  String get draft => available ? _draft : '';
  List<LocalMessage> get messages {
    if (!available) return const [];
    final sorted = _messages.values.toList()
      ..sort((a, b) {
        final byTime = a.createdAt.compareTo(b.createdAt);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    return List.unmodifiable(sorted);
  }

  LocalMessage? get latest => messages.lastOrNull;
  int get unreadCount =>
      available ? _messages.values.where((m) => m.unread).length : 0;

  void setDraft(String value) {
    if (!available || _draft == value) return;
    _draft = value;
    notifyListeners();
  }

  Future<void> load() async {
    if (!available || loading) return;
    final revision = ++_loadRevision;
    loading = true;
    loadFailed = false;
    loadTimedOut = false;
    notifyListeners();
    try {
      final loaded = await repository.load().timeout(
        const Duration(seconds: 15),
      );
      if (!available || revision != _loadRevision) return;
      // Fixtures belong to the current seed revision, never an older load.
      for (final message in loaded.where((m) => !m.seeded)) {
        _messages.putIfAbsent(message.id, () => message);
      }
    } on TimeoutException {
      if (available && revision == _loadRevision) {
        loadFailed = true;
        loadTimedOut = true;
      }
    } catch (_) {
      if (available && revision == _loadRevision) loadFailed = true;
    } finally {
      if (available && revision == _loadRevision) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> send() async {
    if (!available || sending || loading || _draft.trim().isEmpty) return;
    final failed = _messages.values
        .where((m) => m.state == LocalSendState.failed && m.text == _draft)
        .firstOrNull;
    if (failed != null) return retry(failed.id);
    final message = LocalMessage(
      id: 'LOCAL-${(++_nextId).toString().padLeft(8, '0')}',
      sender: MessageSender.customer,
      text: _draft,
      createdAt: _clock(),
      state: LocalSendState.sending,
    );
    await _save(message, submittedDraft: _draft);
  }

  Future<void> retry(String id) async {
    final message = _messages[id];
    if (!available || sending || message?.state != LocalSendState.failed) {
      return;
    }
    await _save(message!, submittedDraft: message.text);
  }

  Future<void> _save(
    LocalMessage message, {
    required String submittedDraft,
  }) async {
    final seedRevision = _seedRevision;
    sending = true;
    saveTimedOut = false;
    _messages[message.id] = message.copyWith(state: LocalSendState.sending);
    notifyListeners();
    try {
      // Keep callback bursts single-flight even for a synchronous debug failure.
      await Future<void>.value();
      if (!available) return;
      if (_failNextSave) {
        _failNextSave = false;
        throw StateError('Debug local save failure');
      }
      final saved = await repository
          .save(message)
          .timeout(const Duration(seconds: 15));
      if (!available) return;
      if (message.seeded && seedRevision != _seedRevision) return;
      // A cleared/replaced seed must not return after an asynchronous retry.
      if (_messages.containsKey(message.id)) _messages[message.id] = saved;
      if (_draft == submittedDraft) _draft = '';
    } catch (error) {
      if (!available) return;
      if (message.seeded && seedRevision != _seedRevision) return;
      saveTimedOut = error is TimeoutException;
      if (_messages.containsKey(message.id)) {
        _messages[message.id] = message.copyWith(state: LocalSendState.failed);
      }
    } finally {
      if (available) {
        sending = false;
        notifyListeners();
      }
    }
  }

  void setReading(bool value) {
    if (_disposed) return;
    _reading = value;
    if (!value) return;
    var changed = false;
    for (final entry in _messages.entries.toList()) {
      if (entry.value.unread) {
        _messages[entry.key] = entry.value.copyWith(unread: false);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void applyDevelopment(DevelopmentSeedController seed) {
    if (!available || !kDebugMode || _seedRevision == seed.revision) return;
    _seedRevision = seed.revision;
    developmentActive = seed.active;
    _failNextSave = false;
    _messages.removeWhere((_, message) => message.seeded);
    for (final fixture in seed.messageFixtures) {
      _messages[fixture.id] = LocalMessage(
        id: fixture.id,
        sender: fixture.isStaff ? MessageSender.staff : MessageSender.customer,
        text: fixture.text,
        createdAt: fixture.sentAt,
        state: fixture.simulateFailure
            ? LocalSendState.failed
            : LocalSendState.saved,
        unread: fixture.unread && !_reading,
        seeded: true,
      );
    }
    notifyListeners();
  }

  void simulateIncoming() {
    if (!available || !kDebugMode || !developmentActive) return;
    final id = 'DEV-INCOMING-${++_nextId}';
    _messages[id] = LocalMessage(
      id: id,
      sender: MessageSender.staff,
      text: 'Fictional shop sample: your pickup question is shown in this demonstration.',
      createdAt: _clock(),
      unread: !_reading,
      seeded: true,
    );
    notifyListeners();
  }

  void simulateNextFailure() {
    if (available && kDebugMode && developmentActive) _failNextSave = true;
  }

  @override
  void dispose() {
    _disposed = true;
    _loadRevision++;
    _messages.clear();
    _draft = '';
    super.dispose();
  }
}
