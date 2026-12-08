import 'package:flutter/material.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/core/references/local_reference_registry.dart';
import 'package:g_fleet_mobile/core/references/sgt_reference.dart';
import 'package:g_fleet_mobile/core/data/customer_data_source.dart';
import 'package:g_fleet_mobile/core/development/development_fixtures.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/demo/demo_customer_session.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/app/router/app_router.dart';

import 'home_screen_test.dart' show chooseTab;
import 'payment_test_support.dart';

import 'booking_store_test.dart' show exampleDraft;
import 'customer_profile_test_support.dart';
import 'map_test_support.dart';

class ObservedPersistence implements BookingPersistence {
  final delegate = PreferencesBookingPersistence();
  int reads = 0, writes = 0;
  Completer<void>? readGate, writeGate;
  final reading = Completer<void>(), writing = Completer<void>();
  @override
  Future<List<LocalBooking>> read() async {
    reads++;
    if (!reading.isCompleted) reading.complete();
    await readGate?.future;
    return delegate.read();
  }

  @override
  Future<void> write(List<LocalBooking> records) async {
    writes++;
    if (!writing.isCompleted) writing.complete();
    await writeGate?.future;
    return delegate.write(records);
  }
}

class ObservedReferences extends LocalReferenceRegistry {
  int calls = 0;
  @override
  Future<String> assign(
    ReferenceKind kind,
    String internalId, {
    String? vehicleCategory,
    String? existingReference,
  }) {
    calls++;
    return super.assign(
      kind,
      internalId,
      vehicleCategory: vehicleCategory,
      existingReference: existingReference,
    );
  }
}

class ObservedReceipts extends MemoryReceiptFiles {
  ObservedReceipts(super.bytes);
  int reads = 0, deletes = 0;
  @override
  Future<Uint8List> read(ReceiptAttachment receipt) {
    reads++;
    return super.read(receipt);
  }

