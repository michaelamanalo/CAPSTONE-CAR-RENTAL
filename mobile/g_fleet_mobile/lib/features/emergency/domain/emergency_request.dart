import '../../../core/location/phone_location_service.dart';

enum AssistanceCategory {
  breakdown('Vehicle breakdown'),
  flatTire('Flat tire'),
  battery('Battery issue'),
  accident('Accident'),
  outOfFuel('Out of fuel'),
  medical('Medical emergency'),
  roadside('General roadside assistance'),
  other('Other');

  const AssistanceCategory(this.label);
  final String label;
}

enum LocalEmergencyState {
  draft,
  preparingLocation,
  savingLocally,
  savedLocally,
  localSaveFailed,
}

extension LocalEmergencyStateLabel on LocalEmergencyState {
  String get label => switch (this) {
    LocalEmergencyState.draft => 'Draft',
    LocalEmergencyState.preparingLocation => 'Preparing location',
    LocalEmergencyState.savingLocally => 'Saving locally',
    LocalEmergencyState.savedLocally => 'Saved locally',
    LocalEmergencyState.localSaveFailed => 'Local save failed',
  };
}

final class EmergencyRequest {
  const EmergencyRequest({
    required this.id,
    required this.customerReference,
    required this.category,
    required this.createdAt,
    required this.state,
    this.bookingReference,
    this.description = '',
    this.location,
    this.seeded = false,
    this.fictionalAcknowledgment = false,
  });
  final String id;
  final String customerReference;
  final AssistanceCategory category;
  final DateTime createdAt;
  final LocalEmergencyState state;
  final String? bookingReference;
  final String description;
  final PhoneLocationFix? location;
  final bool seeded;
  final bool fictionalAcknowledgment;

  /// Prepared for a future authorized transport; this method sends nothing.
  /// Fixture coordinates are deliberately excluded from phone fields.
  Map<String, Object?> toLogPayload() => Map.unmodifiable({
    'id': id,
    'internal_request_type': 'local_assistance_request',
    'internal_category': category.name,
    'incident_label_customer': category.label,
    'phone_latitude': location?.source == LocationSource.phone
        ? location?.latitude
        : null,
    'phone_longitude': location?.source == LocationSource.phone
        ? location?.longitude
        : null,
    'location_accuracy_meters': location?.accuracyMeters,
    'location_captured_at': location?.capturedAt.toIso8601String(),
    'location_source': location?.source.name,
    'description': description,
    'booking_reference': bookingReference,
    'customer_reference': customerReference,
    'created_at': createdAt.toIso8601String(),
    'status': state.name,
    'seeded': seeded,
  });
  EmergencyRequest withState(LocalEmergencyState next) => EmergencyRequest(
    id: id,
    customerReference: customerReference,
    category: category,
    createdAt: createdAt,
    state: next,
    bookingReference: bookingReference,
    description: description,
    location: location,
    seeded: seeded,
    fictionalAcknowledgment: fictionalAcknowledgment,
  );
}
