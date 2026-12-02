import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';
import 'package:g_fleet_mobile/features/profile/supabase_customer_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_ui_test.dart' show field;
import 'booking_form_test.dart' show tapVisible;
import 'map_test_support.dart';
import 'supabase_customer_profile_repository_test.dart'
    show backendOwner, backendProfile, jsonResponse, profileClient;

String repeated(String value, int count) => List.filled(count, value).join();
String limitEmail(int length) => '${repeated('a', length - 12)}@example.com';
CustomerRegistration details({String? name, String? email, String? phone}) =>
    CustomerRegistration(
      name: name ?? 'Maria Santos',
      email: email ?? 'maria@example.com',
      phone: phone ?? '0917 123-4567',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final count in [1, 150, 151]) {
    test(
      'name accepts exactly 1 through 150 trimmed Unicode code points: $count',
      () {
        final input = details(name: '  ${repeated('😀', count)}  ');
        expect(input.valid, count <= 150);
        if (count <= 150) {
          expect(input.normalized.name, repeated('😀', count));
        } else {
          expect(() => input.normalized, throwsFormatException);
        }
      },
    );
  }
  test('empty trimmed name remains invalid', () {
    expect(details(name: '   ').valid, isFalse);
  });
  for (final count in [254, 255]) {
    test('email length limit applies after trimming: $count', () {
      final input = details(email: '  ${limitEmail(count)}  ');
      expect(input.valid, count == 254);
      if (count == 254) {
        expect(input.normalized.email, limitEmail(254));
      } else {
        expect(() => input.normalized, throwsFormatException);
      }
    });
  }
  test(
    'email length counts Unicode code points and preserves basic format checks',
    () {
      final email = '${repeated('😀', 242)}@example.com';
      expect(details(email: ' $email ').normalized.email, email);
      expect(
        details(email: '${repeated('😀', 243)}@example.com').valid,
        isFalse,
      );
      for (final email in ['', 'customer@', 'a b@example.com']) {
        expect(details(email: email).valid, isFalse);
      }
    },
  );
  test('PH mobile normalization returns exactly 13 canonical characters', () {
    for (final phone in [
      '0917 123-4567',
      ' +63 917-123-4567 ',
      '+639171234567',
    ]) {
      expect(details(phone: phone).normalized.phone, '+639171234567');
      expect(details(phone: phone).normalized.phone.length, 13);
    }
    for (final phone in [
      '+63917123456',
      '+6391712345678',
      '091712345678',
      '+638171234567',
    ]) {
      expect(details(phone: phone).valid, isFalse);
    }
  });

  testWidgets(
    'registration rejects oversized name and email before saving and retains input',
    (tester) async {
      await pumpMapWidget(tester, const GFleetApp());
      await tapVisible(tester, find.text('Continue'));
      final name = repeated('😀', 151);
      final email = limitEmail(255);
      await tester.enterText(field('Full name'), ' $name ');
      await tester.enterText(field('Email address'), ' $email ');
      await tester.enterText(field('Phone number'), '0917 123-4567');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Continue'));
      expect(find.text('Use 150 characters or fewer.'), findsOneWidget);
      expect(find.text('Use 254 characters or fewer.'), findsOneWidget);
      expect(find.text('Find your next ride'), findsNothing);
      expect(
        tester.widget<TextFormField>(field('Full name')).controller!.text,
        ' $name ',
      );
      expect(
        tester.widget<TextFormField>(field('Email address')).controller!.text,
        ' $email ',
      );
    },
  );

  testWidgets(
    'registration accepts boundary Unicode name and email after trimming',
    (tester) async {
      await pumpMapWidget(tester, const GFleetApp());
      await tapVisible(tester, find.text('Continue'));
      await tester.enterText(field('Full name'), ' ${repeated('😀', 150)} ');
      await tester.enterText(field('Email address'), ' ${limitEmail(254)} ');
      await tester.enterText(field('Phone number'), ' +63 917-123-4567 ');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Continue'));
      expect(find.text('Find your next ride'), findsOneWidget);
    },
  );

  test('SDK registration sends accepted boundaries trimmed and canonical without extra fields', () async {
    final name = repeated('😀', 150);
    final email = limitEmail(254);
    final client = await profileClient((request) async {
      expect(jsonDecode(request.body), {
        'p_name': name,
        'p_email': email,
        'p_phone_number': '+639171234567',
      });
      return jsonResponse([
        backendProfile()..addAll({'name': name, 'email': email}),
      ]);
    });
    final repository = SupabaseCustomerProfileRepository(client: () => client);
    final saved = await repository.create(
      backendOwner,
      details(name: ' $name ', email: ' $email '),
    );
    expect(saved.name, name);
    expect(saved.email, email);
    expect(saved.phoneNumber, '+639171234567');
  });

  for (final overlongName in [true, false]) {
    test(
      'SDK rejects overlong ${overlongName ? 'name' : 'email'} before RPC',
      () async {
        var requests = 0;
        final client = await profileClient((_) async {
          requests++;
          return jsonResponse([backendProfile()]);
        });
        final repository = SupabaseCustomerProfileRepository(
          client: () => client,
        );
        await expectLater(
          repository.create(
            backendOwner,
            details(
              name: overlongName ? repeated('😀', 151) : null,
              email: overlongName ? null : limitEmail(255),
            ),
          ),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        expect(requests, 0);
      },
    );
    test(
      'SDK rejects returned overlong ${overlongName ? 'name' : 'email'} on read and create',
      () async {
        final row = backendProfile()
          ..[overlongName ? 'name' : 'email'] = overlongName
              ? repeated('😀', 151)
              : limitEmail(255);
        final client = await profileClient((_) async => jsonResponse([row]));
        final repository = SupabaseCustomerProfileRepository(
          client: () => client,
        );
        await expectLater(
          repository.retrieve(backendOwner),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
        await expectLater(
          repository.create(backendOwner, details()),
          throwsA(isA<CustomerProfileUnavailable>()),
        );
      },
    );
  }
}
