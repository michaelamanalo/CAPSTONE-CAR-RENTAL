import '../auth/customer_auth.dart';
import '../../core/references/sgt_reference.dart';
import '../auth/presentation/auth_validators.dart';

/// Unverified contact details; formatting does not establish contact ownership.
final class CustomerRegistration {
  const CustomerRegistration({
    required this.name,
    required this.email,
    required this.phone,
  });
  final String name, email, phone;

  /// Application limits use Unicode code points, matching SQL char_length.
  static String? validateName(String? value) {
    final required = AuthValidators.fullName(value);
    if (required != null) return required;
    return value!.trim().runes.length > 150
        ? 'Use 150 characters or fewer.'
        : null;
  }

  static String? validateEmail(String? value) {
    final format = AuthValidators.email(value);
    if (format != null) return format;
    return value!.trim().runes.length > 254
        ? 'Use 254 characters or fewer.'
        : null;
  }

  static String? validatePhone(String? value) =>
      normalizePhone(value ?? '') == null
      ? 'Enter a valid Philippine mobile number.'
      : null;

  static String? normalizePhone(String value) {
    final compact = value.trim().replaceAll(RegExp(r'[\s-]'), '');
    if (RegExp(r'^09\d{9}$').hasMatch(compact)) {
      return '+63${compact.substring(1)}';
    }
    if (RegExp(r'^\+639\d{9}$').hasMatch(compact)) return compact;
    return null;
  }

  bool get valid =>
      validateName(name) == null &&
      validateEmail(email) == null &&
      validatePhone(phone) == null;
  CustomerRegistration get normalized {
    if (!valid) throw const FormatException('Incomplete customer details');
    return CustomerRegistration(
      name: name.trim(),
      email: email.trim(),
      phone: normalizePhone(phone)!,
    );
  }
}

/// public.USERS-compatible data. Client role/IDs never grant authorization.
final class CustomerProfile {
  const CustomerProfile({
    required this.userId,
    required this.authUserId,
    required this.name,
    required this.email,
    required this.phoneNumber,
    required this.createdAt,
    required this.updatedAt,
    required this.isActive,
    required this.isLocal,
    this.referenceId,
  });
  final String userId, authUserId, name, email, phoneNumber;
  final DateTime createdAt, updatedAt;
  final bool isActive, isLocal;
  final String? referenceId;
  CustomerProfile withReference(String value) => CustomerProfile(
    userId: userId,
    authUserId: authUserId,
    name: name,
    email: email,
    phoneNumber: phoneNumber,
    createdAt: createdAt,
    updatedAt: updatedAt,
    isActive: isActive,
    isLocal: isLocal,
    referenceId: value,
  );
  String get role => 'customer';

  bool belongsTo(CustomerIdentity owner) =>
      authUserId == owner.userId &&
      isLocal == !owner.isBackend &&
      isActive &&
      RegExp(
        r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
      ).hasMatch(userId) &&
      userId != authUserId &&
      CustomerRegistration(
        name: name,
        email: email,
        phone: phoneNumber,
      ).valid &&
      name == name.trim() &&
      email == email.trim() &&
      CustomerRegistration.normalizePhone(phoneNumber) == phoneNumber &&
      !updatedAt.isBefore(createdAt);

  Map<String, Object> toJson() => {
    'user_id': userId,
    'auth_user_id': authUserId,
    'name': name,
    'email': email,
    'phone_number': phoneNumber,
    'role': role,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'is_active': isActive,
    'local_prototype': isLocal,
    'reference_id': ?referenceId,
  };

  factory CustomerProfile.fromJson(Map<String, dynamic> json) {
    if (json['role'] != 'customer') {
      throw const FormatException('Invalid customer role');
    }
    return CustomerProfile(
      userId: json['user_id'] as String,
      authUserId: json['auth_user_id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      phoneNumber: json['phone_number'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      isActive: json['is_active'] as bool,
      isLocal: json['local_prototype'] as bool,
      referenceId: SgtReference.readOptional(
        json['reference_id'],
        ReferenceKind.customer,
      ),
    );
  }
}
