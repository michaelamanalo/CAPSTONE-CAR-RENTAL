import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/core/references/local_reference_registry.dart';
import 'package:g_fleet_mobile/core/references/sgt_reference.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/receipt_files.dart';
import 'package:g_fleet_mobile/features/bookings/domain/booking_draft.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/payment_instructions_screen.dart';
import 'package:g_fleet_mobile/features/emergency/data/emergency_repository.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';
import 'package:g_fleet_mobile/features/home/data/sample_vehicles.dart';
import 'package:g_fleet_mobile/features/notifications/data/preferences_notification_repository.dart';
import 'package:g_fleet_mobile/features/notifications/presentation/notification_controller.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';

import 'booking_form_test.dart' show fillBookingForm, tapVisible;
import 'customer_registration_test.dart' show completeRegistration;
import 'home_screen_test.dart' show chooseTab;
import 'map_test_support.dart';
import 'payment_screen_test.dart' show tapResume;
import 'payment_test_support.dart';
import 'vehicle_details_test.dart' show openVehicle;

BookingDraft schedule(
  int start,
  int end, {
  String? requestId,
  int vehicle = 0,
}) => BookingDraft(
  vehicle: sampleVehicles[vehicle],
  pickup: DateTime.utc(2040, 1, start),
  returnAt: DateTime.utc(2040, 1, end),
  requestId: requestId,
);

