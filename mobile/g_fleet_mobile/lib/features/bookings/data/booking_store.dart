import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/booking_draft.dart';
import '../domain/local_booking.dart';
import '../domain/rental_pricing.dart';
import 'booking_persistence.dart';

/// Single-isolate admission queue, NOT a database/distributed lock.
class BookingStore extends ChangeNotifier {
  BookingStore({
    this.persistence,
    DateTime Function()? clock,
    this.holdDuration = const Duration(minutes: 60),
  }) : clock = clock ?? DateTime.now {
    if (holdDuration <= Duration.zero) {
      throw ArgumentError('Hold duration must be positive.');
    }
  }
  final BookingPersistence? persistence;
  final DateTime Function() clock;
  final Duration holdDuration;
  final Map<String, LocalBooking> _records = {};
  final Map<String, LocalBooking> _development = {};
  Future<void> _queue = Future.value();
  bool _loaded = false, _disposed = false;
  int _expiryRevision = 0, _savedExpiryRevision = 0;
  int _nextId = 1;
  int _visitId = 0;
  bool _active = false;
  String? _customerId;
  bool Function()? _developmentAllowed;
  String? storageError;

  int get visitId => _visitId;
  bool isActiveVisit(int id) => !_disposed && _active && id == _visitId;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  List<LocalBooking> get bookings {
    _expire(clock());
    if (!_active || _disposed) return const [];
    return List.unmodifiable([
      ..._records.values.where((b) => b.customerId == _customerId),
      ..._development.values,
    ]);
  }

  void _expire(DateTime now) {
    for (final b in _records.values.toList()) {
      if (b.state == ReservationState.awaitingPayment &&
          !now.isBefore(b.expiresAt!)) {
        _records[b.id] = b.expired();
        _expiryRevision++;
      }
    }
  }

  Future<void> _save(Iterable<LocalBooking> records) async {
    try {
      await persistence?.write(
        records.where((b) => b.customerId != null).toList(),
      );
      storageError = null;
    } catch (_) {
      storageError = 'Local reservation storage is unavailable. Please retry.';
      throw StateError(storageError!);
    }
  }

  Future<void> _load() async {
    if (_loaded) return;
    try {
      final records = await persistence?.read() ?? <LocalBooking>[];
      for (final b in records) {
        _records[b.id] = b;
        final number = int.parse(b.id.substring(5));
        if (number >= _nextId) _nextId = number + 1;
      }
      _loaded = true;
      storageError = null;
    } catch (_) {
      storageError =
          'Saved reservations could not be restored. Retry before booking.';
      throw StateError(storageError!);
    }
  }

  /// Restore/expire before admission and after resume. Fail closed on bad storage.
  Future<void> refresh() => _serial(() async {
    try {
      await _load();
      _expire(clock());
      await _flushExpired();
    } finally {
      _notify();
    }
  });

  Future<void> _flushExpired() async {
    while (_savedExpiryRevision != _expiryRevision) {
      final revision = _expiryRevision;
      await _save(_records.values);
      _savedExpiryRevision = revision;
    }
  }

  /// Separate provenance: only explicitly installed fixtures are affected.
  void installDevelopmentBookings(
    Iterable<LocalBooking> records, {
    required int visitId,
  }) {
    if (!kDebugMode ||
        _developmentAllowed?.call() != true ||
        !_active ||
        visitId != _visitId) {
      throw StateError('The development Home visit has ended.');
    }
    final next = records.toList();
    final ids = <String>{};
    for (final record in next) {
      final expected = record.draft.quote;
      if (!record.id.startsWith('DEV-') ||
          !ids.add(record.id) ||
          record.quote.elapsed != expected.elapsed ||
          record.quote.billedDays != expected.billedDays ||
          record.quote.totalPesos != expected.totalPesos) {
        throw ArgumentError(
          'Development records require unique DEV IDs and valid stored quotes.',
        );
      }
    }
    _development
      ..clear()
      ..addEntries(next.map((record) => MapEntry(record.id, record)));
    _notify();
  }

  void clearDevelopmentBookings({required int visitId}) {
    if (!kDebugMode ||
        _developmentAllowed?.call() != true ||
        !_active ||
        visitId != _visitId ||
        _development.isEmpty) {
      return;
    }
    _development.clear();
    _notify();
  }

