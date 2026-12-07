import '../../../core/location/phone_location_service.dart';
import '../../../core/references/sgt_reference.dart';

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
    this.referenceId,
    this.localReferenceKey,
    this.isLocal = true,
  });
  final String id;
  final String? referenceId, localReferenceKey;
  final bool isLocal;
  final String customerReference;
  final AssistanceCategory category;
  final DateTime createdAt;
  final LocalEmergencyState state;
  final String? bookingReference;
  final String description;
  final PhoneLocationFix? location;
  final bool seeded;
  final bool fictionalAcknowledgment;
  EmergencyRequest withReference(String? value, String key) => EmergencyRequest(
    id: id,
    customerReference: customerReference,
    category: category,
    createdAt: createdAt,
    state: state,
    bookingReference: bookingReference,
    description: description,
    location: location,
    seeded: seeded,
    fictionalAcknowledgment: fictionalAcknowledgment,
    referenceId: value ?? referenceId,
    localReferenceKey: key,
    isLocal: isLocal,
  );

  /// Serialization support only. SOS history remains visit-owned; no new GPS
  /// persistence or transport is introduced by this model codec.
  Map<String, Object?> toJson() => {
    'id': id,
    'customerReference': customerReference,
    'bookingReference': bookingReference,
    'category': category.name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'state': state.name,
    'description': description,
    'seeded': seeded,
    'fictionalAcknowledgment': fictionalAcknowledgment,
    'referenceId': referenceId,
    'localReferenceKey': localReferenceKey,
    'localPrototype': isLocal,
    'location': location == null
        ? null
        : {
            'latitude': location!.latitude,
            'longitude': location!.longitude,
            'capturedAt': location!.capturedAt.toUtc().toIso8601String(),
            'source': location!.source.name,
            'accuracyMeters': location!.accuracyMeters,
            'approximate': location!.approximate,
          },
  };
  factory EmergencyRequest.fromJson(Map<String, dynamic> j) {
    final l = j['location'] as Map<String, dynamic>?;
    return EmergencyRequest(
      id: j['id'] as String,
      customerReference: j['customerReference'] as String,
      bookingReference: j['bookingReference'] as String?,
      category: AssistanceCategory.values.byName(j['category'] as String),
      createdAt: DateTime.parse(j['createdAt'] as String),
      state: LocalEmergencyState.values.byName(j['state'] as String),
      description: j['description'] as String? ?? '',
      seeded: j['seeded'] as bool? ?? false,
      fictionalAcknowledgment: j['fictionalAcknowledgment'] as bool? ?? false,
      referenceId: SgtReference.readOptional(
        j['referenceId'],
        ReferenceKind.sos,
      ),
      localReferenceKey: j['localReferenceKey'] as String?,
      isLocal: j['localPrototype'] as bool? ?? true,
      location: l == null
          ? null
          : PhoneLocationFix(
              latitude: (l['latitude'] as num).toDouble(),
              longitude: (l['longitude'] as num).toDouble(),
              capturedAt: DateTime.parse(l['capturedAt'] as String),
              source: LocationSource.values.byName(l['source'] as String),
              accuracyMeters: (l['accuracyMeters'] as num?)?.toDouble(),
              approximate: l['approximate'] as bool? ?? false,
            ),
    );
  }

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
    referenceId: referenceId,
    localReferenceKey: localReferenceKey,
    isLocal: isLocal,
  );
}
