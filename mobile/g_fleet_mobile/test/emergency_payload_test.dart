import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/core/location/phone_location_service.dart';
import 'package:g_fleet_mobile/features/emergency/domain/emergency_request.dart';

void main() {
  test(
    'incident log retains immutable identity, label, source and capture time',
    () {
      final captured = DateTime.utc(2026, 12, 2, 9);
      final created = captured.add(const Duration(seconds: 20));
      final request = EmergencyRequest(
        id: 'LOCAL-SOS-1',
        customerReference: 'local-a',
        category: AssistanceCategory.breakdown,
        createdAt: created,
        state: LocalEmergencyState.savedLocally,
        bookingReference: 'MOCK-000001',
        description: 'Engine stopped',
        location: PhoneLocationFix(
          latitude: 14.6,
          longitude: 121,
          accuracyMeters: 12,
          capturedAt: captured,
          source: LocationSource.phone,
        ),
      );
      final payload = request.toLogPayload();
      expect(payload['internal_request_type'], 'local_assistance_request');
      expect(payload['internal_category'], 'breakdown');
      expect(payload['incident_label_customer'], 'Vehicle breakdown');
      expect(payload['phone_latitude'], 14.6);
      expect(payload['phone_longitude'], 121);
      expect(payload['location_accuracy_meters'], 12);
      expect(payload['location_captured_at'], captured.toIso8601String());
      expect(payload['location_source'], 'phone');
      expect(payload['customer_reference'], 'local-a');
      expect(payload['booking_reference'], 'MOCK-000001');
      expect(payload['created_at'], created.toIso8601String());
      expect(payload['status'], 'savedLocally');
      expect(() => payload['status'] = 'sent', throwsUnsupportedError);
    },
  );

  test('fixture incident never exports fabricated phone coordinates', () {
    final request = EmergencyRequest(
      id: 'DEV-1',
      customerReference: 'local-a',
      category: AssistanceCategory.accident,
      createdAt: DateTime.utc(2026),
      state: LocalEmergencyState.draft,
      seeded: true,
      location: PhoneLocationFix(
        latitude: 14,
        longitude: 121,
        capturedAt: DateTime.utc(2026),
        source: LocationSource.developmentFixture,
      ),
    );
    final payload = request.toLogPayload();
    expect(payload['location_source'], 'developmentFixture');
    expect(payload['phone_latitude'], isNull);
    expect(payload['phone_longitude'], isNull);
    expect(payload['seeded'], isTrue);
  });
}
