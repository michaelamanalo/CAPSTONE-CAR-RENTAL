import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/app/app.dart';
import 'package:g_fleet_mobile/features/auth/data/supabase_customer_auth_repository.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'booking_form_test.dart' show tapVisible;
import 'customer_registration_test.dart' show completeRegistration;
import 'map_test_support.dart';
import 'supabase_customer_profile_repository_test.dart'
    show profileClient, jsonResponse, backendProfile;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'restored SDK customer enters Home using default backend repository without signup',
    (tester) async {
      var reads = 0;
      final client = await profileClient((request) async {
        expect(request.url.path, '/rest/v1/USERS');
        reads++;
        return jsonResponse([backendProfile()]);
      }, disposeClient: false);
      await pumpMapWidget(
        tester,
        GFleetApp(
          authRepository: SupabaseCustomerAuthRepository.withClient(
            client,
            captchaTokenSupplier: _TestCaptchaSupplier(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Find your next ride'), findsOneWidget);
      expect(find.text('Create your customer profile'), findsNothing);
      expect(reads, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'missing SDK profile registers through default backend repository and enters Home',
    (tester) async {
      var creates = 0;
      final client = await profileClient((request) async {
        if (request.method == 'GET') return jsonResponse([]);
        creates++;
        return jsonResponse([backendProfile()]);
      }, disposeClient: false);
      await pumpMapWidget(
        tester,
        GFleetApp(
          authRepository: SupabaseCustomerAuthRepository.withClient(
            client,
            captchaTokenSupplier: _TestCaptchaSupplier(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Create your customer profile'), findsOneWidget);
      expect(find.text('Find your next ride'), findsNothing);
      await completeRegistration(tester);
      expect(creates, 1);
      expect(find.text('Find your next ride'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'backend failure never uploads existing preview profile or falls back to it',
    (tester) async {
      // Establish a real local prototype registration first.
      await pumpMapWidget(tester, const GFleetApp());
      await tapVisible(tester, find.text('Continue'));
      await completeRegistration(tester);
      expect(find.text('Find your next ride'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      var posts = 0;
      final client = await profileClient((request) async {
        if (request.method == 'GET') return jsonResponse([]);
        posts++;
        return jsonResponse({
          'code': 'PGRST202',
          'message': 'private diagnostic',
        }, 404);
      }, disposeClient: false);
      await pumpMapWidget(
        tester,
        GFleetApp(
          authRepository: SupabaseCustomerAuthRepository.withClient(
            client,
            captchaTokenSupplier: _TestCaptchaSupplier(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(posts, 0);
      expect(find.text('Create your customer profile'), findsOneWidget);
      expect(find.text('Maria Santos'), findsNothing);
      expect(find.text('Find your next ride'), findsNothing);
      await completeRegistration(tester);
      expect(posts, 1);
      expect(find.textContaining('could not save'), findsOneWidget);
      expect(find.textContaining('private diagnostic'), findsNothing);
      expect(find.text('Find your next ride'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

class _TestCaptchaSupplier implements CaptchaTokenSupplier {
  @override
  Future<String?> requestToken() async => 'local-test-token';
}
