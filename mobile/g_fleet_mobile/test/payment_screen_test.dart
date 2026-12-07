import 'booking_review_test.dart' show referenceFor;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_scope.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/payment_instructions_screen.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/features/bookings/domain/payment_instructions.dart';

import 'booking_store_test.dart' show exampleDraft;
import 'booking_review_test.dart' show openReview;
import 'booking_form_test.dart' show tapVisible;
import 'customer_profile_test_support.dart';
import 'home_screen_test.dart' show chooseTab;
import 'payment_test_support.dart';

Future<void> tapResume(WidgetTester tester) async {
  final target = find.text('Resume Payment');
  final scroll = find
      .descendant(
        of: find.byKey(const PageStorageKey('my-bookings')),
        matching: find.byType(Scrollable),
      )
      .first;
  for (var i = 0; i < 20 && target.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scroll, const Offset(0, -180));
    await tester.pumpAndSettle();
  }
  await tester.tap(target.hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List png;
  setUpAll(() async {
    png = await receiptPng();
  });

  Future<(BookingStore, MemoryReceiptFiles, FixedReceiptPicker, LocalBooking)>
  payment(WidgetTester tester, DateTime Function() clock) async {
    final files = MemoryReceiptFiles(png);
    final store = BookingStore(clock: clock, receiptFiles: files);
    addTearDown(store.dispose);
    store.startVisit(customerId: 'a');
    final b = await store.confirm(exampleDraft(), visitId: store.visitId);
    final picker = FixedReceiptPicker(XFile.fromData(png, path: 'receipt.png'));
    await tester.pumpWidget(
      BookingScope(
        store: store,
        child: MaterialApp(
          home: PaymentInstructionsScreen(bookingId: b.id, picker: picker),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (store, files, picker, b);
  }

  testWidgets(
    'new reservation opens payment instructions and Continue later recovers same booking',
    (tester) async {
      await openReview(tester);
      await tapVisible(tester, find.text('Confirm Mock Booking'));
      expect(find.text('Payment instructions'), findsOneWidget);
      expect(find.text('Toyota Vios'), findsOneWidget);
      expect(
        find.text('Reference: ${referenceFor(tester, 'MOCK-000001')}'),
        findsOneWidget,
      );
      expect(find.textContaining('Estimated total:'), findsOneWidget);
      expect(find.textContaining('01:00:'), findsOneWidget);
      expect(find.text('GCash'), findsOneWidget);
      expect(find.text('Maya'), findsOneWidget);
      expect(find.text('Bank transfer'), findsOneWidget);
      expect(find.textContaining('DEMONSTRATION ONLY.'), findsOneWidget);
      await tapVisible(tester, find.text('Continue later'));
      expect(find.text('My Bookings'), findsOneWidget);
      await tapResume(tester);
      expect(find.text('Payment instructions'), findsOneWidget);
      expect(
        find.text('Reference: ${referenceFor(tester, 'MOCK-000001')}'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'select previews a saved draft and supports replacement and removal',
    (tester) async {
      final (store, files, _, b) = await payment(
        tester,
        () => DateTime.utc(2039),
      );
      await tapVisible(tester, find.text('Select receipt image'));
      expect(
        find.byWidgetPredicate(
          (w) => w is Image && w.semanticLabel == 'Payment receipt preview',
        ),
        findsOneWidget,
      );
      expect(store.findById(b.id)!.receiptSubmittedAt, isNull);
      final first = store.findById(b.id)!.receipt!.fileName;
      await tapVisible(tester, find.text('Replace receipt image'));
      expect(store.findById(b.id)!.receipt!.fileName, isNot(first));
      expect(files.files, hasLength(1));
      await tapVisible(tester, find.text('Remove receipt image'));
      expect(store.findById(b.id)!.receipt, isNull);
      expect(
        find.byWidgetPredicate(
          (w) => w is Image && w.semanticLabel == 'Payment receipt preview',
        ),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Submit proof of payment'),
            )
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'submission guards repeated callbacks and shows only unverified state',
    (tester) async {
      var now = DateTime.utc(2039);
      final (store, files, _, b) = await payment(tester, () => now);
      await tapVisible(tester, find.text('Select receipt image'));
      final gate = Completer<void>();
      files.beforeRead = () => gate.future;
      final action = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Submit proof of payment'),
          )
          .onPressed!;
      action();
      action();
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Saving receipt...'),
            )
            .onPressed,
        isNull,
      );
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Payment status: Submitted'), findsOneWidget);
      expect(
        find.text('Status: Awaiting payment verification'),
        findsOneWidget,
      );
      expect(find.textContaining('countdown stopped'), findsOneWidget);
      expect(
        find.textContaining(
          'Payment receipt submitted. Awaiting verification by SGT.',
        ),
        findsOneWidget,
      );
      expect(find.text('Payment successful. Booking confirmed.'), findsNothing);
      now = b.expiresAt!.add(const Duration(hours: 1));
      await store.refresh();
      await tester.pump();
      expect(
        store.findById(b.id)!.state,
        ReservationState.awaitingVerification,
      );
      expect(find.textContaining('Your reservation expires in'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'expiry while picker is open disables submission and explains manual assistance',
    (tester) async {
      var now = DateTime.utc(2039);
      final (store, _, picker, b) = await payment(tester, () => now);
      picker.onPick = () async {
        now = b.expiresAt!;
      };
      await tapVisible(tester, find.text('Select receipt image'));
      expect(
        find.text(
          'This reservation has expired. Payment receipts can no longer be submitted for this booking.',
        ),
        findsWidgets,
      );
      expect(
        find.text(
          'If you have already made a payment, please contact SGT Car Rentals for assistance.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Submit proof of payment'),
            )
            .onPressed,
        isNull,
      );
      expect(store.findById(b.id)!.receipt, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'canceled picker leaves original saved booking and deadline unchanged',
    (tester) async {
      final (store, _, picker, b) = await payment(
        tester,
        () => DateTime.utc(2039),
      );
      picker.result = null;
      await tapVisible(tester, find.text('Select receipt image'));
      expect(store.bookings, hasLength(1));
      expect(store.findById(b.id)!.expiresAt, b.expiresAt);
      expect(store.findById(b.id)!.receipt, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'app recreation restores session booking and selected draft for Resume Payment',
    (tester) async {
      var now = DateTime.utc(2039);
      final files = MemoryReceiptFiles(png);
      BookingStore fresh() => BookingStore(
        clock: () => now,
        receiptFiles: files,
        persistence: PreferencesBookingPersistence(),
      );
      var store = fresh();
      Future<void> open() async {
        await tester.pumpWidget(
          GFleetApp(
            bookingStore: store,
            profileRepository: const CompletedCustomerProfiles(),
          ),
        );
        await enterCustomerHome(tester);
        await chooseTab(tester, 'Bookings');
      }

      await open();
      final b = await store.confirm(exampleDraft(), visitId: store.visitId);
      await store.selectReceipt(
        b.id,
        XFile.fromData(png, path: 'receipt.png'),
        visitId: store.visitId,
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      now = now.add(const Duration(minutes: 17));
      store = fresh();
      await open();
      await tapResume(tester);
      expect(find.text('Reference: ${b.displayReference}'), findsOneWidget);
      expect(find.textContaining('00:43:00'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Image && w.semanticLabel == 'Payment receipt preview',
        ),
        findsOneWidget,
      );
      expect(store.bookings, hasLength(1));
      expect(store.bookings.single.customerId, 'test-local-owner');
      await tapVisible(tester, find.text('Submit proof of payment'));
      expect(store.bookings.single.paymentStatus, PaymentStatus.submitted);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'instruction information is configurable without payable demo accounts',
    (tester) async {
      final (store, _, _, b) = await payment(tester, () => DateTime.utc(2039));
      await tester.pumpWidget(
        BookingScope(
          store: store,
          child: MaterialApp(
            home: PaymentInstructionsScreen(
              bookingId: b.id,
              instructions: const PaymentInstructions(
                methods: {'Shop': 'DEMO custom instructions'},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('DEMO custom instructions'), findsOneWidget);
      expect(find.text('GCash'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('queued Continue later callbacks pop only the payment route', (
    tester,
  ) async {
    final (store, _, _, b) = await payment(tester, () => DateTime.utc(2039));
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      BookingScope(
        store: store,
        child: MaterialApp(
          key: UniqueKey(),
          navigatorKey: navigator,
          home: const Scaffold(body: Text('Root marker')),
        ),
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Details marker')),
      ),
    );
    await tester.pumpAndSettle();
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => PaymentInstructionsScreen(bookingId: b.id),
      ),
    );
    await tester.pumpAndSettle();
    final action = tester
        .widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Continue later'),
        )
        .onPressed!;
    action();
    action();
    await tester.pumpAndSettle();
    expect(find.text('Details marker'), findsOneWidget);
    expect(find.text('Root marker'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final brightness in Brightness.values) {
    testWidgets(
      'payment instructions scroll at 320px and large text in ${brightness.name}',
      (tester) async {
        await payment(tester, () => DateTime.utc(2039));
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Continue later'));
        expect(find.text('Continue later').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
