import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/core/references/local_reference_registry.dart';
import 'package:g_fleet_mobile/core/references/reference_label.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';
import 'package:g_fleet_mobile/features/profile/supabase_customer_profile_repository.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/booking_scope.dart';
import 'package:g_fleet_mobile/features/bookings/presentation/payment_instructions_screen.dart';
import 'package:g_fleet_mobile/features/bookings/domain/local_booking.dart';
import 'package:g_fleet_mobile/features/emergency/data/emergency_repository.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';

import 'booking_store_test.dart' show exampleDraft;
import 'payment_test_support.dart';
import 'sgt_reference_test.dart' show request;
import 'customer_profile_test_support.dart';
import 'home_screen_test.dart' show chooseTab;
import 'map_test_support.dart';
import 'supabase_customer_profile_repository_test.dart'
    show profileClient, backendOwner, backendProfile, jsonResponse;

const registration = CustomerRegistration(
  name: 'Alex Cruz',
  email: 'alex@example.com',
  phone: '09171234567',
);

class ReferencedProfiles extends CompletedCustomerProfiles {
  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) async =>
      (await super.retrieve(owner))!.withReference('SGT-Customer-00042');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List png;
  setUpAll(() async {
    png = await receiptPng();
  });
  test('profile roundtrip and restart keep UUIDs and reference', () async {
    final repo = LocalCustomerProfileRepository();
    final owner = await repo.restoreLocalIdentity();
    final created = await repo.create(owner, registration);
    expect(created.referenceId, 'SGT-Customer-00002');
    expect(created.userId, isNot(owner.userId));
    final restored = await LocalCustomerProfileRepository().retrieve(owner);
    expect(restored!.toJson(), created.toJson());
    expect(restored.authUserId, owner.userId);
    expect(restored.belongsTo(owner), isTrue);
  });
  test(
    'legacy profile receives a reference without resetting identity or fields',
    () async {
      final repo = LocalCustomerProfileRepository();
      final owner = await repo.restoreLocalIdentity();
      final created = await repo.create(owner, registration);
      final legacy = {...created.toJson()}..remove('reference_id');
      expect(CustomerProfile.fromJson(legacy).referenceId, isNull);
      final prefs = await SharedPreferences.getInstance();
      final key = prefs.getKeys().singleWhere(
        (k) => k.contains('local_customer_profile'),
      );
      await prefs.setString(key, jsonEncode(legacy));
      final restored = await LocalCustomerProfileRepository().retrieve(owner);
      expect(restored!.toJson(), created.toJson());
    },
  );
  for (final supplied in [false, true]) {
    test(
      'backend reference ${supplied ? 'is accepted' : 'stays absent'} without local allocation',
      () async {
        final client = await profileClient(
          (_) async => jsonResponse([
            {
              ...backendProfile(),
              if (supplied) 'reference_id': 'SGT-Customer-00777',
            },
          ]),
        );
        final repo = SupabaseCustomerProfileRepository(client: () => client);
        final profile = await repo.retrieve(backendOwner);
        expect(profile!.referenceId, supplied ? 'SGT-Customer-00777' : null);
        expect(profile.isLocal, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.containsKey(LocalReferenceRegistry.storageKey), isFalse);
      },
    );
  }
  test(
    'booking/payment restart and lifecycle preserve internal associations',
    () async {
      final now = DateTime(2039);
      final files = MemoryReceiptFiles(png);
      final persistence = PreferencesBookingPersistence();
      final store = BookingStore(
        clock: () => now,
        receiptFiles: files,
        persistence: persistence,
        references: LocalReferenceRegistry(),
      );
      addTearDown(store.dispose);
      store.startVisit(customerId: 'owner-uuid');
      final draft = exampleDraft();
      final b = await store.confirm(draft, visitId: store.visitId);
      expect(b.referenceId, 'SGT-Booking-00005');
      expect(b.paymentReferenceId, isNull);
      await store.selectReceipt(
        b.id,
        XFile('image.png'),
        visitId: store.visitId,
      );
      final submitted = await store.submitReceipt(b.id, visitId: store.visitId);
      expect(submitted.paymentReferenceId, 'SGT-Payment-00002');
      expect(
        (await store.submitReceipt(
          b.id,
          visitId: store.visitId,
        )).paymentReferenceId,
        submitted.paymentReferenceId,
      );
      final restored = BookingStore(
        clock: () => now,
        receiptFiles: files,
        persistence: persistence,
        references: LocalReferenceRegistry(),
      );
      addTearDown(restored.dispose);
      restored.startVisit(customerId: 'owner-uuid');
      await restored.refresh();
      final loaded = restored.bookings.single;
      expect(loaded.referenceId, b.referenceId);
      expect(loaded.paymentReferenceId, submitted.paymentReferenceId);
      expect(loaded.id, b.id);
      expect(loaded.customerId, 'owner-uuid');
      expect(loaded.draft.requestId, draft.requestId);
      expect(loaded.expiresAt!.isAtSameMomentAs(b.expiresAt!), isTrue);
      expect(loaded.draft.vehicle.referenceId, 'SGT-Sedan-00001');
      final expired = loaded.transition(
        BookingEvent.paymentVerified,
        loaded.receiptSubmittedAt!,
      );
      expect(expired.referenceId, b.referenceId);
      expect(expired.paymentReferenceId, submitted.paymentReferenceId);
    },
  );
  test(
    'legacy booking/payment missing optional fields is enriched and saved',
    () async {
      final persistence = PreferencesBookingPersistence();
      final draft = exampleDraft();
      final legacy =
          LocalBooking(
            id: 'MOCK-000007',
            customerId: 'owner',
            draft: draft,
            quote: draft.quote,
            createdAt: DateTime(2039),
            expiresAt: DateTime(2039).add(const Duration(hours: 1)),
          ).withReceipt(
            const ReceiptAttachment(
              fileName: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png',
              byteLength: 7,
            ),
            submittedAt: DateTime(2039),
          );
      await persistence.write([legacy]);
      final prefs = await SharedPreferences.getInstance();
      final raw = jsonDecode(
        prefs.getString(PreferencesBookingPersistence.key)!,
      ) as Map;
      final record = (raw['bookings'] as List).single as Map;
      record.remove('referenceId');
      record.remove('paymentReferenceId');
      record.remove('localPrototype');
      await prefs.setString(PreferencesBookingPersistence.key, jsonEncode(raw));
      expect((await persistence.read()).single.referenceId, isNull);
      final store = BookingStore(
        persistence: persistence,
        references: LocalReferenceRegistry(),
        clock: () => DateTime(2039),
      );
      addTearDown(store.dispose);
      store.startVisit(customerId: 'owner');
      await store.refresh();
      final saved = (await persistence.read()).single;
      expect(saved.referenceId, 'SGT-Booking-00005');
      expect(saved.paymentReferenceId, 'SGT-Payment-00002');
      expect(saved.id, legacy.id);
      expect(saved.receipt!.fileName, 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png');
      expect(saved.draft.requestId, draft.requestId);
    },
  );
  test('reused visit-local booking IDs never reuse references', () async {
    Future<LocalBooking> create() async {
      final store = BookingStore(
        references: LocalReferenceRegistry(),
        clock: () => DateTime(2039),
      );
      store.startVisit();
      final b = await store.confirm(exampleDraft(), visitId: store.visitId);
      store.dispose();
      return b;
    }

    final first = await create();
    final next = await create();
    expect(first.id, next.id);
    expect(first.referenceId, isNot(next.referenceId));
  });
  test(
    'SOS retry, model serialization, and new visit keep references distinct',
    () async {
      final repo = LocalEmergencyRepository(
        references: LocalReferenceRegistry(),
      );
      final first = await repo.save(request());
      expect(first.referenceId, 'SGT-SOS-00002');
      expect((await repo.save(request())).referenceId, first.referenceId);
      final decoded = EmergencyRequest.fromJson(first.toJson());
      expect(decoded.id, first.id);
      expect(decoded.customerReference, 'internal-owner');
      expect(decoded.bookingReference, 'MOCK-000001');
      expect(decoded.toLogPayload()['booking_reference'], 'MOCK-000001');
      final nextRepo = LocalEmergencyRepository(
        references: LocalReferenceRegistry(),
      );
      expect((await nextRepo.save(decoded)).referenceId, first.referenceId);
      final laterVisit = LocalEmergencyRepository(
        references: LocalReferenceRegistry(),
      );
      expect((await laterVisit.save(request())).referenceId, 'SGT-SOS-00003');
      final old = request().toJson()
        ..remove('referenceId')
        ..remove('localReferenceKey');
      expect(EmergencyRequest.fromJson(old).referenceId, isNull);
    },
  );
  testWidgets('reference copies the exact display value and handles absence', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReferenceLabel(
            label: 'Booking reference',
            value: 'SGT-Booking-00123',
            local: true,
          ),
        ),
      ),
    );
    expect(find.text('Booking reference: SGT-Booking-00123'), findsOneWidget);
    expect(find.text('Local demonstration reference'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy Booking reference'));
    await tester.pumpAndSettle();
    expect(copied, 'SGT-Booking-00123');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ReferenceLabel(label: 'Customer reference')),
      ),
    );
    expect(find.text('Customer reference: Not assigned'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });
  testWidgets('profile displays SGT reference and hides internal UUID', (
    tester,
  ) async {
    await pumpMapWidget(
      tester,
      GFleetApp(profileRepository: ReferencedProfiles()),
    );
    await enterCustomerHome(tester);
    await chooseTab(tester, 'Profile');
    expect(find.textContaining('SGT-Customer-00042'), findsOneWidget);
    expect(
      find.textContaining('11111111-1111-4111-8111-111111111111'),
      findsNothing,
    );
  });
  testWidgets('submitted payment displays both assigned references', (
    tester,
  ) async {
    final files = MemoryReceiptFiles(png);
    final store = BookingStore(
      clock: () => DateTime(2039),
      receiptFiles: files,
      references: LocalReferenceRegistry(),
    );
    addTearDown(store.dispose);
    store.startVisit(customerId: 'owner');
    final b = await store.confirm(exampleDraft(), visitId: store.visitId);
    await store.selectReceipt(b.id, XFile('image.png'), visitId: store.visitId);
    await store.submitReceipt(b.id, visitId: store.visitId);
    await tester.pumpWidget(
      BookingScope(
        store: store,
        child: MaterialApp(home: PaymentInstructionsScreen(bookingId: b.id)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reference: SGT-Booking-00005'), findsOneWidget);
    expect(find.text('Payment reference: SGT-Payment-00002'), findsOneWidget);
    expect(find.textContaining('MOCK-000001'), findsNothing);
  });
}
