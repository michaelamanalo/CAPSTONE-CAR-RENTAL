import '../domain/navigation_models.dart';

abstract interface class NavigationRepository {
  RoutePreview? preview(
    NavigationPlace destination, {
    required bool development,
  });
}

/// No network, geocoding, map tiles or driving directions.
final class LocalNavigationRepository implements NavigationRepository {
  static const destinations = [
    NavigationPlace('DEV-GARDEN', 'Fictional Demo Garden'),
    NavigationPlace('DEV-PLAZA', 'Fictional Demo Plaza'),
  ];
  @override
  RoutePreview? preview(
    NavigationPlace destination, {
    required bool development,
  }) => development && destinations.contains(destination)
      ? RoutePreview(
          destination,
          'Fictional example: 2 km',
          'Fictional example: 8 min',
        )
      : null;
}
