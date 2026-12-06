import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../home/data/sample_vehicles.dart';
import '../domain/booking_draft.dart';
import '../domain/local_booking.dart';
import '../domain/rental_pricing.dart';
import 'receipt_files.dart';

abstract interface class BookingPersistence {
  Future<List<LocalBooking>> read();
  Future<void> write(List<LocalBooking> bookings);
}

/// App-private, unencrypted prototype storage. One app-owned store is the writer.
class PreferencesBookingPersistence implements BookingPersistence {
  static const key = 'g_fleet.local_reservations.v1';
  @override
  Future<List<LocalBooking>> read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return [];
    final root = jsonDecode(raw) as Map<String, dynamic>;
    if (root['version'] != 1) {
      throw const FormatException('Unknown booking version');
    }
    final records = (root['bookings'] as List).map((item) {
      final j = item as Map<String, dynamic>;
      final v = j['vehicle'] as Map<String, dynamic>;
      final booking = LocalBooking(
        id: j['id'] as String,
        customerId: j['customerId'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        expiresAt: DateTime.parse(j['expiresAt'] as String),
        state: ReservationState.values.byName(j['state'] as String),
        receipt: j['receipt'] == null
            ? null
            : ReceiptAttachment(
                fileName: j['receipt']['fileName'] as String,
                byteLength: j['receipt']['byteLength'] as int,
              ),
        receiptSubmittedAt: j['receiptSubmittedAt'] == null
            ? null
            : DateTime.parse(j['receiptSubmittedAt'] as String),
        draft: BookingDraft(
          requestId: j['requestId'] as String,
          vehicle: SampleVehicle(
            make: v['make'] as String,
            model: v['model'] as String,
            category: v['category'] as String,
            dailyRatePesos: v['dailyRatePesos'] as int,
          ),
          pickup: DateTime.parse(j['pickup'] as String).toLocal(),
          returnAt: DateTime.parse(j['returnAt'] as String).toLocal(),
        ),
        quote: RentalQuote(
          Duration(microseconds: j['elapsedUs'] as int),
          j['billedDays'] as int,
          j['totalPesos'] as int,
        ),
      );
      final expected = booking.draft.quote;
      if (!RegExp(r'^MOCK-\d+$').hasMatch(booking.id) ||
          booking.customerId!.isEmpty ||
          !booking.expiresAt!.isAfter(booking.createdAt) ||
          booking.quote.elapsed != expected.elapsed ||
          booking.quote.billedDays != expected.billedDays ||
          booking.quote.totalPesos != expected.totalPesos) {
        throw const FormatException('Invalid reservation snapshot');
      }
      if ((booking.receipt != null &&
              (!PrivateReceiptFiles.validName(booking.receipt!.fileName) ||
                  booking.receipt!.byteLength <= 0 ||
                  booking.receipt!.byteLength > 5 * 1024 * 1024)) ||
          (booking.state == ReservationState.awaitingVerification) !=
              (booking.receiptSubmittedAt != null) ||
          (booking.receiptSubmittedAt != null &&
              (booking.receipt == null ||
                  booking.receiptSubmittedAt!.isBefore(booking.createdAt) ||
                  !booking.receiptSubmittedAt!.isBefore(booking.expiresAt!)))) {
        throw const FormatException('Invalid receipt snapshot');
      }
      return booking;
    }).toList();
    if (records.map((b) => b.id).toSet().length != records.length) {
      throw const FormatException('Duplicate reservation IDs');
    }
    return records;
  }

  @override
  Future<void> write(List<LocalBooking> bookings) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode({
      'version': 1,
      'bookings': bookings
          .map(
            (b) => {
              'id': b.id,
              'customerId': b.customerId,
              'requestId': b.draft.requestId,
              'createdAt': b.createdAt.toUtc().toIso8601String(),
              'expiresAt': b.expiresAt!.toUtc().toIso8601String(),
              'state': b.state.name,
              'receipt': b.receipt == null
                  ? null
                  : {
                      'fileName': b.receipt!.fileName,
                      'byteLength': b.receipt!.byteLength,
                    },
              'receiptSubmittedAt': b.receiptSubmittedAt
                  ?.toUtc()
                  .toIso8601String(),
              'pickup': b.draft.pickup.toUtc().toIso8601String(),
              'returnAt': b.draft.returnAt.toUtc().toIso8601String(),
              'vehicle': {
                'make': b.draft.vehicle.make,
                'model': b.draft.vehicle.model,
                'category': b.draft.vehicle.category,
                'dailyRatePesos': b.draft.vehicle.dailyRatePesos,
              },
              'elapsedUs': b.quote.elapsed.inMicroseconds,
              'billedDays': b.quote.billedDays,
              'totalPesos': b.quote.totalPesos,
            },
          )
          .toList(),
    });
    if (!await prefs.setString(key, raw)) {
      throw StateError(
        'Local reservation storage is unavailable. Please retry.',
      );
    }
  }
}
