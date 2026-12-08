import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/core/data/customer_data_source.dart';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/references/sgt_reference.dart';
import 'package:g_fleet_mobile/core/references/local_reference_registry.dart';
import 'package:g_fleet_mobile/features/emergency/data/emergency_repository.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';

import 'booking_store_test.dart' show exampleDraft;

class DelayedRegistry extends LocalReferenceRegistry {
  final gate = Completer<void>();
  @override
  Future<String> assign(
    ReferenceKind kind,
    String internalId, {
    String? vehicleCategory,
    String? existingReference,
  }) async {
    await gate.future;
    return super.assign(
      kind,
      internalId,
      vehicleCategory: vehicleCategory,
      existingReference: existingReference,
    );
  }
}

EmergencyRequest request({bool local = true}) => EmergencyRequest(
  id: 'LOCAL-SOS-1',
  customerReference: 'internal-owner',
  bookingReference: 'MOCK-000001',
  category: AssistanceCategory.breakdown,
  createdAt: DateTime(2039),
  state: LocalEmergencyState.draft,
  isLocal: local,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'corrupt ledger fails booking admission with a recoverable error',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(LocalReferenceRegistry.storageKey, 'corrupt');
      final store = BookingStore(
        references: LocalReferenceRegistry(),
        clock: () => DateTime(2039),
      );
      addTearDown(store.dispose);
      store.startVisit();
      await expectLater(
        store.confirm(exampleDraft(), visitId: store.visitId),
        throwsStateError,
      );
      expect(store.bookings, isEmpty);
    },
  );
  test('backend SOS cannot reuse a cached local request', () async {
    final repo = LocalEmergencyRepository(references: LocalReferenceRegistry());
    await repo.save(request());
    await expectLater(repo.save(request(local: false)), throwsStateError);
  });
  test('backend SOS cannot join an in-flight local request', () async {
    final registry = DelayedRegistry();
    final repo = LocalEmergencyRepository(references: registry);
    final saving = repo.save(request());
    final rejected = expectLater(
      repo.save(request(local: false)),
      throwsStateError,
    );
    registry.gate.complete();
    await saving;
    await rejected;
  });
  test('backend-first restore is enriched on later local visit', () async {
    final persistence = PreferencesBookingPersistence();
    final draft = exampleDraft();
    await persistence.write([
      LocalBooking(
        id: 'MOCK-000001',
        customerId: 'owner',
        draft: draft,
        quote: draft.quote,
        createdAt: DateTime(2039),
        expiresAt: DateTime(2039).add(const Duration(hours: 1)),
      ),
    ]);
    final store = BookingStore(
      persistence: persistence,
      references: LocalReferenceRegistry(),
      clock: () => DateTime(2039),
    );
    addTearDown(store.dispose);
    store.startVisit(
      customerId: 'owner',
      sourceMode: CustomerDataSource.backend,
    );
    await store.refresh();
    expect(store.bookings, isEmpty);
    expect((await persistence.read()).single.referenceId, isNull);
    store.startVisit(
      customerId: 'owner',
      sourceMode: CustomerDataSource.localPrototype,
    );
    await store.refresh();
    expect(store.bookings.single.referenceId, 'SGT-Booking-00005');
    expect((await persistence.read()).single.referenceId, 'SGT-Booking-00005');
    expect(store.bookings.single.id, 'MOCK-000001');
    expect(store.bookings.single.draft.requestId, draft.requestId);
  });
}
