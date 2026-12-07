import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/core/development/development_seed_controller.dart';

import 'booking_store_test.dart' show exampleDraft;

LocalBooking customerSnapshot(
  LocalBooking b, {
  String id = 'MOCK-000001',
  String owner = 'a',
}) => LocalBooking(
  id: id,
  customerId: owner,
  draft: b.draft,
  quote: b.quote,
  createdAt: b.createdAt,
  expiresAt: b.expiresAt,
  bookingState: b.bookingState,
  paymentStatus: b.paymentStatus,
  receipt: b.receipt,
  receiptSubmittedAt: b.receiptSubmittedAt,
  paymentReviewedAt: b.paymentReviewedAt,
  approvedAt: b.approvedAt,
  activatedAt: b.activatedAt,
  completedAt: b.completedAt,
  closedAt: b.closedAt,
  publicRejectionReason: b.publicRejectionReason,
);

void main() {
  final now = DateTime.utc(2039);
  LocalBooking fixture(DevelopmentBookingScenario scenario) =>
      DevelopmentFixtures.lifecycleBookings(scenario, now).single;
  test('booking lifecycle can represent staff-approved active and completed states', () {
    expect(
      BookingState.values.map((s) => s.name),
      containsAll([
        'pending',
        'approved',
        'active',
        'completed',
        'cancelled',
        'rejected',
        'expired',
      ]),
    );
    expect(PaymentStatus.values.map((s) => s.name), [
      'unpaid',
      'submitted',
      'verified',
      'rejected',
    ]);
  });
  final matrix = <DevelopmentBookingScenario, Set<BookingEvent>>{
    DevelopmentBookingScenario.awaitingPayment: {
      BookingEvent.receiptSubmitted,
      BookingEvent.bookingRejected,
      BookingEvent.cancelled,
      BookingEvent.expired,
    },
    DevelopmentBookingScenario.receiptSubmitted: {
      BookingEvent.paymentVerified,
      BookingEvent.paymentRejected,
      BookingEvent.bookingRejected,
      BookingEvent.cancelled,
    },
    DevelopmentBookingScenario.paymentVerified: {
      BookingEvent.bookingApproved,
      BookingEvent.bookingRejected,
      BookingEvent.cancelled,
    },
    DevelopmentBookingScenario.bookingApproved: {
      BookingEvent.pickupConfirmed,
      BookingEvent.cancelled,
    },
    DevelopmentBookingScenario.pickupConfirmed: {BookingEvent.returnConfirmed},
    DevelopmentBookingScenario.returnConfirmed: {},
    DevelopmentBookingScenario.paymentRejected: {},
    DevelopmentBookingScenario.bookingRejected: {},
    DevelopmentBookingScenario.cancelled: {},
    DevelopmentBookingScenario.expired: {},
  };
  for (final entry in matrix.entries) {
    test(
      'transition matrix ${entry.key.name} permits only explicitly allowed events',
      () {
        var b = fixture(entry.key);
        if (b.awaitingPayment) {
          b = b.withReceipt(
            const ReceiptAttachment(
              fileName: '00000000000000000000000000000000.png',
              byteLength: 1,
            ),
          );
        }
        for (final event in BookingEvent.values) {
          final at = event == BookingEvent.expired ? b.expiresAt! : now;
          if (entry.value.contains(event)) {
            final next = b.transition(
              event,
              at,
              publicReason: 'Public example reason',
            );
            next.validateLifecycle();
            expect(next.id, b.id);
            expect(next.expiresAt, b.expiresAt);
          } else {
            expect(
              () => b.transition(event, at),
              throwsStateError,
              reason: event.name,
            );
          }
        }
      },
    );
  }
  test('verification does not approve, approve does not pick up, clock does not complete', () {
    final submitted = fixture(DevelopmentBookingScenario.receiptSubmitted);
    expect(submitted.bookingState, BookingState.pending);
    expect(submitted.paymentStatus, PaymentStatus.submitted);
    final verified = submitted.transition(BookingEvent.paymentVerified, now);
    expect(verified.bookingState, BookingState.pending);
    expect(verified.rentalRemainingAt(now), Duration.zero);
    final approved = verified.transition(BookingEvent.bookingApproved, now);
    expect(approved.status, 'Booking confirmed');
    expect(approved.rentalRemainingAt(now), Duration.zero);
    final active = approved.transition(BookingEvent.pickupConfirmed, now);
    expect(
      active.rentalRemainingAt(now),
      active.draft.returnAt.difference(now),
    );
    expect(
      active.rentalRemainingAt(
        active.draft.returnAt.add(const Duration(days: 1)),
      ),
      Duration.zero,
    );
    expect(active.bookingState, BookingState.active);
    final completed = active.transition(BookingEvent.returnConfirmed, now);
    expect(completed.rentalRemainingAt(now), Duration.zero);
    expect(completed.blocksAt(now), isFalse);
  });
  for (final scenario in matrix.keys) {
    test(
      'restores ${scenario.name} with separate payment state and original deadline',
      () async {
        final b = customerSnapshot(fixture(scenario));
        final disk = PreferencesBookingPersistence();
        await disk.write([b]);
        final restored = (await disk.read()).single;
        expect(restored.bookingState, b.bookingState);
        expect(restored.paymentStatus, b.paymentStatus);
        expect(restored.expiresAt, b.expiresAt);
        expect(restored.publicRejectionReason, b.publicRejectionReason);
        expect(restored.blocksAt(now), b.blocksAt(now));
      },
    );
  }
  for (final scenario in [
    DevelopmentBookingScenario.paymentVerified,
    DevelopmentBookingScenario.bookingApproved,
    DevelopmentBookingScenario.pickupConfirmed,
  ]) {
    test(
      '${scenario.name} protects overlap but allows same-owner non-overlapping dates',
      () async {
        final disk = PreferencesBookingPersistence();
        final b = customerSnapshot(fixture(scenario));
        await disk.write([b]);
        final store = BookingStore(clock: () => now, persistence: disk);
        addTearDown(store.dispose);
        store.startVisit(customerId: 'a');
        await store.refresh();
        expect(store.availabilityError(exampleDraft()), isNull);
        expect(
          await store.confirm(exampleDraft(), visitId: store.visitId),
          isNotNull,
        );
        store.startVisit(customerId: 'b');
        final overlap = exampleDraft(
          pickup: now.add(const Duration(days: 1, hours: 1)),
          returnAt: now.add(const Duration(days: 1, hours: 2)),
        );
        expect(store.availabilityError(overlap), isNotNull);
        await expectLater(
          store.confirm(overlap, visitId: store.visitId),
          throwsStateError,
        );
      },
    );
  }
  for (final scenario in [
    DevelopmentBookingScenario.awaitingPayment,
    DevelopmentBookingScenario.receiptSubmitted,
  ]) {
    test(
      '${scenario.name} retains existing one-unpaid-unverified hold cap in preview and admission',
      () async {
        final disk = PreferencesBookingPersistence();
        await disk.write([customerSnapshot(fixture(scenario))]);
        final store = BookingStore(clock: () => now, persistence: disk);
        addTearDown(store.dispose);
        store.startVisit(customerId: 'a');
        await store.refresh();
        expect(
          store.availabilityError(exampleDraft()),
          contains('unpaid reservation'),
        );
        await expectLater(
          store.confirm(exampleDraft(), visitId: store.visitId),
          throwsStateError,
        );
      },
    );
  }
  for (final scenario in [
    DevelopmentBookingScenario.expired,
    DevelopmentBookingScenario.cancelled,
    DevelopmentBookingScenario.paymentRejected,
    DevelopmentBookingScenario.bookingRejected,
    DevelopmentBookingScenario.returnConfirmed,
  ]) {
    test(
      '${scenario.name} releases schedule, keeps history and rejects receipt changes',
      () async {
        final disk = PreferencesBookingPersistence();
        final b = customerSnapshot(fixture(scenario));
        await disk.write([b]);
        final store = BookingStore(clock: () => now, persistence: disk);
        addTearDown(store.dispose);
        store.startVisit(customerId: 'a');
        await store.refresh();
        expect(store.availabilityError(b.draft), isNull);
        await expectLater(
          store.selectReceipt(
            b.id,
            XFile('unused.png'),
            visitId: store.visitId,
          ),
          throwsStateError,
        );
        await expectLater(
          store.submitReceipt(b.id, visitId: store.visitId),
          throwsStateError,
        );
        expect(store.bookings.single.bookingState, b.bookingState);
        final newBooking = await store.confirm(
          exampleDraft(),
          visitId: store.visitId,
        );
        expect(newBooking.id, isNot(b.id));
        expect(store.bookings, hasLength(2));
      },
    );
  }
  test(
    'old v1 pending/receipt records migrate without resetting their timestamps',
    () async {
      final disk = PreferencesBookingPersistence();
      for (final scenario in [
        DevelopmentBookingScenario.awaitingPayment,
        DevelopmentBookingScenario.receiptSubmitted,
      ]) {
        final b = customerSnapshot(fixture(scenario));
        await disk.write([b]);
        final prefs = await SharedPreferences.getInstance();
        final json = jsonDecode(
          prefs.getString(PreferencesBookingPersistence.key)!,
        ) as Map<String, dynamic>;
        final record =
            (json['bookings'] as List).single as Map<String, dynamic>;
        for (final key in [
          'bookingState',
          'paymentStatus',
          'paymentReviewedAt',
          'approvedAt',
          'activatedAt',
          'completedAt',
          'closedAt',
          'publicRejectionReason',
        ]) {
          record.remove(key);
        }
        await prefs.setString(
          PreferencesBookingPersistence.key,
          jsonEncode(json),
        );
        final restored = (await disk.read()).single;
        expect(restored.bookingState, BookingState.pending);
        expect(restored.paymentStatus, b.paymentStatus);
        expect(restored.expiresAt, b.expiresAt);
        expect(restored.receiptSubmittedAt, b.receiptSubmittedAt);
      }
    },
  );
  test('restoration rejects fabricated approval history on an unpaid pending snapshot', () async {
    final disk = PreferencesBookingPersistence();
    await disk.write([
      customerSnapshot(fixture(DevelopmentBookingScenario.awaitingPayment)),
    ]);
    final prefs = await SharedPreferences.getInstance();
    final json = jsonDecode(
      prefs.getString(PreferencesBookingPersistence.key)!,
    ) as Map<String, dynamic>;
    final record = (json['bookings'] as List).single as Map<String, dynamic>;
    record['approvedAt'] = now.toIso8601String();
    record['activatedAt'] = now.toIso8601String();
    record['completedAt'] = now.toIso8601String();
    await prefs.setString(PreferencesBookingPersistence.key, jsonEncode(json));
    await expectLater(disk.read(), throwsStateError);
  });
  test(
    'debug lifecycle fixtures never overwrite or persist customer history',
    () async {
      final disk = PreferencesBookingPersistence();
      final store = BookingStore(clock: () => now, persistence: disk);
      addTearDown(store.dispose);
      final visit = store.startVisit(
        customerId: 'a',
        developmentAllowed: () => true,
      );
      final saved = await store.confirm(exampleDraft(), visitId: visit);
      final seed = DevelopmentSeedController(
        bookings: store,
        visitId: visit,
        referenceTime: now,
        canSeed: () => true,
      );
      addTearDown(seed.dispose);
      seed.load();
      seed.selectBookingScenario(DevelopmentBookingScenario.bookingApproved);
      expect(
        store.findById('DEV-LIFECYCLE')!.bookingState,
        BookingState.approved,
      );
      expect((await disk.read()).map((b) => b.id), [saved.id]);
      seed.clear();
      expect(store.bookings.single.id, saved.id);
      store.endVisit();
      expect(seed.available, isFalse);
      seed.selectBookingScenario(DevelopmentBookingScenario.pickupConfirmed);
      expect(store.bookings, isEmpty);
    },
  );
  test('debug unpaid fixture expires consistently without persisting synthetic history', () async {
    var time = now;
    final disk = PreferencesBookingPersistence();
    final store = BookingStore(clock: () => time, persistence: disk);
    addTearDown(store.dispose);
    final visit = store.startVisit(
      customerId: 'a',
      developmentAllowed: () => true,
    );
    store.installDevelopmentBookings(
      DevelopmentFixtures.lifecycleBookings(
        DevelopmentBookingScenario.awaitingPayment,
        now,
      ),
      visitId: visit,
    );
    time = time.add(const Duration(hours: 1));
    await store.refresh();
    expect(store.bookings.single.bookingState, BookingState.expired);
    expect(await disk.read(), isEmpty);
  });
}
