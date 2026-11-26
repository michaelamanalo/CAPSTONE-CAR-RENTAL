import 'package:shared_preferences/shared_preferences.dart';

/// A nonsecret safety marker only. SDK storage owns every credential.
final class CustomerIdentityHistory {
  CustomerIdentityHistory._(this._preferences, this._key);
  final SharedPreferences _preferences;
  final String _key;

  static Future<CustomerIdentityHistory> load(String project) async =>
      CustomerIdentityHistory._(
        await SharedPreferences.getInstance(),
        'g_fleet.identity-attempt.$project',
      );

  bool get mayExist => _preferences.getBool(_key) ?? false;

  Future<void> recordAttempt() async {
    if (!await _preferences.setBool(_key, true)) {
      throw StateError('Could not record identity safety state.');
    }
  }

  /// Only a definite signup rejection may clear a new attempt marker.
  Future<void> rejectAttempt() async {
    if (!await _preferences.remove(_key)) {
      throw StateError('Could not update identity safety state.');
    }
  }
}
