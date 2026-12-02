import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

import 'phone_location_service.dart';

final class GeolocatorPhoneLocationService implements PhoneLocationService {
  GeolocatorPhoneLocationService({
    this.timeout = const Duration(seconds: 12),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;
  final Duration timeout;
  final DateTime Function() _clock;
  _LocationRequest? _pending;
  Future<void> _stopping = Future<void>.value();
  bool _permissionRequested = false;
  PhoneLocationFix? _latest;

  @override
  Future<PhoneLocationResult> requestCurrentLocation() {
    if (_pending != null || !_foreground) {
      return Future.value(
        const PhoneLocationResult(PhoneLocationStatus.unavailable),
      );
    }
    final request = _LocationRequest();
    _pending = request;
    unawaited(_acquire(request));
    return request.result.future;
  }

  bool get _foreground => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.paused ||
    AppLifecycleState.hidden ||
    AppLifecycleState.detached => false,
    _ => true,
  };

  bool _current(_LocationRequest request) {
    if (!identical(_pending, request)) return false;
    if (!_foreground) {
      cancelPending();
      return false;
    }
    return true;
  }

  Future<void> _acquire(_LocationRequest request) async {
    try {
      await _stopping;
      if (!_current(request)) return;
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!_current(request)) return;
      if (!enabled) {
        _latest = null;
        await _finish(
          request,
          const PhoneLocationResult(PhoneLocationStatus.servicesDisabled),
        );
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (!_current(request)) return;
      if (permission == LocationPermission.denied && !_permissionRequested) {
        _permissionRequested = true;
        permission = await Geolocator.requestPermission();
        if (!_current(request)) return;
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        _latest = null;
        await _finish(
          request,
          PhoneLocationResult(
            permission == LocationPermission.deniedForever
                ? PhoneLocationStatus.permissionPermanentlyDenied
                : PhoneLocationStatus.permissionDenied,
          ),
        );
        return;
      }
      final accuracy = await Geolocator.getLocationAccuracy();
      if (!_current(request)) return;
      // Reuse only this visit's recent phone fix after checking service and
      // permission again. Preserve the native timestamp and accuracy exactly.
      final latest = _latest;
      if (latest != null &&
          !latest.isStale(_clock()) &&
          latest.approximate == (accuracy == LocationAccuracyStatus.reduced)) {
        await _finish(
          request,
          PhoneLocationResult(PhoneLocationStatus.available, fix: latest),
        );
        return;
      }
      request.timer = Timer(timeout, () {
        unawaited(
          _finish(
            request,
            const PhoneLocationResult(PhoneLocationStatus.timedOut),
          ),
        );
      });
      request.subscription =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.high,
              maxUpdateAge: Duration.zero,
              timeLimit: timeout,
            ),
          ).listen(
            (position) {
              if (!_current(request)) return;
              final fix = PhoneLocationFix(
                latitude: position.latitude,
                longitude: position.longitude,
                accuracyMeters: position.accuracy,
                capturedAt: position.timestamp,
                source: LocationSource.phone,
                approximate: accuracy == LocationAccuracyStatus.reduced,
              );
              unawaited(
                _finish(
                  request,
                  fix.isValid && !fix.capturedAt.isAfter(_clock())
                      ? PhoneLocationResult(
                          PhoneLocationStatus.available,
                          fix: fix,
                        )
                      : const PhoneLocationResult(PhoneLocationStatus.error),
                ),
              );
            },
            onError: (Object error) {
              unawaited(
                _finish(request, PhoneLocationResult(_errorStatus(error))),
              );
            },
            onDone: () {
              unawaited(
                _finish(
                  request,
                  const PhoneLocationResult(PhoneLocationStatus.unavailable),
                ),
              );
            },
          );
      // A custom stream can deliver its first event synchronously in listen().
      // Completion then runs before its subscription could be retained.
      if (!_current(request)) {
        _stopping = request.subscription!.cancel().catchError((Object _) {});
        await _stopping;
      }
    } catch (error) {
      await _finish(request, PhoneLocationResult(_errorStatus(error)));
    }
  }

  PhoneLocationStatus _errorStatus(Object error) => switch (error) {
    TimeoutException() => PhoneLocationStatus.timedOut,
    LocationServiceDisabledException() => PhoneLocationStatus.servicesDisabled,
    PermissionDeniedException() => PhoneLocationStatus.permissionDenied,
    _ => PhoneLocationStatus.error,
  };

  Future<void> _finish(
    _LocationRequest request,
    PhoneLocationResult result,
  ) async {
    if (!identical(_pending, request)) return;
    if (result.status == PhoneLocationStatus.available &&
        result.fix?.source == LocationSource.phone) {
      _latest = result.fix;
    }
    _pending = null;
    request.timer?.cancel();
    final subscription = request.subscription;
    // Start native cleanup immediately; serialize the next acquisition behind it.
    _stopping = subscription == null
        ? Future<void>.value()
        : subscription.cancel().catchError((Object _) {});
    await _stopping;
    if (!request.result.isCompleted) request.result.complete(result);
  }

  @override
  Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  @override
  void cancelPending() {
    final request = _pending;
    if (request != null) {
      unawaited(
        _finish(
          request,
          const PhoneLocationResult(PhoneLocationStatus.unavailable),
        ),
      );
    }
  }
}

final class _LocationRequest {
  final result = Completer<PhoneLocationResult>();
  StreamSubscription<Position>? subscription;
  Timer? timer;
}