  // Called when Home mounts; owner is the stable local profile identity.
  int startVisit({String? customerId, bool Function()? developmentAllowed}) {
    _records.removeWhere((_, b) => b.customerId == null);
    _development.clear();
    _active = true;
    _customerId = customerId;
    _developmentAllowed = developmentAllowed;
    return ++_visitId;
  }

  void endVisit({int? visitId, bool notify = true}) {
    if (visitId != null && visitId != _visitId) return;
    _records.removeWhere((_, b) => b.customerId == null);
    _development.clear();
    _active = false;
    _customerId = null;
    _developmentAllowed = null;
    if (notify) _notify();
  }

  LocalBooking? findById(String id) {
    for (final b in bookings) {
      if (b.id == id) return b;
    }
    return null;
  }

  static String? validationError(BookingDraft draft, DateTime now) {
    final error = RentalPricing.validateSchedule(
      draft.pickup,
      draft.returnAt,
      now,
    );
    if (error != null) return error;
    if (draft.vehicle.dailyRatePesos <= 0) {
      return 'A positive sample rate is required.';
    }
    return null;
  }

  static bool _sameVehicle(BookingDraft a, BookingDraft b) =>
      a.vehicle.make == b.vehicle.make && a.vehicle.model == b.vehicle.model;
  static bool _sameRequest(BookingDraft a, BookingDraft b) =>
      _sameVehicle(a, b) &&
      a.pickup.isAtSameMomentAs(b.pickup) &&
      a.returnAt.isAtSameMomentAs(b.returnAt);
  String? availabilityError(BookingDraft draft) {
    _expire(clock());
    for (final b in _records.values) {
      if (b.blocksAt(clock()) &&
          _sameVehicle(b.draft, draft) &&
          draft.pickup.isBefore(b.draft.returnAt) &&
          b.draft.pickup.isBefore(draft.returnAt)) {
        return 'This rental schedule is temporarily reserved. Choose another schedule.';
      }
    }
    return null;
  }

  /// Accepted in call order; durable save completes before publishing success.
  Future<LocalBooking> confirm(
    BookingDraft draft, {
    required int visitId,
    DateTime? now,
  }) {
    final owner = _customerId;
    return _serial(() async {
      void checkVisit() {
        if (!isActiveVisit(visitId) || owner != _customerId) {
          throw StateError(
            'This Home visit has ended. Start a new local booking from Home.',
          );
        }
      }

      checkVisit();
      await _load();
      checkVisit();
      final createdAt = now ?? clock();
      _expire(createdAt);
      await _flushExpired();
      checkVisit();
      for (final b in _records.values) {
        if (b.customerId == owner && b.draft.requestId == draft.requestId) {
          return b;
        }
        if (b.customerId == owner &&
            _sameRequest(b.draft, draft) &&
            b.state == ReservationState.awaitingPayment) {
          return b;
        }
      }
      final error = validationError(draft, createdAt);
      if (error != null) throw ArgumentError(error);
      for (final b in _records.values) {
        if (!b.blocksAt(createdAt)) continue;
        if (b.customerId == owner) {
          throw StateError(
            'You already have an unpaid reservation. View My Bookings.',
          );
        }
        if (_sameVehicle(b.draft, draft) &&
            draft.pickup.isBefore(b.draft.returnAt) &&
            b.draft.pickup.isBefore(draft.returnAt)) {
          throw StateError(
            'This rental schedule is temporarily reserved. Choose another schedule.',
          );
        }
      }
      final booking = LocalBooking(
        id: 'MOCK-${(_nextId).toString().padLeft(6, '0')}',
        draft: draft,
        quote: draft.quote,
        createdAt: createdAt,
        customerId: owner,
        expiresAt: createdAt.add(holdDuration),
      );
      final savedRevision = _expiryRevision;
      await _save([..._records.values, booking]);
      // Once persisted, keep the booking even if its screen/visit was closed.
      if (owner != null || isActiveVisit(visitId)) {
        _records[booking.id] = booking;
      }
      _nextId++;
      _savedExpiryRevision = savedRevision;
      _notify();
      return booking;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    endVisit(notify: false);
    super.dispose();
  }
}
