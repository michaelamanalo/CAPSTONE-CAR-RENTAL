import 'package:flutter/foundation.dart';

import '../domain/booking_draft.dart';
import '../domain/local_booking.dart';
import '../domain/rental_pricing.dart';

/// App-owned memory, with records restricted to a single Home visit.
class BookingStore extends ChangeNotifier {
  final _confirmed = Map<BookingDraft, LocalBooking>.identity();
  final Map<String, LocalBooking> _development = {};
  int _nextId = 1;
  int _visitId = 0;
  bool _active = false;
  bool Function()? _developmentAllowed;

  int get visitId => _visitId;
  bool isActiveVisit(int id) => _active && id == _visitId;
  List<LocalBooking> get bookings =>
      List.unmodifiable([..._confirmed.values, ..._development.values]);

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
    notifyListeners();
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
    notifyListeners();
  }

  // Called only when Home mounts, before visit consumers are built.
  int startVisit({bool Function()? developmentAllowed}) {
    _confirmed.clear();
    _development.clear();
    _active = true;
    _developmentAllowed = developmentAllowed;
    return ++_visitId;
  }

  void endVisit({int? visitId, bool notify = true}) {
    if (visitId != null && visitId != _visitId) return;
    final changed = _confirmed.isNotEmpty || _development.isNotEmpty;
    _confirmed.clear();
    _development.clear();
    _active = false;
    _developmentAllowed = null;
    if (changed && notify) notifyListeners();
  }

  LocalBooking? findById(String id) {
    for (final booking in bookings) {
      if (booking.id == id) return booking;
    }
    return null;
  }

  static String? validationError(BookingDraft draft, DateTime now) {
    final scheduleError = RentalPricing.validateSchedule(
      draft.pickup,
      draft.returnAt,
      now,
    );
    if (scheduleError != null) return scheduleError;
    if (draft.vehicle.dailyRatePesos <= 0) {
      return 'A positive sample rate is required.';
    }
    return null;
  }

  LocalBooking confirm(
    BookingDraft draft, {
    required int visitId,
    DateTime? now,
  }) {
    if (!_active || visitId != _visitId) {
      throw StateError(
        'This Home visit has ended. Start a new local booking from Home.',
      );
    }
    final existing = _confirmed[draft];
    if (existing != null) return existing;
    final createdAt = now ?? DateTime.now();
    final error = validationError(draft, createdAt);
    if (error != null) throw ArgumentError(error);
    final booking = LocalBooking(
      id: 'MOCK-${(_nextId++).toString().padLeft(6, '0')}',
      draft: draft,
      quote: draft.quote,
      createdAt: createdAt,
    );
    _confirmed[draft] = booking;
    notifyListeners();
    return booking;
  }

  @override
  void dispose() {
    endVisit(notify: false);
    super.dispose();
  }
}
