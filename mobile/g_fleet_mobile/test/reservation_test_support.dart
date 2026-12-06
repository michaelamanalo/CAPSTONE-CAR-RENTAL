import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/domain/booking_draft.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';

/// Explicit expired history fixture, admitted through the real store with a past
/// controlled creation time. This keeps list/scroll tests compatible with the
/// one-unpaid-hold rule instead of bypassing it with many active reservations.
Future<LocalBooking> expiredHistory(
  BookingStore store,
  BookingDraft draft, {
  DateTime? createdAt,
}) async {
  final b = await store.confirm(
    draft,
    visitId: store.visitId,
    now: createdAt ?? DateTime(2020),
  );
  await store.refresh();
  return store.findById(b.id)!;
}
