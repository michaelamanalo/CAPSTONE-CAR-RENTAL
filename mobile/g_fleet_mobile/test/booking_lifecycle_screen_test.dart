import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_details_screen.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_scope.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/my_bookings_screen.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/features/notifications/data/preferences_notification_repository.dart';

import 'booking_form_test.dart' show tapVisible;
import 'booking_review_test.dart' show currentStore;
import 'booking_store_test.dart' show exampleDraft;
import 'home_screen_test.dart' show openHome;
import 'customer_profile_test_support.dart';
import 'notification_integration_test.dart' show openCenter;

void main() {
  for (final scenario in [
    DevelopmentBookingScenario.awaitingPayment,
    DevelopmentBookingScenario.receiptSubmitted,
    DevelopmentBookingScenario.bookingApproved,
    DevelopmentBookingScenario.pickupConfirmed,
    DevelopmentBookingScenario.returnConfirmed,
    DevelopmentBookingScenario.paymentRejected,
    DevelopmentBookingScenario.cancelled,
  ]) {
    testWidgets(
      'Details displays ${scenario.name} with separate payment state and no customer staff actions',
      (tester) async {
        final now = DateTime.utc(2039);
        final store = BookingStore(clock: () => now);
        addTearDown(store.dispose);
        final visit = store.startVisit(developmentAllowed: () => true);
        final b = DevelopmentFixtures.lifecycleBookings(scenario, now).single;
        store.installDevelopmentBookings([b], visitId: visit);
        await tester.pumpWidget(
          BookingScope(
            store: store,
            child: MaterialApp(home: BookingDetailsScreen(bookingId: b.id)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Status: ${b.status}'), findsOneWidget);
        expect(find.text('Payment: ${b.paymentLabel}'), findsOneWidget);
        expect(
          find.text('Booking lifecycle: ${b.bookingLabel}'),
          findsOneWidget,
        );
        if (b.bookingState == BookingState.active) {
          expect(
            find.textContaining('Active rental remaining:'),
            findsOneWidget,
          );
        } else {
          expect(find.textContaining('Active rental remaining:'), findsNothing);
        }
        if (b.bookingState == BookingState.rejected) {
          expect(
            find.textContaining('Reason: Fictional example'),
            findsOneWidget,
          );
        }
        expect(find.text('Approve booking'), findsNothing);
        expect(find.text('Confirm pickup'), findsNothing);
        expect(find.text('Confirm return'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'Active rental refreshes from injected clock; staff completion stops it',
    (tester) async {
      var now = DateTime.utc(2039);
      final reference = now;
      final store = BookingStore(clock: () => now);
      addTearDown(store.dispose);
      final visit = store.startVisit(developmentAllowed: () => true);
      store.installDevelopmentBookings(
        DevelopmentFixtures.lifecycleBookings(
          DevelopmentBookingScenario.pickupConfirmed,
          reference,
        ),
        visitId: visit,
      );
      await tester.pumpWidget(
        BookingScope(
          store: store,
          child: const MaterialApp(
            home: BookingDetailsScreen(bookingId: 'DEV-LIFECYCLE'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Active rental remaining: 2d 0h 0m'), findsOneWidget);
      now = now.add(const Duration(hours: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Active rental remaining: 1d 23h 0m'), findsOneWidget);
      store.installDevelopmentBookings(
        DevelopmentFixtures.lifecycleBookings(
          DevelopmentBookingScenario.returnConfirmed,
          reference,
        ),
        visitId: visit,
      );
      await tester.pump();
      expect(
        find.text('Rental countdown stopped. Return confirmed by staff.'),
        findsOneWidget,
      );
      now = now.add(const Duration(days: 3));
      await tester.pump(const Duration(hours: 2));
      expect(store.bookings.single.bookingState, BookingState.completed);
      expect(find.textContaining('Active rental remaining:'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'expired card offers ordinary new reservation browsing without reactivating history',
    (tester) async {
      final now = DateTime.utc(2039);
      final store = BookingStore(clock: () => now);
      addTearDown(store.dispose);
      final visit = store.startVisit(developmentAllowed: () => true);
      store.installDevelopmentBookings(
        DevelopmentFixtures.lifecycleBookings(
          DevelopmentBookingScenario.expired,
          now,
        ),
        visitId: visit,
      );
      var browse = 0;
      await tester.pumpWidget(
        BookingScope(
          store: store,
          child: MaterialApp(
            home: Scaffold(
              body: MyBookingsScreen(onBrowseVehicles: () => browse++),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Create a new reservation'));
      expect(browse, 1);
      expect(store.bookings.single.bookingState, BookingState.expired);
      expect(find.text('Resume Payment'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Home re-entry preserves notification read state without duplicated reservation notices',
    (tester) async {
      await openHome(tester);
      final store = currentStore(tester);
      await store.confirm(exampleDraft(), visitId: store.visitId);
      await tester.pumpAndSettle();
      final first = await openCenter(tester);
      expect(first.controller.notifications, hasLength(1));
      first.controller.markAllRead();
      await (first.controller.repository as PreferencesNotificationRepository)
          .flush();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await enterCustomerHome(tester);
      final second = await openCenter(tester);
      expect(second.controller.notifications, hasLength(1));
      expect(second.controller.unreadCount, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
