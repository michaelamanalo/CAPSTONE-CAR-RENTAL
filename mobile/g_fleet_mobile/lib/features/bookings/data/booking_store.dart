import 'dart:async';

import 'package:image_picker/image_picker.dart';

import 'package:flutter/foundation.dart';

import '../domain/booking_draft.dart';
import '../domain/local_booking.dart';
import '../domain/rental_pricing.dart';
import 'booking_persistence.dart';
import 'receipt_files.dart';
import '../../../core/references/local_reference_registry.dart';
import '../../../core/references/sgt_reference.dart';

/// Single-isolate admission queue, NOT a database/distributed lock.
class BookingStore extends ChangeNotifier {
  BookingStore({
    this.persistence,
    DateTime Function()? clock,
    this.holdDuration = const Duration(minutes: 60),
    ReceiptFiles? receiptFiles,
    this.references,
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
  final LocalReferenceRegistry? references;
  bool _localReferences = true;
  final Map<String, LocalBooking> _records = {};
  final Map<String, LocalBooking> _development = {};
  Future<void> _queue = Future.value();
  bool _loaded = false, _disposed = false;
  bool _referencesLoaded = false;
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
    for (final records in [_records, _development]) {
      for (final b in records.values.toList()) {
        if (b.isHold && b.awaitingPayment && !now.isBefore(b.expiresAt!)) {
          records[b.id] = b.expired();
          if (identical(records, _records)) {
            _expiryRevision++;
          }
        }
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
    if (_loaded &&
        (_referencesLoaded || !_localReferences || references == null)) {
      return;
    }
    try {
      final records = _loaded
          ? _records.values.toList()
          : await persistence?.read() ?? <LocalBooking>[];
      final restored = <LocalBooking>[];
      for (final b in records.where(
        (b) => b.referenceId != null || b.paymentReferenceId != null,
      )) {
        if (_localReferences && b.isLocal && references != null) {
          final key = LocalReferenceRegistry.bookingKey(
            b.id,
            b.draft.requestId,
          );
          if (b.referenceId != null) {
            await references!.assign(
              ReferenceKind.booking,
              key,
              existingReference: b.referenceId,
            );
          }
          if (b.paymentReferenceId != null) {
            await references!.assign(
              ReferenceKind.payment,
              key,
              existingReference: b.paymentReferenceId,
            );
          }
        }
      }
      var enriched = false;
      for (var b in records) {
        if (_localReferences && b.isLocal && references != null) {
          final key = LocalReferenceRegistry.bookingKey(
            b.id,
            b.draft.requestId,
          );
          final booking = await references!.assign(
            ReferenceKind.booking,
            key,
            existingReference: b.referenceId,
          );
          final payment = b.receiptSubmittedAt == null
              ? b.paymentReferenceId
              : await references!.assign(
                  ReferenceKind.payment,
                  key,
                  existingReference: b.paymentReferenceId,
                );
          enriched =
              enriched ||
              b.referenceId != booking ||
              b.paymentReferenceId != payment;
          b = b.withReferences(booking: booking, payment: payment);
        }
        restored.add(b);
      }
      if (enriched) await _save(restored);
      for (final b in restored) {
        _records[b.id] = b;
        final number = int.parse(b.id.substring(5));
        if (number >= _nextId) _nextId = number + 1;
      }
      _loaded = true;
      _referencesLoaded = _localReferences && references != null;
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
      if (record.isHold) record.validateLifecycle();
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
  int startVisit({
    String? customerId,
    bool Function()? developmentAllowed,
    bool localReferences = true,
  }) {
    _records.removeWhere((_, b) => b.customerId == null);
    _development.clear();
    _active = true;
    _customerId = customerId;
    _localReferences = localReferences;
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
      if (b.customerId == _customerId &&
          b.bookingState == BookingState.pending &&
          (b.paymentStatus == PaymentStatus.unpaid ||
              b.paymentStatus == PaymentStatus.submitted) &&
          b.blocksAt(clock()) &&
          !_sameRequest(b.draft, draft)) {
        return 'You already have an unpaid reservation. View My Bookings.';
      }
    }
    for (final b in [..._records.values, ..._development.values]) {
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
            !b.isTerminal) {
          return b;
        }
      }
      final error = validationError(draft, createdAt);
      if (error != null) throw ArgumentError(error);
      for (final b in [..._records.values, ..._development.values]) {
        if (!b.blocksAt(createdAt)) continue;
        if (b.customerId == owner &&
            b.bookingState == BookingState.pending &&
            (b.paymentStatus == PaymentStatus.unpaid ||
                b.paymentStatus == PaymentStatus.submitted)) {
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
      final internalId = 'MOCK-${(_nextId).toString().padLeft(6, '0')}';
      final reference = _localReferences && references != null
          ? await _assignReference(
              ReferenceKind.booking,
              LocalReferenceRegistry.bookingKey(internalId, draft.requestId),
            )
          : null;
      checkVisit();
      final booking = LocalBooking(
        id: internalId,
        referenceId: reference,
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

  Future<String> _assignReference(
    ReferenceKind kind,
    String key, {
    String? existingReference,
  }) async {
    try {
      return await references!.assign(
        kind,
        key,
        existingReference: existingReference,
      );
    } on ReferenceUnavailable {
      throw StateError('Local reference storage is unavailable. Please retry.');
    }
  }

  void _requirePaymentOpen(LocalBooking b) {
    if (b.isTerminal && b.bookingState != BookingState.expired) {
      throw StateError(
        'Receipt submission is unavailable for this ${b.bookingState.name} booking.',
      );
    }
    if (!b.awaitingPayment && b.bookingState != BookingState.expired) {
      throw StateError(
        'Payment receipt already submitted. Awaiting staff review; it cannot be changed.',
      );
    }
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
        var updated = current.withReceipt(
          current.receipt,
          submittedAt: clock(),
        );
        if (_localReferences && current.isLocal && references != null) {
          final payment = await _assignReference(
            ReferenceKind.payment,
            LocalReferenceRegistry.bookingKey(
              current.id,
              current.draft.requestId,
            ),
            existingReference: current.paymentReferenceId,
          );
          _expire(clock());
          await _flushExpired();
          current = _paymentBooking(id, visitId, owner);
          _requirePaymentOpen(current);
          updated = updated.withReferences(payment: payment);
        }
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
