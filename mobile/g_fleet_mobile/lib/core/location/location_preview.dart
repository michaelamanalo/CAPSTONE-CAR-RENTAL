import 'package:flutter/material.dart';

import 'phone_location_service.dart';
import '../widgets/service_availability_notice.dart';

class LocationPreview extends StatelessWidget {
  const LocationPreview({super.key, required this.result});
  final PhoneLocationResult result;
  @override
  Widget build(BuildContext context) {
    final fix = result.fix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Location: ${switch (result.status) {
            PhoneLocationStatus.unavailable => 'Unavailable',
            PhoneLocationStatus.available => 'Snapshot available',
            PhoneLocationStatus.permissionRequired => 'Permission required',
            PhoneLocationStatus.permissionDenied => 'Permission denied',
            PhoneLocationStatus.permissionPermanentlyDenied => 'Permission blocked',
            PhoneLocationStatus.servicesDisabled => 'Location services off',
            PhoneLocationStatus.timedOut => 'Request timed out',
            PhoneLocationStatus.error => 'Could not get location',
          }}',
        ),
        if (result.status == PhoneLocationStatus.available)
          const Text('A captured snapshot, not live tracking.')
        else if (result.status == PhoneLocationStatus.permissionRequired)
          const Text('Location permission is needed for a phone reading.')
        else
          ServiceAvailabilityNotice(
            availability: switch (result.status) {
              PhoneLocationStatus.permissionDenied ||
              PhoneLocationStatus.permissionPermanentlyDenied =>
                ServiceAvailability.permissionDenied,
              PhoneLocationStatus.timedOut => ServiceAvailability.timedOut,
              PhoneLocationStatus.error ||
              PhoneLocationStatus.servicesDisabled =>
                ServiceAvailability.temporarilyUnavailable,
              _ => ServiceAvailability.unknown,
            },
            message: switch (result.status) {
              PhoneLocationStatus.unavailable =>
                'No current location available.',
              PhoneLocationStatus.available =>
                'A captured snapshot, not live tracking.',
              PhoneLocationStatus.permissionRequired =>
                'Location permission is needed for a phone reading.',
              PhoneLocationStatus.permissionDenied => 'Permission denied. You can continue without location, or allow it in Android Settings.',
              PhoneLocationStatus.permissionPermanentlyDenied => 'Permission is blocked. Allow location in Android app settings, then explicitly retry.',
              PhoneLocationStatus.servicesDisabled => 'Device location services are off. Enable them in location settings, then retry.',
              PhoneLocationStatus.timedOut => 'Location timed out. Move somewhere with a clearer signal and retry if needed.',
              PhoneLocationStatus.error => 'A phone location could not be obtained. You can retry or continue without it.',
            },
          ),
        if (fix != null) ...[
          Text(
            fix.source == LocationSource.developmentFixture
                ? 'Fictional development location'
                : 'Phone location reading',
          ),
          Text('Latitude: ${fix.latitude}\nLongitude: ${fix.longitude}'),
          if (fix.accuracyMeters != null)
            Text('Accuracy estimate: ${fix.accuracyMeters} m'),
          if (fix.approximate)
            const Text('Approximate location; accuracy is not guaranteed.'),
          Text('Captured: ${fix.capturedAt.toLocal()}'),
          if (fix.isStale(DateTime.now()))
            const Text(
              'Previously obtained location is stale. Refresh before relying on it.',
            )
          else
            const Text(
              'Fresh at capture/display check (within two minutes). Previously obtained snapshot; check its capture time.',
            ),
        ] else
          const Text('Location unavailable. You can continue without GPS.'),
      ],
    );
  }
}