  @override
  Future<void> delete(ReceiptAttachment receipt) {
    deletes++;
    return super.delete(receipt);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List png;
  setUpAll(() async {
    png = await receiptPng();
  });
  test(
    'backend methods do not read expire write copy or allocate local data',
    () async {
      var now = DateTime.utc(2039);
      final disk = ObservedPersistence();
      final refs = ObservedReferences();
      final files = ObservedReceipts(png);
      final store = BookingStore(
        clock: () => now,
        persistence: disk,
        references: refs,
        receiptFiles: files,
      );
      addTearDown(store.dispose);
      store.startVisit(customerId: 'local-a');
      final b = await store.confirm(exampleDraft(), visitId: store.visitId);
      await store.selectReceipt(
        b.id,
        XFile('demo.png'),
        visitId: store.visitId,
      );
      final prefs = await SharedPreferences.getInstance();
      final snapshot = prefs.getString(PreferencesBookingPersistence.key);
      final ledger = prefs.getString(LocalReferenceRegistry.storageKey);
      final counts = (
        disk.reads,
        disk.writes,
        refs.calls,
        files.imports,
        files.reads,
        files.deletes,
      );
      now = now.add(const Duration(hours: 2));
      store.startVisit(
        customerId: 'local-a',
        sourceMode: CustomerDataSource.backend,
        developmentAllowed: () => true,
      );
      await store.refresh();
      expect(store.bookings, isEmpty);
      expect(store.findById(b.id), isNull);
      expect(
        store.availabilityError(exampleDraft()),
        backendBookingUnavailable,
      );
      for (final action in <Future<dynamic> Function()>[
        () => store.confirm(exampleDraft(), visitId: store.visitId),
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
      expect(
        () => store.installDevelopmentBookings(
          DevelopmentFixtures.bookings(now),
          visitId: store.visitId,
        ),
        throwsStateError,
      );
      expect((
        disk.reads,
        disk.writes,
        refs.calls,
        files.imports,
        files.reads,
        files.deletes,
      ), counts);
      expect(prefs.getString(PreferencesBookingPersistence.key), snapshot);
      expect(prefs.getString(LocalReferenceRegistry.storageKey), ledger);
      store.startVisit(
        customerId: 'local-a',
        sourceMode: CustomerDataSource.localPrototype,
      );
      await store.refresh();
      expect(store.bookings.single.id, b.id);
      expect(store.bookings.single.bookingState, BookingState.expired);
      expect(
        store.bookings.single.receipt!.fileName,
        b.receipt?.fileName ?? files.files.keys.single,
      );
    },
  );
  test('demo records cannot read or lock ordinary saved history even with reused draft', () async {
    final disk = ObservedPersistence();
    final files = ObservedReceipts(png);
    final store = BookingStore(
      clock: () => DateTime.utc(2039),
      persistence: disk,
      references: LocalReferenceRegistry(),
      receiptFiles: files,
    );
    addTearDown(store.dispose);
    store.startVisit(customerId: 'owner');
    final draft = exampleDraft();
    final local = await store.confirm(draft, visitId: store.visitId);
    final prefs = await SharedPreferences.getInstance();
    final snapshot = prefs.getString(PreferencesBookingPersistence.key);
    final counts = (disk.reads, disk.writes);
    store.startVisit(
      sourceMode: CustomerDataSource.developmentDemo,
      developmentAllowed: () => true,
    );
    await store.refresh();
    expect(store.bookings, isEmpty);
    expect(store.availabilityError(draft), isNull);
    final demo = await store.confirm(draft, visitId: store.visitId);
    expect(demo.referenceId, isNot(local.referenceId));
    await store.selectReceipt(
      demo.id,
      XFile('demo.png'),
      visitId: store.visitId,
    );
    final submitted = await store.submitReceipt(
      demo.id,
      visitId: store.visitId,
    );
    expect(submitted.state, ReservationState.awaitingVerification);
    expect(submitted.paymentReferenceId, isNotNull);
    expect(await store.receiptPreview(demo.id, visitId: store.visitId), png);
    store.installDevelopmentBookings(
      DevelopmentFixtures.bookings(DateTime.utc(2039)),
      visitId: store.visitId,
    );
    store.clearDevelopmentBookings(visitId: store.visitId);
    expect((disk.reads, disk.writes), counts);
    expect(prefs.getString(PreferencesBookingPersistence.key), snapshot);
    store.startVisit(
      customerId: 'owner',
      sourceMode: CustomerDataSource.localPrototype,
    );
    expect(store.bookings.single.referenceId, local.referenceId);
    expect(store.bookings.single.receipt, isNull);
  });
  test('stale restoration cannot assign refs or publish records into backend visit', () async {
    final disk = ObservedPersistence()..readGate = Completer<void>();
    final refs = ObservedReferences();
    final store = BookingStore(
      clock: () => DateTime.utc(2039),
      persistence: disk,
      references: refs,
    );
    addTearDown(store.dispose);
    store.startVisit(customerId: 'local');
    final pending = store.confirm(exampleDraft(), visitId: store.visitId);
    final rejected = expectLater(pending, throwsStateError);
    await disk.reading.future;
    store.startVisit(
      customerId: 'backend',
      sourceMode: CustomerDataSource.backend,
    );
    disk.readGate!.complete();
    await rejected;
    expect(store.bookings, isEmpty);
    expect(refs.calls, 0);
    expect(disk.writes, 0);
  });
  for (final returnToLocal in [false, true]) {
    test(
      'already-started local save stays local and rejects stale result (return $returnToLocal)',
      () async {
        final disk = ObservedPersistence()..writeGate = Completer<void>();
        final store = BookingStore(
          clock: () => DateTime.utc(2039),
          persistence: disk,
        );
        addTearDown(store.dispose);
        store.startVisit(customerId: 'local');
        final pending = store.confirm(exampleDraft(), visitId: store.visitId);
        final rejected = expectLater(pending, throwsStateError);
        await disk.writing.future;
        store.startVisit(
          customerId: 'backend',
          sourceMode: CustomerDataSource.backend,
        );
        if (returnToLocal) {
          store.startVisit(
            customerId: 'local',
            sourceMode: CustomerDataSource.localPrototype,
          );
        }
        disk.writeGate!.complete();
        await rejected;
        if (returnToLocal) {
          expect(store.bookings.single.customerId, 'local');
        } else {
          expect(store.bookings, isEmpty);
        }
        expect((await disk.delegate.read()).single.customerId, 'local');
        store.startVisit(
          customerId: 'local',
          sourceMode: CustomerDataSource.localPrototype,
        );
        await store.refresh();
        expect(store.bookings.single.id, 'MOCK-000001');
      },
    );
  }
  test(
    'source switch during image selection rejects and retains existing receipt',
    () async {
      final files = ObservedReceipts(png);
      final store = BookingStore(
        clock: () => DateTime.utc(2039),
        persistence: PreferencesBookingPersistence(),
        receiptFiles: files,
      );
      addTearDown(store.dispose);
      store.startVisit(customerId: 'same');
      final b = await store.confirm(exampleDraft(), visitId: store.visitId);
      await store.selectReceipt(
        b.id,
        XFile('first.png'),
        visitId: store.visitId,
      );
      final oldName = store.findById(b.id)!.receipt!.fileName;
      final entered = Completer<void>(), release = Completer<void>();
      files.beforeImport = () async {
        entered.complete();
        await release.future;
      };
      final pending = store.selectReceipt(
        b.id,
        XFile('second.png'),
        visitId: store.visitId,
      );
      final rejected = expectLater(pending, throwsStateError);
      await entered.future;
      store.startVisit(
        customerId: 'same',
        sourceMode: CustomerDataSource.backend,
      );
      release.complete();
      await rejected;
      expect(files.files.keys, [oldName]);
      expect(
        (await PreferencesBookingPersistence().read()).single.receipt!.fileName,
        oldName,
      );
      expect(store.bookings, isEmpty);
    },
  );
  testWidgets('same local auth notification preserves isolated demo visit', (
    tester,
  ) async {
    const owner = CustomerIdentity('local-owner', isBackend: false);
    final repo = MockCustomerAuthRepository(identity: owner);
    final store = BookingStore(clock: () => DateTime.utc(2039));
    store.startVisit(customerId: owner.userId);
    await store.confirm(exampleDraft(), visitId: store.visitId);
    await pumpMapWidget(
      tester,
      GFleetApp(
        bookingStore: store,
        profileRepository: const CompletedCustomerProfiles(),
        authRepository: repo,
      ),
    );
    await enterCustomerHome(tester);
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .pushNamed(AppRouter.home, arguments: DemoCustomerSession.start());
    await tester.pumpAndSettle();
    final visit = store.visitId;
    expect(store.sourceMode, CustomerDataSource.developmentDemo);
    expect(store.availabilityError(exampleDraft()), isNull);
    repo.emit(owner);
    await tester.pumpAndSettle();
    expect(store.sourceMode, CustomerDataSource.developmentDemo);
    expect(store.isActiveVisit(visit), isTrue);
    expect(store.bookings, isEmpty);
    expect(store.availabilityError(exampleDraft()), isNull);
    repo.emitNetworkFailure();
    await tester.pumpAndSettle();
    expect(store.sourceMode, CustomerDataSource.developmentDemo);
    expect(store.isActiveVisit(visit), isTrue);
    expect(store.availabilityError(exampleDraft()), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'backend identity cannot retrieve same-ID local reservations or create mocks',
    (tester) async {
      final store = BookingStore(
        clock: () => DateTime.utc(2039),
        persistence: PreferencesBookingPersistence(),
        references: LocalReferenceRegistry(),
      );
      store.startVisit(customerId: 'same-owner-id');
      final saved = await store.confirm(exampleDraft(), visitId: store.visitId);
      await pumpMapWidget(
        tester,
        GFleetApp(
          bookingStore: store,
          profileRepository: const CompletedCustomerProfiles(),
          authRepository: MockCustomerAuthRepository(
            identity: const CustomerIdentity('same-owner-id', isBackend: true),
          ),
        ),
      );
      await enterCustomerHome(tester);
      expect(store.bookings, isEmpty);
      expect(store.findById(saved.id), isNull);
      await expectLater(
        store.confirm(exampleDraft(), visitId: store.visitId),
        throwsStateError,
      );
      expect(
        store.availabilityError(exampleDraft()),
        contains('not connected'),
      );
      expect(
        find.textContaining('Vehicle catalogue is not connected'),
        findsOneWidget,
      );
      expect(find.text(saved.displayReference), findsNothing);
      await chooseTab(tester, 'Bookings');
      expect(find.text('Bookings unavailable'), findsOneWidget);
      for (final route in [
        AppRouter.vehicleDetails,
        AppRouter.bookingForm,
        AppRouter.bookingReview,
        AppRouter.bookingDetails,
        AppRouter.paymentInstructions,
      ]) {
        final context = tester.element(find.byType(Scaffold).first);
        Navigator.of(context).pushNamed(route);
        await tester.pumpAndSettle();
        expect(find.text('Booking service unavailable'), findsOneWidget);
        expect(find.text(saved.displayReference), findsNothing);
        Navigator.of(tester.element(find.byType(Scaffold).first)).pop();
        await tester.pumpAndSettle();
      }
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .pushNamed(AppRouter.home, arguments: DemoCustomerSession.start());
      await tester.pumpAndSettle();
      expect(store.sourceMode, CustomerDataSource.backend);
      expect(find.text('Vehicle service unavailable'), findsOneWidget);
      expect(find.text('DEMO'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
