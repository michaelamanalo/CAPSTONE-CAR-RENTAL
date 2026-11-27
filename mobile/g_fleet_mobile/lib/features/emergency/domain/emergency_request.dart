import '../../../core/location/phone_location_service.dart';

enum AssistanceCategory {
  breakdown('Vehicle breakdown'),
  accident('Accident'),
  roadside('General roadside assistance'),
  other('Other emergency');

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
