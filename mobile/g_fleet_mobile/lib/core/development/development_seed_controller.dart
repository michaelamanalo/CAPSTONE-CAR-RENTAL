import 'package:flutter/foundation.dart';

import '../../features/navigation/domain/navigation_models.dart';

import '../../features/bookings/data/booking_store.dart';
import 'development_fixtures.dart';
import '../../features/emergency/presentation/emergency_controller.dart';

/// Owned and disposed by one Home visit; never reads or writes a backend.
class DevelopmentSeedController extends ChangeNotifier {
  DevelopmentSeedController({
    required this.bookings,
    required this.visitId,
    required this.referenceTime,
    required this.canSeed,
  });
  final BookingStore bookings;
  final int visitId;
  final DateTime referenceTime;
  final bool Function() canSeed;
  DevelopmentBookingScenario bookingScenario =
      DevelopmentBookingScenario.standard;
  void selectBookingScenario(DevelopmentBookingScenario scenario) {
    if (!available) return;
    bookingScenario = scenario;
    if (_active) {
      bookings.installDevelopmentBookings(
        DevelopmentFixtures.lifecycleBookings(scenario, referenceTime),
        visitId: visitId,
      );
      notificationRevision++;
      notifyListeners();
    }
  }

  int notificationRevision = 0;
  DevelopmentNotificationScenario notificationScenario =
      DevelopmentNotificationScenario.multipleUnread;
  void selectNotificationScenario(DevelopmentNotificationScenario value) {
    if (!available) return;
    notificationScenario = value;
    if (_active) {
      notificationRevision++;
      notifyListeners();
    }
  }

  bool _active = false;
  bool _disposed = false;
  int _revision = 0;
  int get revision => _revision;
  int _navigationRevision = 0;
  int get navigationRevision => _navigationRevision;
  DevelopmentNavigationScenario navigationScenario =
      DevelopmentNavigationScenario.locationUnavailable;
  void selectNavigationScenario(DevelopmentNavigationScenario value) {
    if (!available) return;
    navigationScenario = value;
    if (_active) {
      _navigationRevision++;
      notifyListeners();
    }
  }

  int _emergencyRevision = 0;
  int get emergencyRevision => _emergencyRevision;
  DevelopmentEmergencyScenario emergencyScenario =
      DevelopmentEmergencyScenario.locationUnavailable;
  void selectEmergencyScenario(DevelopmentEmergencyScenario scenario) {
    if (!available) return;
    emergencyScenario = scenario;
    if (_active) {
      _emergencyRevision++;
      notifyListeners();
    }
  }

  DevelopmentMessageScenario _messageScenario =
      DevelopmentMessageScenario.conversation;
  DevelopmentMessageScenario get messageScenario => _messageScenario;
  List<DevelopmentMessageFixture> get messageFixtures => active
      ? DevelopmentFixtures.messages(messageScenario, referenceTime)
      : const [];
  bool get active => _active && available;
  bool get available =>
      !_disposed && kDebugMode && canSeed() && bookings.isActiveVisit(visitId);

  void load() {
    if (!available || _active) return;
    bookings.installDevelopmentBookings(
      DevelopmentFixtures.lifecycleBookings(bookingScenario, referenceTime),
      visitId: visitId,
    );
    _active = true;
    _revision++;
    _emergencyRevision++;
    _navigationRevision++;
    notificationRevision++;
    notifyListeners();
  }

  void reset() {
    if (!available) return;
    bookings.installDevelopmentBookings(
      DevelopmentFixtures.lifecycleBookings(bookingScenario, referenceTime),
      visitId: visitId,
    );
    _active = true;
    _revision++;
    _emergencyRevision++;
    _navigationRevision++;
    notificationRevision++;
    notifyListeners();
  }

  void clear() {
    if (!available) return;
    bookings.clearDevelopmentBookings(visitId: visitId);
    _active = false;
    _revision++;
    _emergencyRevision++;
    _navigationRevision++;
    notificationRevision++;
    notifyListeners();
  }

  void selectMessageScenario(DevelopmentMessageScenario scenario) {
    if (!available) return;
    _messageScenario = scenario;
    if (_active) {
      _revision++;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
