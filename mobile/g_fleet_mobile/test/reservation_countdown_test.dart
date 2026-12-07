import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_scope.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_review_screen.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/widgets/reservation_countdown.dart';

import 'booking_store_test.dart' show exampleDraft;
import 'reservation_hold_test.dart' show PausedPersistence;
import 'customer_profile_test_support.dart';
import 'home_screen_test.dart' show chooseTab;

void main() {
  testWidgets(
    'HH:MM:SS uses saved expiry across navigation and lifecycle resume',
    (tester) async {
      var now = DateTime.utc(2039);
      final store = BookingStore(clock: () => now);
      addTearDown(store.dispose);
      store.startVisit(customerId: 'a');
      final b = await store.confirm(exampleDraft(), visitId: store.visitId);
      Widget countdown() => ReservationCountdown(bookingId: b.id);
      await tester.pumpWidget(
        BookingScope(
          store: store,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Column(
                  children: [
                    countdown(),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(body: countdown()),
                        ),
                      ),
                      child: const Text('Open details'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('01:00:00'), findsOneWidget);
      now = now.add(const Duration(minutes: 15, seconds: 3));
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
      expect(find.textContaining('00:44:57'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.textContaining('00:44:57'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 30));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.textContaining('00:14:57'), findsOneWidget);
      now = b.expiresAt!;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.textContaining('Reservation expired.'), findsOneWidget);
      expect(store.bookings.single.status, 'Reservation expired');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'new app instance restores correct local customer countdown and history',
    (tester) async {
      var now = DateTime.utc(2039);
      BookingStore freshStore() => BookingStore(
        persistence: PreferencesBookingPersistence(),
        clock: () => now,
      );
      var store = freshStore();
      Future<void> openApp() async {
        await tester.pumpWidget(
          GFleetApp(
            bookingStore: store,
            profileRepository: const CompletedCustomerProfiles(),
          ),
        );
        await enterCustomerHome(tester);
        await chooseTab(tester, 'Bookings');
      }

      await openApp();
      final b = await store.confirm(exampleDraft(), visitId: store.visitId);
      await tester.pumpAndSettle();
      expect(b.customerId, 'test-local-owner');
      expect(find.textContaining('01:00:00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      now = now.add(const Duration(minutes: 17));
      store = freshStore();
      await openApp();
      expect(find.text('Reference: ${b.displayReference}'), findsOneWidget);
      expect(find.textContaining('00:43:00'), findsOneWidget);
      expect(store.bookings.single.expiresAt, b.expiresAt);
      await tester.pumpWidget(const SizedBox.shrink());
      now = b.expiresAt!;
      store = freshStore();
      await openApp();
      expect(find.text('Status: Reservation expired'), findsOneWidget);
      expect(find.textContaining('Reservation expired.'), findsOneWidget);
      expect(store.availabilityError(exampleDraft()), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'pending submission disables action and double callbacks save once',
    (tester) async {
      var now = DateTime.utc(2039);
      final disk = PausedPersistence();
      final store = BookingStore(persistence: disk, clock: () => now);
      addTearDown(store.dispose);
      store.startVisit(customerId: 'a');
      await tester.pumpWidget(
        BookingScope(
          store: store,
          child: MaterialApp(home: BookingReviewScreen(draft: exampleDraft())),
        ),
      );
      final action = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Confirm Mock Booking'),
          )
          .onPressed!;
      action();
      action();
      await tester.pump();
      expect(
        find.widgetWithText(FilledButton, 'Saving reservation…'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Saving reservation…'),
            )
            .onPressed,
        isNull,
      );
      expect(store.bookings, isEmpty);
      disk.release.complete();
      await tester.pumpAndSettle();
      expect(store.bookings, hasLength(1));
      now = now.add(const Duration(hours: 1));
      await store.refresh();
      await tester.pump();
      expect(find.text('Status: Reservation expired'), findsOneWidget);
      expect(find.textContaining('Reservation expired.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
