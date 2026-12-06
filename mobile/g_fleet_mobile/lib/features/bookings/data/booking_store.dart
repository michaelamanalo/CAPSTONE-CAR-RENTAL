import 'dart:async';

import 'package:image_picker/image_picker.dart';

import 'package:flutter/foundation.dart';

import '../domain/booking_draft.dart';
import '../domain/local_booking.dart';
import '../domain/rental_pricing.dart';
import 'booking_persistence.dart';
import 'receipt_files.dart';

/// Single-isolate admission queue, NOT a database/distributed lock.
class BookingStore extends ChangeNotifier {
  BookingStore({
    this.persistence,
    DateTime Function()? clock,
    this.holdDuration = const Duration(minutes: 60),
    ReceiptFiles? receiptFiles,
  }) : clock = clock ?? DateTime.now,
       receiptFiles = receiptFiles ?? PrivateReceiptFiles() {
    if (holdDuration <= Duration.zero) {
      throw ArgumentError('Hold duration must be positive.');
    }
  }
  final BookingPersistence? persistence;
  final DateTime Function() clock;
  final Duration holdDuration;
  final ReceiptFiles receiptFiles;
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
            b.state != ReservationState.expired) {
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

  LocalBooking _paymentBooking(String id, int visit, String? owner) {
    if (!isActiveVisit(visit) || owner != _customerId) {
      throw StateError(
        'This customer visit has ended. Reopen your saved booking.',
      );
    }
    final b = _records[id];
    if (b == null || b.customerId != owner || !b.isHold) {
      throw StateError('This booking is unavailable for this customer.');
    }
    return b;
  }

  void _requirePaymentOpen(LocalBooking b) {
    if (b.state == ReservationState.expired ||
        !clock().isBefore(b.expiresAt!)) {
      throw StateError(
        'This reservation has expired. Payment receipts can no longer be submitted for this booking.',
      );
    }
    if (b.state != ReservationState.awaitingPayment) {
      throw StateError(
        'Payment receipt already submitted. Awaiting verification by SGT.',
      );
    }
  }

  Future<void> _persistReceiptMutation(
    LocalBooking original,
    LocalBooking updated,
  ) async {
    await _save(_records.values.map((b) => b.id == original.id ? updated : b));
    // The write itself may outlast the hold. Never overwrite an expiry already
    // observed by a countdown/read, or publish a late submitted payment state.
    if (_records[original.id]?.state == ReservationState.expired ||
        !clock().isBefore(original.expiresAt!)) {
      _records[original.id] = original.expired();
      _expiryRevision++;
      await _flushExpired();
      _notify();
      throw StateError(
        'This reservation has expired. Payment receipts can no longer be submitted for this booking.',
      );
    }
    _records[original.id] = updated;
  }

  Future<LocalBooking> selectReceipt(
    String id,
    XFile source, {
    required int visitId,
  }) {
    final owner = _customerId;
    return _serial(() async {
      await _load();
      _expire(clock());
      await _flushExpired();
      _requirePaymentOpen(_paymentBooking(id, visitId, owner));
      ReceiptAttachment? imported;
      var saved = false;
      try {
        imported = await receiptFiles.importImage(source);
        _expire(clock());
        await _flushExpired();
        final current = _paymentBooking(id, visitId, owner);
        _requirePaymentOpen(current);
        final updated = current.withReceipt(imported);
        await _persistReceiptMutation(current, updated);
        saved = true;
        if (current.receipt != null) {
          await receiptFiles.delete(current.receipt!);
        }
        return updated;
      } finally {
        if (!saved && imported != null) await receiptFiles.delete(imported);
        _notify();
      }
    });
  }

  Future<void> removeReceipt(String id, {required int visitId}) {
    final owner = _customerId;
    return _serial(() async {
      await _load();
      _expire(clock());
      await _flushExpired();
      final current = _paymentBooking(id, visitId, owner);
      _requirePaymentOpen(current);
      if (current.receipt == null) return;
      final updated = current.withReceipt(null);
      await _persistReceiptMutation(current, updated);
      await receiptFiles.delete(current.receipt!);
      _notify();
    });
  }

  Future<Uint8List> receiptPreview(String id, {required int visitId}) async {
    final owner = _customerId;
    final b = _paymentBooking(id, visitId, owner);
    if (b.receipt == null) {
      throw const ReceiptFailure('Choose a receipt image first.');
    }
    final bytes = await receiptFiles.read(b.receipt!);
    _paymentBooking(id, visitId, owner);
    return bytes;
  }

  Future<LocalBooking> submitReceipt(String id, {required int visitId}) {
    final owner = _customerId;
    return _serial(() async {
      try {
        await _load();
        _expire(clock());
        await _flushExpired();
        var current = _paymentBooking(id, visitId, owner);
        if (current.state == ReservationState.awaitingVerification) {
          return current;
        }
        _requirePaymentOpen(current);
        if (current.receipt == null) {
          throw const ReceiptFailure('Choose a receipt image first.');
        }
        await receiptFiles.read(current.receipt!);
        // Final acceptance check occurs after asynchronous file validation, never
        // merely when the payment screen opened. Save this acceptance timestamp.
        _expire(clock());
        await _flushExpired();
        current = _paymentBooking(id, visitId, owner);
        _requirePaymentOpen(current);
        final updated = current.withReceipt(
          current.receipt,
          submittedAt: clock(),
        );
        await _persistReceiptMutation(current, updated);
        return updated;
      } finally {
        _notify();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    endVisit(notify: false);
    super.dispose();
  }
}
