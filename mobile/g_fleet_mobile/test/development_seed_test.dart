import 'customer_profile_test_support.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/core/development/development_seed_controller.dart';
import 'package:g_fleet_mobile/core/development/development_tools.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/domain/booking_draft.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/features/bookings/domain/rental_pricing.dart';
import 'package:g_fleet_mobile/features/home/data/sample_vehicles.dart';
import 'package:g_fleet_mobile/features/tracking/domain/vehicle_tracking.dart';

import 'customer_profile_test.dart' show openProfile;
import 'home_screen_test.dart' show chooseTab;
import 'booking_review_test.dart' show currentStore;

void main() {
  final now = DateTime.utc(2026, 11, 27, 10);
  test(
    'deterministic fixtures retain sample rates and stored pricing snapshots',
    () async {
      final first = DevelopmentFixtures.bookings(now);
      final second = DevelopmentFixtures.bookings(now);
      expect(first.map((b) => b.id), second.map((b) => b.id));
      expect(
        first.map((b) => b.draft.pickup),
        second.map((b) => b.draft.pickup),
      );
      expect(first[0].draft.pickup.isAfter(now), isTrue);
      expect(first[1].draft.pickup.isBefore(now), isTrue);
      expect(first[1].draft.returnAt.isAfter(now), isTrue);
      expect(first[2].draft.returnAt.isBefore(now), isTrue);
      expect(first.map((b) => b.draft.vehicle.category).toSet(), {
        'Sedan',
        'SUV',
        'MPV',
      });
      for (final booking in first) {
        expect(booking.quote.totalPesos, booking.draft.quote.totalPesos);
        expect(booking.status, 'Local mock');
      }
      final tracking = DevelopmentFixtures.tracking(now);
      expect(
        tracking['DEV-STALE']!.fix!.freshness(now, const Duration(minutes: 15)),
        DataFreshness.stale,
      );
      expect(
        tracking['DEV-LAST-KNOWN']!.availability,
        TrackingAvailability.unavailable,
      );
      for (final scenario in DevelopmentMessageScenario.values) {
        final messages = DevelopmentFixtures.messages(scenario, now);
        expect(messages.map((m) => m.id).toSet().length, messages.length);
        expect(messages.every((m) => !m.sentAt.isAfter(now)), isTrue);
      }
      expect(
        DevelopmentFixtures.messages(DevelopmentMessageScenario.empty, now),
        isEmpty,
      );
      expect(
        DevelopmentFixtures.messages(
          DevelopmentMessageScenario.unread,
          now,
        ).last.unread,
        isTrue,
      );
      expect(
        DevelopmentFixtures.messages(
          DevelopmentMessageScenario.sendFailure,
          now,
        ).first.simulateFailure,
        isTrue,
      );
    },
  );

  test(
    'load/reset/clear preserve manual bookings and visit ownership',
    () async {
      final store = BookingStore(clock: () => now);
      final visit = store.startVisit(developmentAllowed: () => true);
      final controller = DevelopmentSeedController(
        bookings: store,
        visitId: visit,
        referenceTime: now,
        canSeed: () => true,
      );
      final draft = BookingDraft(
        vehicle: sampleVehicles.first,
        pickup: now.add(const Duration(days: 1)),
        returnAt: now.add(const Duration(days: 2)),
      );
      final manual = await store.confirm(draft, visitId: visit, now: now);
      expect(controller.messageFixtures, isEmpty);
      controller.load();
      final revision = controller.revision;
      controller.load();
      expect(controller.revision, revision);
      expect(store.bookings.length, 4);
      expect(manual.id, 'MOCK-000001');
      expect(store.findById('DEV-BOOKING-1'), isNotNull);
      expect(
        identical(await store.confirm(draft, visitId: visit, now: now), manual),
        isTrue,
      );
      controller.reset();
      expect(store.bookings.length, 4);
      controller.clear();
      expect(store.bookings.single, same(manual));
      expect(controller.messageFixtures, isEmpty);
      controller.load();
      store.endVisit(visitId: visit);
      expect(controller.available, isFalse);
      expect(controller.active, isFalse);
      final next = store.startVisit(developmentAllowed: () => true);
      controller.reset();
      expect(store.bookings, isEmpty);
      expect(next, isNot(visit));
      controller.dispose();
      store.dispose();
    },
  );

  test(
    'store rejects opt-out, changing identity, invalid quote and duplicate IDs',
    () async {
      final store = BookingStore(clock: () => now);
      var visit = store.startVisit();
      expect(
        () => store.installDevelopmentBookings(
          DevelopmentFixtures.bookings(now),
          visitId: visit,
        ),
        throwsStateError,
      );
      var localIdentity = true;
      visit = store.startVisit(developmentAllowed: () => localIdentity);
      final records = DevelopmentFixtures.bookings(now);
      expect(
        () => store.installDevelopmentBookings([
          records.first,
          records.first,
        ], visitId: visit),
        throwsArgumentError,
      );
      final invalid = LocalBooking(
        id: 'DEV-BAD',
        draft: records.first.draft,
        quote: const RentalQuote(Duration(days: 1), 1, 1),
        createdAt: now,
      );
      expect(
        () => store.installDevelopmentBookings([invalid], visitId: visit),
        throwsArgumentError,
      );
      localIdentity = false;
      expect(
        () => store.installDevelopmentBookings(records, visitId: visit),
        throwsStateError,
      );
      store.dispose();
    },
  );

  testWidgets('explicit Profile controls load, clear and leave a clean visit', (
    tester,
  ) async {
    await openProfile(tester);
    final store = currentStore(tester);
    expect(store.bookings, isEmpty);
    final load = find.text('Load development sample data');
    await tester.ensureVisible(load);
    await tester.tap(load);
    await tester.pumpAndSettle();
    expect(store.bookings.length, 3);
    expect(find.text('Development samples active'), findsOneWidget);
    await tester.tap(load);
    await tester.pumpAndSettle();
    expect(store.bookings.length, 3);
    final clear = find.text('Clear development sample data');
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(store.bookings, isEmpty);
    await chooseTab(tester, 'Home');
    expect(find.byType(DevelopmentTools), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(store.bookings, isEmpty);
  });

  testWidgets('denied development controls do not render', (tester) async {
    final store = BookingStore(clock: () => now);
    final visit = store.startVisit();
    final controller = DevelopmentSeedController(
      bookings: store,
      visitId: visit,
      referenceTime: now,
      canSeed: () => false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DevelopmentTools(controller: controller)),
      ),
    );
    expect(find.text('Developer Tools (debug only)'), findsNothing);
    controller.load();
    expect(store.bookings, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    store.dispose();
  });

  testWidgets(
    'backend identity remains seed-ineligible during network failure',
    (tester) async {
      final repo = MockCustomerAuthRepository(
        identity: const CustomerIdentity('real-owner', isBackend: true),
      );
      await tester.pumpWidget(
        GFleetApp(
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: repo,
        ),
      );
      await tester.pumpAndSettle();
      await enterCustomerHome(tester);
      await chooseTab(tester, 'Profile');
      final store = currentStore(tester);
      expect(find.byType(DevelopmentTools), findsNothing);
      repo.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.byType(DevelopmentTools), findsNothing);
      expect(
        () => store.installDevelopmentBookings(
          DevelopmentFixtures.bookings(now),
          visitId: store.visitId,
        ),
        throwsStateError,
      );
      expect(store.bookings, isEmpty);
    },
  );
}
