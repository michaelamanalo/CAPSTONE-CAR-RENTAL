import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/auth/customer_auth.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_repository.dart';
import 'package:g_fleet_mobile/features/profile/customer_profile_controller.dart';

/// Explicit completed-profile fixture for unrelated feature regression tests.
class CompletedCustomerProfiles implements CustomerProfileRepository {
  const CompletedCustomerProfiles();
  @override
  Future<CustomerIdentity> restoreLocalIdentity() async =>
      const CustomerIdentity('test-local-owner', isBackend: false);
  @override
  Future<CustomerProfile?> retrieve(CustomerIdentity owner) async =>
      CustomerProfile(
        userId: '11111111-1111-4111-8111-111111111111',
        authUserId: owner.userId,
        name: 'Test Customer',
        email: 'customer@example.com',
        phoneNumber: '+639171234567',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isActive: true,
        isLocal: !owner.isBackend,
      );
  @override
  Future<CustomerProfile> create(
    CustomerIdentity owner,
    CustomerRegistration registration,
  ) async => (await retrieve(owner))!;
}

Future<void> enterCustomerHome(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final button = find.widgetWithText(FilledButton, 'Continue');
  if (button.evaluate().isNotEmpty) {
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }
}

Future<Widget> withCompletedCustomerProfile(
  WidgetTester tester,
  Widget child,
) async {
  final controller = CustomerProfileController(
    const CompletedCustomerProfiles(),
  )..accessAllowed = true;
  await controller.setOwner(await controller.repository.restoreLocalIdentity());
  addTearDown(controller.dispose);
  return CustomerProfileScope(controller: controller, child: child);
}
