import 'dart:async';

import 'package:flutter/foundation.dart';

import 'connectivity_service.dart';

/// App-owned foreground observation. No feature requests are triggered here.
final class ConnectivityController extends ChangeNotifier {
  ConnectivityController(this.service);
  final ConnectivityService service;
  NetworkInterfaceState state = NetworkInterfaceState.unknown;
  bool checking = false;
  bool _foreground = false;
  bool _disposed = false;
  int _generation = 0;
  int _events = 0;
  StreamSubscription<NetworkInterfaceState>? _subscription;
  Future<void> _stopping = Future<void>.value();
  Future<void>? _pending;
  _ConnectivityCheck? _request;

  bool _current(int generation) =>
      !_disposed && _foreground && generation == _generation;

  void _set(NetworkInterfaceState value) {
    if (_disposed || state == value) return;
    state = value;
    notifyListeners();
  }

  Future<void> setForeground(bool value) async {
    if (_disposed || _foreground == value) return;
    _foreground = value;
    final generation = ++_generation;
    _request?.cancel();
    _request = null;
    _pending = null;
    checking = false;
    final previous = _subscription;
    _subscription = null;
    if (previous != null) {
      _stopping = previous.cancel().catchError((Object _) {});
    }
    _set(NetworkInterfaceState.unknown);
    if (!value) return;
    await _stopping;
    if (!_current(generation)) return;
    try {
      final subscription = service.changes.listen(
        (value) {
          if (!_current(generation)) return;
          _events++;
          _set(value);
        },
        onError: (Object _) {
          if (!_current(generation)) return;
          _events++;
          _set(NetworkInterfaceState.unknown);
        },
        onDone: () {
          if (!_current(generation)) return;
          _events++;
          _set(NetworkInterfaceState.unknown);
        },
      );
      if (!_current(generation)) {
        await subscription.cancel();
        return;
      }
      _subscription = subscription;
    } catch (_) {
      // Unsupported/missing native platforms remain unknown, never offline.
      _set(NetworkInterfaceState.unknown);
    }
    await refresh();
  }

  Future<void> refresh() {
    if (_disposed || !_foreground) return Future<void>.value();
    if (_pending != null) return _pending!;
    final generation = _generation;
    final events = _events;
    checking = true;
    notifyListeners();
    final pending = _check(generation, events);
    _pending = pending;
    return pending;
  }

  Future<void> _check(int generation, int events) async {
    try {
      final request = _ConnectivityCheck(service.check);
      _request = request;
      final result = await request.result.future;
      if (_current(generation) && events == _events) _set(result);
    } catch (_) {
      if (_current(generation) && events == _events) {
        _set(NetworkInterfaceState.unknown);
      }
    } finally {
      if (_current(generation)) {
        _pending = null;
        _request = null;
        checking = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _request?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
    super.dispose();
  }
}

/// Cancellation releases the timeout and ignores a late native response.
final class _ConnectivityCheck {
  _ConnectivityCheck(Future<NetworkInterfaceState> Function() read) {
    _timer = Timer(const Duration(seconds: 5), cancel);
    Future.sync(read).then(
      (value) {
        if (!result.isCompleted) {
          _timer.cancel();
          result.complete(value);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (!result.isCompleted) {
          _timer.cancel();
          result.completeError(error, stack);
        }
      },
    );
  }
  final result = Completer<NetworkInterfaceState>();
  late final Timer _timer;
  void cancel() {
    _timer.cancel();
    if (!result.isCompleted) result.complete(NetworkInterfaceState.unknown);
  }
}
