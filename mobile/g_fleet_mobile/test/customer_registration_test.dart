import 'dart:async';

import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/auth/data/mock_customer_auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/app/router/app_router.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_ui_test.dart' show field;
import 'booking_form_test.dart' show tapVisible;
import 'map_test_support.dart';

Future<void> completeRegistration(WidgetTester tester) async {
  await tester.enterText(field('Full name'), '  Maria Santos  ');
  await tester.enterText(field('Email address'), ' maria@example.com ');
  await tester.enterText(field('Phone number'), '0917 123-4567');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Continue'));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'local registration completes once, displays contacts, restores across app restarts',
    (tester) async {
      await pumpMapWidget(
        tester,
        GFleetApp(profileRepository: LocalCustomerProfileRepository()),
      );
      await tapVisible(tester, find.text('Continue'));
      expect(find.text('Create your customer profile'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(3));
      expect(field('Password'), findsNothing);
      await completeRegistration(tester);
      expect(find.text('Find your next ride'), findsOneWidget);
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Maria Santos'), findsOneWidget);
      expect(find.text('maria@example.com'), findsOneWidget);
      expect(find.text('+639171234567'), findsOneWidget);
      expect(find.textContaining('Customer reference:'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pumpMapWidget(
        tester,
        GFleetApp(profileRepository: LocalCustomerProfileRepository()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Find your next ride'), findsOneWidget);
      expect(find.text('Create your customer profile'), findsNothing);
    },
  );

  testWidgets(
    'Back and alternate routes cannot bypass unfinished registration',
    (tester) async {
      await pumpMapWidget(
        tester,
        GFleetApp(profileRepository: LocalCustomerProfileRepository()),
      );
      await tapVisible(tester, find.text('Continue'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Find your next ride'), findsNothing);
      for (final route in [
        AppRouter.home,
        AppRouter.vehicleDetails,
        AppRouter.bookingForm,
        AppRouter.chat,
        AppRouter.emergency,
        AppRouter.navigation,
      ]) {
        final context = tester.element(find.byType(Scaffold).first);
        Navigator.of(context).pushNamed(route);
        await tester.pumpAndSettle();
        expect(find.text('Create your customer profile'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        Navigator.of(tester.element(find.byType(Scaffold).first)).pop();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'validation rejects malformed contacts without discarding values',
    (tester) async {
      await pumpMapWidget(
        tester,
        GFleetApp(profileRepository: LocalCustomerProfileRepository()),
      );
      await tapVisible(tester, find.text('Continue'));
      await tester.enterText(field('Full name'), '  Customer  ');
      await tester.enterText(field('Email address'), 'customer@');
      await tester.enterText(field('Phone number'), '08171234567');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Continue'));
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(
        find.text('Enter a valid Philippine mobile number.'),
        findsOneWidget,
      );
      expect(find.text('customer@'), findsOneWidget);
      expect(find.text('08171234567'), findsOneWidget);
    },
  );

  testWidgets('failed save and profile retry preserve all entered values', (
    tester,
  ) async {
    final repository = RetryProfiles();
    await pumpMapWidget(tester, GFleetApp(profileRepository: repository));
    await tapVisible(tester, find.text('Continue'));
    await completeRegistration(tester);
    expect(find.textContaining('could not save'), findsOneWidget);
    repository.pendingRead = Completer<CustomerProfile?>();
    await tester.ensureVisible(find.text('Retry customer profile'));
    await tester.tap(find.text('Retry customer profile'));
    await tester.pump();
    expect(find.text('  Maria Santos  '), findsOneWidget);
    repository.pendingRead!.complete(null);
    await tester.pumpAndSettle();
    expect(find.text(' maria@example.com '), findsOneWidget);
    expect(find.text('0917 123-4567'), findsOneWidget);
    repository.pendingRead = null;
    repository.failSave = false;
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Continue'));
    expect(find.text('Find your next ride'), findsOneWidget);
  });
  for (final brightness in Brightness.values) {
    testWidgets('registration fits 320px 2x keyboard ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpMapWidget(
        tester,
        GFleetApp(profileRepository: LocalCustomerProfileRepository()),
      );
      await tapVisible(tester, find.text('Continue'));
      await tester.showKeyboard(field('Email address'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Continue'));
      expect(find.text('Enter your full name.'), findsOneWidget);
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(
        find.text('Enter a valid Philippine mobile number.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'backend entry is automatic and same-owner failure preserves a private draft',
    (tester) async {
      final auth = MockCustomerAuthRepository(
        identity: const CustomerIdentity('backend-a', isBackend: true),
      );
      final profiles = MissingProfiles();
      await pumpMapWidget(
        tester,
        GFleetApp(authRepository: auth, profileRepository: profiles),
      );
      await tester.pumpAndSettle();
      expect(find.text('Create your customer profile'), findsOneWidget);
      await tester.enterText(field('Full name'), 'Private draft A');
      await tester.enterText(field('Email address'), 'a@example.invalid');
      auth.emitNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.text('Customer access required'), findsOneWidget);
      expect(find.text('Private draft A'), findsNothing);
      auth.emit(const CustomerIdentity('backend-a', isBackend: true));
      await tester.pumpAndSettle();
      expect(find.text('Private draft A'), findsOneWidget);
      expect(find.text('a@example.invalid'), findsOneWidget);
      auth.emit(const CustomerIdentity('backend-b', isBackend: true));
      await tester.pumpAndSettle();
      expect(find.text('Private draft A'), findsNothing);
      expect(find.text('a@example.invalid'), findsNothing);
      expect(find.text('Create your customer profile'), findsOneWidget);
      expect(auth.establishCalls, 0);
    },
  );

  testWidgets('default backend profile path never unlocks a local fallback', (
    tester,
  ) async {
    final auth = MockCustomerAuthRepository(
      identity: const CustomerIdentity('backend-a', isBackend: true),
    );
    await pumpMapWidget(
      tester,
      GFleetApp(
        authRepository: auth,
        profileRepository: LocalCustomerProfileRepository(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Customer profile is unavailable'),
      findsOneWidget,
    );
    expect(find.text('Find your next ride'), findsNothing);
    await completeRegistration(tester);
    expect(find.textContaining('could not save'), findsOneWidget);
    expect(find.text('Find your next ride'), findsNothing);
    expect(auth.establishCalls, 0);
  });

  testWidgets('queued submissions create one profile and one Home', (
    tester,
  ) async {
    final profiles = MissingProfiles();
    await pumpMapWidget(tester, GFleetApp(profileRepository: profiles));
    await tapVisible(tester, find.text('Continue'));
    await tester.enterText(field('Full name'), 'Customer');
    await tester.enterText(field('Email address'), 'customer@example.invalid');
    await tester.enterText(field('Phone number'), '09171234567');
    final button = find.widgetWithText(FilledButton, 'Continue');
    await tester.ensureVisible(button);
    final submit = tester.widget<FilledButton>(button).onPressed!;
    submit();
    submit();
    await tester.pump();
    expect(profiles.creates, 1);
    profiles.save.complete(profiles.saved!);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Welcome to G-FLEET'), findsOneWidget);
  });

  testWidgets('a bare demo display flag cannot bypass registration', (
    tester,
  ) async {
    await pumpMapWidget(
      tester,
      GFleetApp(profileRepository: LocalCustomerProfileRepository()),
    );
    final context = tester.element(find.byType(Scaffold));
    Navigator.of(context).pushNamed(
      AppRouter.bookingDetails,
      arguments: (bookingId: 'MOCK-000001', isDemo: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create your customer profile'), findsOneWidget);
    expect(find.text('DEMO'), findsNothing);
    expect(find.text('Booking Unavailable'), findsNothing);
  });
}

class RetryProfiles implements CustomerProfileRepository {
  final local = LocalCustomerProfileRepository();
  bool failSave = true;
  Completer<CustomerProfile?>? pendingRead;
  @override
  Future<CustomerIdentity> restoreLocalIdentity() =>
      local.restoreLocalIdentity();
  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) =>
      pendingRead?.future ?? local.retrieve(owner);
  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration details,
  ) {
    if (failSave) return Future.error(const CustomerProfileUnavailable());
    return local.create(owner, details);
  }
}

class MissingProfiles implements CustomerProfileRepository {
  final save = Completer<CustomerProfile>();
  CustomerProfile? saved;
  int creates = 0;
  @override
  Future<CustomerIdentity> restoreLocalIdentity() async =>
      const CustomerIdentity('test-local', isBackend: false);
  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) async => null;
  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) {
    creates++;
    saved = CustomerProfile(
      userId: '22222222-2222-4222-8222-222222222222',
      authUserId: owner.userId,
      name: registration.name,
      email: registration.email,
      phoneNumber: registration.phone,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      isActive: true,
      isLocal: !owner.isBackend,
    );
    return save.future;
  }
}
