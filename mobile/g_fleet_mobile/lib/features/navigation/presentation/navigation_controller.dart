import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/development/development_seed_controller.dart';
import '../../../core/location/phone_location_service.dart';
import '../data/navigation_repository.dart';
import '../domain/navigation_models.dart';

/// In-memory state owned by one Home visit; never stores location history.
final class NavigationController extends ChangeNotifier {
  NavigationController({
    required this.locationService,
    required this.isOwnerActive,
    required this.canUseDevelopment,
    NavigationRepository? repository,
    DateTime Function()? clock,
  }) : repository = repository ?? LocalNavigationRepository(),
       _clock = clock ?? DateTime.now;
  final PhoneLocationService locationService;
  final bool Function() isOwnerActive;
  final bool Function() canUseDevelopment;
  final NavigationRepository repository;
  final DateTime Function() _clock;
  bool _disposed = false;
  bool get active => !_disposed && isOwnerActive();
  bool get isDisposed => _disposed;
  String input = '';
  String? inputError;
  NavigationPlace? destination;
  RoutePreview? route;
  NavigationRouteState routeState = NavigationRouteState.destinationNotSelected;
  PhoneLocationResult location = const PhoneLocationResult(
    PhoneLocationStatus.unavailable,
  );
  bool locating = false;
  bool _developmentActive = false;
  bool _fixtureRouteState = false;
  bool get developmentActive =>
      active && kDebugMode && canUseDevelopment() && _developmentActive;
  int _seedRevision = -1;
  int _requestRevision = 0;
  int recenterRevision = 0;
  bool get hasFreshLocation =>
      active &&
      location.status == PhoneLocationStatus.available &&
      location.fix != null &&
      !location.fix!.isStale(_clock());
  void editInput(String value) {
    if (!active) return;
    input = value;
    _fixtureRouteState = false;
    inputError = null;
    destination = null;
    route = null;
    routeState = NavigationRouteState.destinationNotSelected;
    notifyListeners();
  }

  void clearDestination() => editInput('');
  void search() {
    if (!active) return;
    _fixtureRouteState = false;
    inputError = input.trim().isEmpty
        ? 'Enter a destination.'
        : 'Real destination search is not configured.';
    route = null;
    routeState = input.trim().isEmpty
        ? NavigationRouteState.destinationNotSelected
        : NavigationRouteState.serviceUnavailable;
    notifyListeners();
  }

  void selectDevelopmentDestination(NavigationPlace value) {
    if (!developmentActive ||
        !LocalNavigationRepository.destinations.contains(value)) {
      return;
    }
    destination = value;
    _fixtureRouteState = false;
    input = value.label;
    inputError = null;
    route = null;
    routeState = NavigationRouteState.serviceUnavailable;
    notifyListeners();
  }

  void previewRoute() {
    if (!active) return;
    if (destination == null) {
      search();
      return;
    }
    try {
      route = repository.preview(destination!, development: developmentActive);
      routeState = route == null
          ? NavigationRouteState.serviceUnavailable
          : NavigationRouteState.developmentPreview;
    } catch (_) {
      route = null;
      routeState = NavigationRouteState.integrationError;
    }
    notifyListeners();
  }

  void recenter() {
    if (!active) return;
    recenterRevision++;
    notifyListeners();
  }

  Future<bool> prepareLocation() async {
    if (!active || locating) return false;
    final revision = ++_requestRevision;
    locating = true;
    notifyListeners();
    PhoneLocationResult result;
    try {
      result = await locationService.requestCurrentLocation().timeout(
        const Duration(seconds: 15),
      );
    } on TimeoutException {
      if (!active || revision != _requestRevision) return false;
      locationService.cancelPending();
      result = const PhoneLocationResult(PhoneLocationStatus.timedOut);
    } catch (_) {
      result = const PhoneLocationResult(PhoneLocationStatus.error);
    }
    if (!active || revision != _requestRevision) return false;
    location = result.status == PhoneLocationStatus.available
        ? result.fix == null ||
                  !result.fix!.isValid ||
                  result.fix!.capturedAt.isAfter(_clock())
              ? const PhoneLocationResult(PhoneLocationStatus.error)
              : result
        : PhoneLocationResult(result.status);
    locating = false;
    notifyListeners();
    return true;
  }

  void cancelLocation({bool notify = true}) {
    if (!locating) return;
    _requestRevision++;
    locating = false;
    locationService.cancelPending();
    if (notify && !_disposed) notifyListeners();
  }

  void applyDevelopment(DevelopmentSeedController seed) {
    if (!active || _seedRevision == seed.navigationRevision) return;
    cancelLocation(notify: false);
    if (_fixtureRouteState) {
      routeState = input.trim().isEmpty
          ? NavigationRouteState.destinationNotSelected
          : NavigationRouteState.serviceUnavailable;
      _fixtureRouteState = false;
    }
    _seedRevision = seed.navigationRevision;
    _developmentActive = kDebugMode && canUseDevelopment() && seed.active;
    if (location.fix?.source == LocationSource.developmentFixture) {
      location = const PhoneLocationResult(PhoneLocationStatus.unavailable);
    }
    if (destination != null) {
      destination = null;
      input = '';
      route = null;
      routeState = NavigationRouteState.destinationNotSelected;
    }
    if (developmentActive) {
      final scenario = seed.navigationScenario;
      if (scenario == DevelopmentNavigationScenario.locationAvailable ||
          scenario == DevelopmentNavigationScenario.routePreview) {
        location = PhoneLocationResult(
          PhoneLocationStatus.available,
          fix: PhoneLocationFix(
            latitude: 14.5995,
            longitude: 120.9842,
            capturedAt: seed.referenceTime,
            source: LocationSource.developmentFixture,
            accuracyMeters: 12,
          ),
        );
      }
      if (input.isEmpty &&
          (scenario == DevelopmentNavigationScenario.destinationSelected ||
              scenario == DevelopmentNavigationScenario.routePreview)) {
        destination = LocalNavigationRepository.destinations.first;
        input = destination!.label;
        routeState = NavigationRouteState.serviceUnavailable;
        if (scenario == DevelopmentNavigationScenario.routePreview) {
          route = repository.preview(destination!, development: true);
          routeState = NavigationRouteState.developmentPreview;
        }
      }
      if (scenario == DevelopmentNavigationScenario.routeUnavailable) {
        _fixtureRouteState = true;
        routeState = NavigationRouteState.serviceUnavailable;
      }
      if (scenario == DevelopmentNavigationScenario.integrationError) {
        _fixtureRouteState = true;
        routeState = NavigationRouteState.integrationError;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    cancelLocation(notify: false);
    _disposed = true;
    input = '';
    destination = null;
    route = null;
    location = const PhoneLocationResult(PhoneLocationStatus.unavailable);
    super.dispose();
  }
}
