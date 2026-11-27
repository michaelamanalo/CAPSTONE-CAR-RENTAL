enum NavigationRouteState {
  destinationNotSelected,
  serviceUnavailable,
  developmentPreview,
  integrationError,
}

enum DevelopmentNavigationScenario {
  locationAvailable,
  locationUnavailable,
  destinationSelected,
  routePreview,
  routeUnavailable,
  integrationError,
}

final class NavigationPlace {
  const NavigationPlace(this.id, this.label);
  final String id;
  final String label;
}

final class RoutePreview {
  const RoutePreview(this.destination, this.distanceLabel, this.durationLabel);
  final NavigationPlace destination;
  final String distanceLabel;
  final String durationLabel;
}
