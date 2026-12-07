import '../../features/home/data/sample_vehicles.dart';

enum ReferenceKind {
  administrator,
  staff,
  customer,
  vehicle,
  booking,
  payment,
  sos,
  alert,
  geofence,
  report,
}

abstract final class SgtReference {
  // Supplied standards may be received from a future backend; local generation
  // still only uses the catalogue's existing categories.
  static const approvedVehicleLabels = [
    'SUV',
    'Sedan',
    'Van',
    'Pickup',
    'Hatchback',
    'MPV',
  ];
  static String family(ReferenceKind kind) => switch (kind) {
    ReferenceKind.administrator ||
    ReferenceKind.staff ||
    ReferenceKind.customer => 'user',
    _ => kind.name,
  };
  static String prefix(ReferenceKind kind, {String? vehicleCategory}) =>
      switch (kind) {
        ReferenceKind.administrator => 'SGT-Admin',
        ReferenceKind.staff => 'SGT-Staff',
        ReferenceKind.customer => 'SGT-Customer',
        ReferenceKind.booking => 'SGT-Booking',
        ReferenceKind.payment => 'SGT-Payment',
        ReferenceKind.sos => 'SGT-SOS',
        ReferenceKind.alert => 'SGT-Alert',
        ReferenceKind.geofence => 'SGT-Geofence',
        ReferenceKind.report => 'SGT-Report',
        ReferenceKind.vehicle => _vehiclePrefix(vehicleCategory),
      };
  static String _vehiclePrefix(String? category) {
    if (!sampleVehicleCategories.contains(category)) {
      throw ArgumentError('Use an existing vehicle category.');
    }
    return 'SGT-$category';
  }

  static String format(
    ReferenceKind kind,
    int number, {
    String? vehicleCategory,
  }) {
    if (number <= 0) throw ArgumentError('Reference numbers must be positive.');
    final width =
        kind == ReferenceKind.administrator || kind == ReferenceKind.staff
        ? 4
        : 5;
    return '${prefix(kind, vehicleCategory: vehicleCategory)}-${number.toString().padLeft(width, '0')}';
  }

  static bool isValid(String value) {
    final match = RegExp(
      r'^SGT-(Admin|Staff|Customer|Booking|Payment|SOS|Alert|Geofence|Report|SUV|Sedan|Van|Pickup|Hatchback|MPV)-(\d+)$',
    ).firstMatch(value);
    if (match == null) return false;
    final digits = match[2]!;
    return digits.length >=
            (match[1] == 'Admin' || match[1] == 'Staff' ? 4 : 5) &&
        (int.tryParse(digits) ?? 0) > 0;
  }

  static String referenceFamily(String reference) {
    if (!isValid(reference)) {
      throw const FormatException('Invalid SGT reference');
    }
    final label = reference.split('-')[1];
    if (const ['Admin', 'Staff', 'Customer'].contains(label)) return 'user';
    if (approvedVehicleLabels.contains(label)) return 'vehicle';
    return label.toLowerCase();
  }

  static String? readOptional(Object? value, ReferenceKind kind) {
    if (value == null) return null;
    if (value is! String ||
        !isValid(value) ||
        referenceFamily(value) != family(kind)) {
      throw const FormatException('Invalid optional SGT reference');
    }
    return value;
  }
}