class PaymentGateRegistry extends LocalReferenceRegistry {
  final entered = Completer<void>(), release = Completer<void>();
  @override
  Future<String> assign(
    ReferenceKind kind,
    String internalId, {
    String? vehicleCategory,
    String? existingReference,
  }) async {
    if (kind == ReferenceKind.payment) {
      if (!entered.isCompleted) entered.complete();
      await release.future;
    }
    return super.assign(
      kind,
      internalId,
      vehicleCategory: vehicleCategory,
      existingReference: existingReference,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late MemoryReceiptFiles files;
  setUp(() async {
    now = DateTime.utc(2039);
    files = MemoryReceiptFiles(await receiptPng());
  });
  BookingStore fresh({
    LocalReferenceRegistry? registry,
    ReceiptFiles? receipts,
  }) => BookingStore(
    clock: () => now,
    persistence: PreferencesBookingPersistence(),
    receiptFiles: receipts ?? files,
    references: registry ?? LocalReferenceRegistry(),
  );

  test('durable profile, private proof, references and notices survive workflow restart', () async {
    final folder = await Directory.systemTemp.createTemp('g_fleet_workflow_');
    addTearDown(() async {
      final prefix =
          '${Directory.systemTemp.absolute.path}${Platform.pathSeparator}g_fleet_workflow_';
      if (!folder.absolute.path.startsWith(prefix)) {
        throw StateError('Invalid integration cleanup target');
      }
      await folder.delete(recursive: true);
    });
    final profiles = LocalCustomerProfileRepository();
    final owner = await profiles.restoreLocalIdentity();
    final profile = await profiles.create(
      owner,
      const CustomerRegistration(
        name: 'Test Customer',
        email: 'customer@example.com',
        phone: '09171234567',
      ),
    );
    var store = fresh(
      receipts: PrivateReceiptFiles(directory: () async => folder),
    );
    store.startVisit(customerId: owner.userId);
    final draft = schedule(10, 12, requestId: 'workflow-original');
    final results = await Future.wait(
      List.generate(4, (_) => store.confirm(draft, visitId: store.visitId)),
    );
    final original = results.first;
    expect(results.map((b) => b.id).toSet(), {'MOCK-000001'});
    expect(original.referenceId, 'SGT-Booking-00005');
    expect(original.expiresAt, DateTime.utc(2039, 1, 1, 1));
    expect(profile.referenceId, 'SGT-Customer-00002');
    expect(profile.userId, isNot(owner.userId));
    final pickerSource = File('${folder.path}/demonstration.png');
    await pickerSource.writeAsBytes(files.bytes);
    await store.selectReceipt(
      original.id,
      XFile(pickerSource.path),
      visitId: store.visitId,
    );
    await pickerSource.delete();
    final notifications = PreferencesNotificationRepository();
    final controller = NotificationController(
      repository: notifications,
      ownerId: owner.userId,
      isOwnerActive: () => true,
      canUseLocal: () => true,
    );
    controller.syncBookings(store.bookings, now);
    controller.markAllRead();
    await notifications.flush();
    controller.dispose();
    store.dispose();
    now = now.add(const Duration(minutes: 17));
    final restoredProfiles = LocalCustomerProfileRepository();
    final restoredOwner = await restoredProfiles.restoreLocalIdentity();
    expect(restoredOwner.userId, owner.userId);
    expect(
      (await restoredProfiles.retrieve(restoredOwner))!.userId,
      profile.userId,
    );
    store = fresh(receipts: PrivateReceiptFiles(directory: () async => folder));
    addTearDown(store.dispose);
    store.startVisit(customerId: restoredOwner.userId);
    await store.refresh();
    expect(store.bookings.single.referenceId, 'SGT-Booking-00005');
    expect(store.bookings.single.remainingAt(now), const Duration(minutes: 43));
    expect(
      await store.receiptPreview(original.id, visitId: store.visitId),
      files.bytes,
    );
    now = original.expiresAt!.subtract(const Duration(microseconds: 1));
    final submitted = await store.submitReceipt(
      original.id,
      visitId: store.visitId,
    );
    expect(submitted.paymentStatus, PaymentStatus.submitted);
    expect(submitted.paymentReferenceId, 'SGT-Payment-00002');
    expect(submitted.bookingState, BookingState.pending);
    now = original.expiresAt!.add(const Duration(days: 1));
    expect(
      (await store.submitReceipt(
        original.id,
        visitId: store.visitId,
      )).paymentReferenceId,
      'SGT-Payment-00002',
    );
    expect(store.bookings.single.blocksAt(now), isTrue);
    final reopenedNotices = PreferencesNotificationRepository();
    final reopened = NotificationController(
      repository: reopenedNotices,
      ownerId: owner.userId,
      isOwnerActive: () => true,
      canUseLocal: () => true,
    );
    addTearDown(reopened.dispose);
    await reopened.load();
    reopened.syncBookings(store.bookings, now);
    reopened.syncBookings(store.bookings, now);
    await reopenedNotices.flush();
    final savedNotices = await reopenedNotices.load(owner.userId);
    expect(savedNotices.map((n) => n.id).toSet(), {
      'booking-MOCK-000001',
      'booking-MOCK-000001-receipt-submitted',
    });
    expect(
      savedNotices.singleWhere((n) => n.id == 'booking-MOCK-000001').read,
      isTrue,
    );
    expect(
      savedNotices.every((n) => n.reference!.recordId == original.id),
      isTrue,
    );
    final sos =
        await LocalEmergencyRepository(references: LocalReferenceRegistry())
            .save(
              EmergencyRequest(
                id: 'LOCAL-SOS-1',
                customerReference: owner.userId,
                bookingReference: original.id,
                category: AssistanceCategory.breakdown,
                createdAt: now,
                state: LocalEmergencyState.draft,
              ),
            );
    expect(sos.referenceId, 'SGT-SOS-00002');
    expect(sos.bookingReference, 'MOCK-000001');
    store.startVisit(customerId: 'customer-b');
    expect(store.findById(original.id), isNull);
    await expectLater(
      store.confirm(schedule(11, 13), visitId: store.visitId),
      throwsStateError,
    );
    final separate = await store.confirm(
      schedule(20, 22),
      visitId: store.visitId,
    );
    expect(separate.id, 'MOCK-000002');
    expect(separate.referenceId, 'SGT-Booking-00006');
  });

  for (final dates in [
    (11, 13, false),
    (12, 14, true),
    (8, 10, true),
    (20, 22, true),
  ]) {
    test(
      'two durable owners: ${dates.$1}-${dates.$2} availability=${dates.$3}',
      () async {
        final first = fresh();
        first.startVisit(customerId: 'a');
        final held = await first.confirm(
          schedule(10, 12),
          visitId: first.visitId,
        );
        first.dispose();
        final second = fresh();
        addTearDown(second.dispose);
        second.startVisit(customerId: 'b');
        await second.refresh();
        expect(second.findById(held.id), isNull);
        if (dates.$3) {
          await second.confirm(
            schedule(dates.$1, dates.$2),
            visitId: second.visitId,
          );
          expect((await PreferencesBookingPersistence().read()), hasLength(2));
        } else {
          await expectLater(
            second.confirm(
              schedule(dates.$1, dates.$2),
              visitId: second.visitId,
            ),
            throwsStateError,
          );
          expect((await PreferencesBookingPersistence().read()), hasLength(1));
        }
      },
    );
  }
  for (final offset in [-1, 0, 1]) {
    test(
      'receipt boundary ${offset}us with durable references and restart',
      () async {
        final store = fresh();
        store.startVisit(customerId: 'a');
        final b = await store.confirm(schedule(10, 12), visitId: store.visitId);
        await store.selectReceipt(
          b.id,
          XFile('demo.png'),
          visitId: store.visitId,
        );
        now = b.expiresAt!.add(Duration(microseconds: offset));
        if (offset < 0) {
          final submitted = await store.submitReceipt(
            b.id,
            visitId: store.visitId,
          );
          expect(submitted.paymentStatus, PaymentStatus.submitted);
          expect(submitted.paymentReferenceId, 'SGT-Payment-00002');
        } else {
          await expectLater(
            store.submitReceipt(b.id, visitId: store.visitId),
            throwsStateError,
          );
          expect(store.findById(b.id)!.paymentReferenceId, isNull);
        }
        store.dispose();
        now = now.add(const Duration(hours: 2));
        final restored = fresh();
        addTearDown(restored.dispose);
        restored.startVisit(customerId: 'a');
        await restored.refresh();
        final saved = restored.bookings.single;
        expect(
          saved.bookingState,
          offset < 0 ? BookingState.pending : BookingState.expired,
        );
        expect(saved.expiresAt!.isAtSameMomentAs(b.expiresAt!), isTrue);
        expect(saved.blocksAt(now), offset < 0);
        expect(
          (await restored.confirm(b.draft, visitId: restored.visitId)).id,
          b.id,
        );
        expect(restored.bookings, hasLength(1));
      },
    );
  }
  test(
    'expiry during payment reference assignment rejects without reviving hold',
    () async {
      final registry = PaymentGateRegistry();
      final store = fresh(registry: registry);
      addTearDown(store.dispose);
      store.startVisit(customerId: 'a');
      final b = await store.confirm(schedule(10, 12), visitId: store.visitId);
      await store.selectReceipt(
        b.id,
        XFile('demo.png'),
        visitId: store.visitId,
      );
      final submission = store.submitReceipt(b.id, visitId: store.visitId);
      final rejected = expectLater(submission, throwsStateError);
      await registry.entered.future;
      now = b.expiresAt!;
      registry.release.complete();
      await rejected;
      expect(store.findById(b.id)!.bookingState, BookingState.expired);
      expect(
        (await PreferencesBookingPersistence().read())
            .single
            .receiptSubmittedAt,
        isNull,
      );
      expect(store.availabilityError(schedule(10, 12)), isNull);
    },
  );
  test(
    'customer switch rejects every receipt operation and late preview result',
    () async {
      final store = fresh();
      addTearDown(store.dispose);
      store.startVisit(customerId: 'a');
      final b = await store.confirm(schedule(10, 12), visitId: store.visitId);
      await store.selectReceipt(
        b.id,
        XFile('demo.png'),
        visitId: store.visitId,
      );
      final readStarted = Completer<void>(), release = Completer<void>();
      files.beforeRead = () async {
        readStarted.complete();
        await release.future;
      };
      final preview = store.receiptPreview(b.id, visitId: store.visitId);
      final rejectedPreview = expectLater(preview, throwsStateError);
      await readStarted.future;
      store.startVisit(customerId: 'b');
      release.complete();
      await rejectedPreview;
      files.beforeRead = null;
      final prefs = await SharedPreferences.getInstance();
      final before = prefs.getString(PreferencesBookingPersistence.key);
      expect(store.findById(b.id), isNull);
      for (final action in <Future<dynamic> Function()>[
        () => store.selectReceipt(
          b.id,
          XFile('other.png'),
          visitId: store.visitId,
        ),
        () => store.removeReceipt(b.id, visitId: store.visitId),
        () => store.submitReceipt(b.id, visitId: store.visitId),
        () => store.receiptPreview(b.id, visitId: store.visitId),
      ]) {
        await expectLater(action(), throwsStateError);
      }
      expect(prefs.getString(PreferencesBookingPersistence.key), before);
      store.startVisit(customerId: 'a');
      expect(
        await store.receiptPreview(b.id, visitId: store.visitId),
        files.bytes,
      );
      await expectLater(
        store.confirm(schedule(20, 22, vehicle: 1), visitId: store.visitId),
        throwsStateError,
      );
    },
  );

  testWidgets(
    'registration, form, background, restart and payment stay one workflow',
    (tester) async {
      now = DateTime.utc(2026);
      var store = fresh();
      Future<void> mount() async {
        await pumpMapWidget(
          tester,
          GFleetApp(
            bookingStore: store,
            authRepository: const UnconfiguredAuthRepository(),
            profileRepository: LocalCustomerProfileRepository(
              references: store.references,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await mount();
      await tapVisible(tester, find.text('Continue'));
      await completeRegistration(tester);
      await openVehicle(tester, 'Toyota Vios');
      expect(find.text('Vehicle reference: SGT-Sedan-00001'), findsOneWidget);
      await tapVisible(tester, find.text('Book This Vehicle'));
      await fillBookingForm(tester);
      await tapVisible(tester, find.text('Continue to Review'));
      await tapVisible(tester, find.text('Confirm Mock Booking'));
      final b = store.bookings.single;
      expect(find.textContaining('01:00:00'), findsOneWidget);
      expect(find.text('Reference: SGT-Booking-00005'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 17));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.textContaining('00:43:00'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      store = fresh();
      await mount();
      expect(find.text('Create your customer profile'), findsNothing);
      await chooseTab(tester, 'Bookings');
      expect(store.bookings.single.id, b.id);
      expect(store.bookings.single.expiresAt, b.expiresAt);
      await tapResume(tester);
      expect(
        tester
            .widget<PaymentInstructionsScreen>(
              find.byType(PaymentInstructionsScreen),
            )
            .bookingId,
        b.id,
      );
      // Replace only native gallery selection; keep the restored app/store alive.
      unawaited(
        Navigator.of(
          tester.element(find.byType(PaymentInstructionsScreen)),
        ).push(
          MaterialPageRoute<void>(
            builder: (_) => PaymentInstructionsScreen(
              bookingId: b.id,
              picker: FixedReceiptPicker(
                XFile.fromData(files.bytes, name: 'demo.png', path: 'demo.png'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Select receipt image'));
      await tapVisible(tester, find.text('Submit proof of payment'));
      expect(store.bookings.single.paymentStatus, PaymentStatus.submitted);
      expect(find.text('Payment reference: SGT-Payment-00002'), findsOneWidget);
      expect(find.textContaining('Payment countdown stopped'), findsOneWidget);
      expect(find.textContaining('01:00:00'), findsNothing);
      now = b.expiresAt!.add(const Duration(days: 1));
      await store.refresh();
      expect(store.bookings.single.blocksAt(now), isTrue);
      expect(find.text('Verify payment'), findsNothing);
      expect(find.text('Approve booking'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    },
  );
}
