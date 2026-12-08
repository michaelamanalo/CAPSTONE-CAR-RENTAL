import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/core/references/local_reference_registry.dart';
import 'package:g_fleet_mobile/core/references/sgt_reference.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth_scope.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_persistence.dart';
import 'package:g_fleet_mobile/features/bookings/data/booking_store.dart';
import 'package:g_fleet_mobile/features/bookings/domain/booking_draft.dart';
import 'package:g_fleet_mobile/features/home/data/sample_vehicles.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_controller.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';

import 'booking_store_test.dart' show exampleDraft;
import 'customer_logout_test.dart' show LogoutAuth, backendOwner, openLogout;
import 'customer_profile_test_support.dart';
import 'demo_customer_test.dart' show openDemo;
import 'home_screen_test.dart' show chooseTab;
import 'map_test_support.dart';
import 'payment_test_support.dart';

void main() {
  late Uint8List png;
  setUpAll(() async {
    png = await receiptPng();
  });
  for (final backend in [false, true]) {
    testWidgets(
      'logout clears presentation and preserves both owners data backend=$backend',
      (tester) async {
        final references = LocalReferenceRegistry();
        final localProfiles = LocalCustomerProfileRepository(
          references: references,
        );
        final owner = backend
            ? backendOwner
            : await localProfiles.restoreLocalIdentity();
        if (!backend) {
          await localProfiles.create(
            owner,
            const CustomerRegistration(
              name: 'Saved Customer',
              email: 'saved@example.com',
              phone: '09171234567',
            ),
          );
        } else {
          await references.assign(
            ReferenceKind.customer,
            'unrelated-local-profile',
          );
        }
        final files = MemoryReceiptFiles(png);
        final store = BookingStore(
          clock: () => DateTime.utc(2039),
          references: references,
          receiptFiles: files,
          persistence: PreferencesBookingPersistence(),
        );
        store.startVisit(customerId: owner.userId);
        final original = await store.confirm(
          exampleDraft(),
          visitId: store.visitId,
        );
        await store.selectReceipt(
          original.id,
          XFile('demo.png'),
          visitId: store.visitId,
        );
        store.startVisit(customerId: 'other-owner');
        final other = await store.confirm(
          BookingDraft(
            vehicle: sampleVehicles[1],
            pickup: DateTime.utc(2040, 2, 1),
            returnAt: DateTime.utc(2040, 2, 3),
          ),
          visitId: store.visitId,
        );
        await store.selectReceipt(
          other.id,
          XFile('other.png'),
          visitId: store.visitId,
        );
        final repo = LogoutAuth(identity: owner);
        await pumpMapWidget(
          tester,
          GFleetApp(
            bookingStore: store,
            authRepository: backend ? repo : const UnconfiguredAuthRepository(),
            profileRepository: backend
                ? const CompletedCustomerProfiles()
                : localProfiles,
          ),
        );
        await enterCustomerHome(tester);
        await chooseTab(tester, 'Profile');
        final context = tester.element(find.byType(Scaffold).first);
        final auth = CustomerAuthScope.maybeOf(context)!;
        final profile = CustomerProfileScope.maybeOf(context)!;
        final prefs = await SharedPreferences.getInstance();
        final bookingSnapshot = prefs.getString(
          PreferencesBookingPersistence.key,
        );
        final ledgerSnapshot = prefs.getString(
          LocalReferenceRegistry.storageKey,
        );
        final receiptSnapshot = Map<String, Uint8List>.from(files.files);
        await openLogout(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
        await tester.pumpAndSettle();
        expect(find.text('Welcome to G-FLEET'), findsOneWidget);
        expect(find.text('Customer Profile'), findsNothing);
        expect(find.text('Saved Customer'), findsNothing);
        expect(find.text('Test Customer'), findsNothing);
        expect(profile.owner, isNull);
        expect(profile.profile, isNull);
        expect(store.bookings, isEmpty);
        expect(store.findById(original.id), isNull);
        expect(
          prefs.getString(PreferencesBookingPersistence.key),
          bookingSnapshot,
        );
        expect(
          prefs.getString(LocalReferenceRegistry.storageKey),
          ledgerSnapshot,
        );
        expect(files.files, receiptSnapshot);
        final saved = await PreferencesBookingPersistence().read();
        expect(saved.map((b) => b.customerId).toSet(), {
          owner.userId,
          'other-owner',
        });
        expect(saved.every((b) => b.receipt != null), isTrue);
        expect(
          await references.assign(ReferenceKind.customer, 'after-logout'),
          'SGT-Customer-00003',
        );
        if (backend) {
          expect(repo.logoutCalls, 1);
          await auth.start();
          await tester.pumpAndSettle();
          expect(auth.status, CustomerAuthStatus.recoveryRequired);
          expect(repo.establishCalls, 0);
        } else {
          expect((await localProfiles.retrieve(owner))!.name, 'Saved Customer');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        if (!backend) await repo.dispose();
      },
    );
  }
  testWidgets(
    'ordinary mocked backend restart restores identity and provider invalidation stays active',
    (tester) async {
      var repo = LogoutAuth(identity: backendOwner);
      Future<void> mount() async {
        await pumpMapWidget(
          tester,
          GFleetApp(
            authRepository: repo,
            profileRepository: const CompletedCustomerProfiles(),
          ),
        );
        await enterCustomerHome(tester);
      }

      await mount();
      expect(repo.restoreCalls, 1);
      expect(repo.establishCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      repo = LogoutAuth(identity: backendOwner);
      await mount();
      expect(find.text('Vehicle service unavailable'), findsOneWidget);
      final auth = CustomerAuthScope.maybeOf(
        tester.element(find.byType(Scaffold).first),
      )!;
      expect(auth.verifiedUserId, backendOwner.userId);
      expect(repo.restoreCalls, 1);
      expect(repo.establishCalls, 0);
      repo.emit(null);
      await tester.pumpAndSettle();
      expect(find.text('Find your next ride'), findsNothing);
      expect(auth.identity, isNull);
      expect(auth.status, CustomerAuthStatus.recoveryRequired);
      expect(repo.logoutCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('demo retains Exit Demo and never offers customer logout', (
    tester,
  ) async {
    await openDemo(tester);
    await chooseTab(tester, 'Profile');
    expect(find.text('Exit Demo'), findsOneWidget);
    expect(find.text('Log out'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
