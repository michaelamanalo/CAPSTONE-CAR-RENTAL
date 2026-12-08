import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/domain/booking_draft.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/features/home/data/sample_vehicles.dart';

import 'booking_store_test.dart' show exampleDraft;

class PausedPersistence implements BookingPersistence {
  final writing = Completer<void>();
  final release = Completer<void>();
  List<LocalBooking> saved = [];
  bool fail = false;
  @override
  Future<List<LocalBooking>> read() async => saved;
  @override
  Future<void> write(List<LocalBooking> bookings) async {
    if (!writing.isCompleted) writing.complete();
    await release.future;
    if (fail) throw StateError('disk failure');
    saved = bookings;
  }
}

void main() {
  late DateTime now;
  late BookingStore store;
  setUp(() {
    now = DateTime.utc(2039);
    store = BookingStore(clock: () => now);
    store.startVisit(customerId: 'customer-a');
  });
  tearDown(() => store.dispose());
  BookingDraft range(int start, int end, {int vehicle = 0}) => BookingDraft(
    vehicle: sampleVehicles[vehicle],
    pickup: DateTime.utc(2040, 1, start),
    returnAt: DateTime.utc(2040, 1, end),
  );

  test(
    'new reservation awaits payment with a default 60 minute deadline',
    () async {
      final booking = await store.confirm(
        exampleDraft(),
        visitId: store.visitId,
      );
      expect(booking.status, 'Awaiting payment');
      expect(booking.customerId, 'customer-a');
      expect(booking.createdAt, now);
      expect(booking.expiresAt, now.add(const Duration(minutes: 60)));
    },
  );
  test('hold duration is configurable and must be positive', () async {
    final custom = BookingStore(
      clock: () => now,
      holdDuration: const Duration(minutes: 7),
    );
    addTearDown(custom.dispose);
    custom.startVisit(customerId: 'customer-a');
    final b = await custom.confirm(range(10, 12), visitId: custom.visitId);
    expect(b.expiresAt!.difference(b.createdAt), const Duration(minutes: 7));
    expect(
      () => BookingStore(holdDuration: Duration.zero),
      throwsArgumentError,
    );
    expect(
      () => BookingStore(holdDuration: const Duration(seconds: -1)),
      throwsArgumentError,
    );
  });
  test('reconstructed duplicate and rapid simultaneous taps return the original hold', () async {
    final results = await Future.wait(
      List.generate(
        10,
        (_) => store.confirm(exampleDraft(), visitId: store.visitId),
      ),
    );
    expect(results.map((b) => b.id).toSet(), hasLength(1));
    expect(store.bookings, hasLength(1));
    now = now.add(const Duration(minutes: 20));
    final retry = await store.confirm(exampleDraft(), visitId: store.visitId);
    expect(retry.expiresAt, results.first.expiresAt);
    expect(retry.remainingAt(now), const Duration(minutes: 40));
  });
  test(
    'one unpaid hold per customer includes a different vehicle and schedule',
    () async {
      await store.confirm(range(10, 12), visitId: store.visitId);
      await expectLater(
        store.confirm(range(20, 22, vehicle: 1), visitId: store.visitId),
        throwsStateError,
      );
      expect(store.bookings, hasLength(1));
    },
  );
  for (final dates in [(11, 13), (9, 11), (10, 12), (9, 13), (10, 11)]) {
    test('overlap ${dates.$1}-${dates.$2} blocks another customer', () async {
      await store.confirm(range(10, 12), visitId: store.visitId);
      store.startVisit(customerId: 'customer-b');
      expect(
        store.availabilityError(range(dates.$1, dates.$2)),
        contains('temporarily reserved'),
      );
      await expectLater(
        store.confirm(range(dates.$1, dates.$2), visitId: store.visitId),
        throwsStateError,
      );
      expect(store.bookings, isEmpty);
    });
  }
  for (final dates in [(20, 22), (12, 14), (8, 10)]) {
    test(
      'non-overlapping or adjacent ${dates.$1}-${dates.$2} stays available',
      () async {
        await store.confirm(range(10, 12), visitId: store.visitId);
        store.startVisit(customerId: 'customer-b');
        expect(store.availabilityError(range(dates.$1, dates.$2)), isNull);
        final b = await store.confirm(
          range(dates.$1, dates.$2),
          visitId: store.visitId,
        );
        expect(b.customerId, 'customer-b');
        expect(store.bookings, hasLength(1));
      },
    );
  }
  test('another vehicle with the same schedule remains available', () async {
    await store.confirm(range(10, 12), visitId: store.visitId);
    store.startVisit(customerId: 'customer-b');
    expect(
      await store.confirm(range(10, 12, vehicle: 1), visitId: store.visitId),
      isNotNull,
    );
  });
  test('expiry at the exact deadline releases schedule and preserves history', () async {
    final draft = range(10, 12);
    final b = await store.confirm(draft, visitId: store.visitId);
    now = b.expiresAt!;
    await store.refresh();
    expect(store.bookings.single.status, 'Reservation expired');
    expect(store.availabilityError(draft), isNull);
    expect(store.bookings.single.remainingAt(now), Duration.zero);
    // Retrying the original request cannot restart it.
    expect(
      (await store.confirm(draft, visitId: store.visitId)).status,
      'Reservation expired',
    );
    expect(store.bookings, hasLength(1));
    // An explicit new request is validated and receives its own hold.
    final next = await store.confirm(range(10, 12), visitId: store.visitId);
    expect(next.id, isNot(b.id));
    expect(store.bookings, hasLength(2));
    now = b
        .createdAt; // A terminal state stays expired even after a clock rewind.
    expect(store.findById(b.id)!.status, 'Reservation expired');
  });
  test('expired reservation does not block a different customer', () async {
    final b = await store.confirm(range(10, 12), visitId: store.visitId);
    now = b.expiresAt!;
    store.startVisit(customerId: 'customer-b');
    await store.confirm(range(11, 13), visitId: store.visitId);
    store.startVisit(customerId: 'customer-a');
    expect(store.bookings.single.status, 'Reservation expired');
    await expectLater(
      store.confirm(range(11, 13), visitId: store.visitId),
      throwsStateError,
    );
  });
  test(
    'Home navigation keeps original deadline and owner-only history',
    () async {
      final b = await store.confirm(range(10, 12), visitId: store.visitId);
      final oldVisit = store.visitId;
      store.endVisit();
      expect(store.bookings, isEmpty);
      now = now.add(const Duration(minutes: 10));
      store.startVisit(customerId: 'customer-b');
      expect(store.findById(b.id), isNull);
      store.startVisit(customerId: 'customer-a');
      expect(store.bookings.single.expiresAt, b.expiresAt);
      expect(
        store.bookings.single.remainingAt(now),
        const Duration(minutes: 50),
      );
      await expectLater(
        store.confirm(range(20, 22), visitId: oldVisit),
        throwsStateError,
      );
    },
  );
  test(
    'ordinary restart restores full snapshot and remaining time without reset',
    () async {
      final disk = PreferencesBookingPersistence();
      final first = BookingStore(persistence: disk, clock: () => now);
      first.startVisit(customerId: 'customer-a');
      final draft = range(10, 12);
      final b = await first.confirm(draft, visitId: first.visitId);
      first.dispose();
      now = now.add(const Duration(minutes: 25));
      final restarted = BookingStore(
        persistence: PreferencesBookingPersistence(),
        clock: () => now,
        holdDuration: const Duration(minutes: 5),
      );
      addTearDown(restarted.dispose);
      restarted.startVisit(customerId: 'customer-a');
      await restarted.refresh();
      final restored = restarted.bookings.single;
      expect(restored.id, b.id);
      expect(restored.expiresAt, b.expiresAt);
      expect(restored.remainingAt(now), const Duration(minutes: 35));
      expect(restored.draft.vehicle.name, b.draft.vehicle.name);
      expect(restored.quote.totalPesos, b.quote.totalPesos);
      expect(restored.draft.requestId, draft.requestId);
      now = b.expiresAt!;
      await restarted.refresh();
      expect(
        (await restarted.confirm(draft, visitId: restarted.visitId)).status,
        'Reservation expired',
      );
      final third = BookingStore(
        persistence: PreferencesBookingPersistence(),
        clock: () => b.createdAt,
      );
      addTearDown(third.dispose);
      third.startVisit(customerId: 'customer-a');
      await third.refresh();
      expect(third.bookings.single.status, 'Reservation expired');
    },
  );
  test(
    'simultaneous conflicting local customers serialize behind the first write',
    () async {
      final disk = PausedPersistence();
      final queued = BookingStore(persistence: disk, clock: () => now);
      addTearDown(queued.dispose);
      queued.startVisit(customerId: 'customer-a');
      final first = queued.confirm(range(10, 12), visitId: queued.visitId);
      final stale = expectLater(first, throwsStateError);
      await disk.writing.future;
      expect(
        queued.bookings,
        isEmpty,
        reason: 'Success is only published after save',
      );
      queued.startVisit(customerId: 'customer-b');
      final second = queued.confirm(range(11, 13), visitId: queued.visitId);
      final rejected = expectLater(second, throwsStateError);
      disk.release.complete();
      await stale;
      await rejected;
      expect(disk.saved.single.id, 'MOCK-000001');
      expect(disk.saved.single.customerId, 'customer-a');
      expect(queued.bookings, isEmpty);
    },
  );
  test('failed persistence publishes no booking and allows retry without phantom conflict', () async {
    final disk = PausedPersistence()..fail = true;
    disk.release.complete();
    final queued = BookingStore(persistence: disk, clock: () => now);
    addTearDown(queued.dispose);
    queued.startVisit(customerId: 'customer-a');
    final draft = range(10, 12);
    await expectLater(
      queued.confirm(draft, visitId: queued.visitId),
      throwsStateError,
    );
    expect(queued.bookings, isEmpty);
    expect(queued.storageError, isNotNull);
    disk.fail = false;
    expect(
      (await queued.confirm(draft, visitId: queued.visitId)).id,
      'MOCK-000001',
    );
  });
  test(
    'malformed storage fails closed without overwriting saved history',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(PreferencesBookingPersistence.key, '{corrupt');
      final queued = BookingStore(
        persistence: PreferencesBookingPersistence(),
        clock: () => now,
      );
      addTearDown(queued.dispose);
      queued.startVisit(customerId: 'customer-a');
      await expectLater(
        queued.confirm(range(10, 12), visitId: queued.visitId),
        throwsStateError,
      );
      expect(queued.bookings, isEmpty);
      expect(prefs.getString(PreferencesBookingPersistence.key), '{corrupt');
    },
  );
  test(
    'retry persists terminal expiry before a restart and clock rewind',
    () async {
      final disk = PreferencesBookingPersistence();
      final first = BookingStore(persistence: disk, clock: () => now);
      first.startVisit(customerId: 'customer-a');
      final b = await first.confirm(range(10, 12), visitId: first.visitId);
      now = b.expiresAt!;
      expect(
        (await first.confirm(b.draft, visitId: first.visitId)).status,
        'Reservation expired',
      );
      first.dispose();
      now = b.createdAt;
      final restarted = BookingStore(persistence: disk, clock: () => now);
      addTearDown(restarted.dispose);
      restarted.startVisit(customerId: 'customer-a');
      await restarted.refresh();
      expect(restarted.bookings.single.status, 'Reservation expired');
      expect(
        restarted.bookings.single.draft.pickup.isUtc,
        isFalse,
        reason:
            'Restored rental dates must display in the device local timezone',
      );
    },
  );
  test(
    'UTC and local forms of the same schedule return the original hold',
    () async {
      final original = exampleDraft();
      final b = await store.confirm(original, visitId: store.visitId);
      final duplicate = BookingDraft(
        vehicle: original.vehicle,
        pickup: original.pickup.toUtc(),
        returnAt: original.returnAt.toUtc(),
      );
      now = now.add(const Duration(minutes: 10));
      final retried = await store.confirm(duplicate, visitId: store.visitId);
      expect(retried.id, b.id);
      expect(retried.expiresAt, b.expiresAt);
      expect(store.bookings, hasLength(1));
    },
  );
}
