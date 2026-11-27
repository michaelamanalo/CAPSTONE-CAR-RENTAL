import 'package:flutter/material.dart';

import 'phone_location_service.dart';

class LocationPreview extends StatelessWidget {
  const LocationPreview({super.key, required this.result});
  final PhoneLocationResult result;
  @override
  Widget build(BuildContext context) {
    final fix = result.fix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Location: ${result.status.name}'),
        Text(switch (result.status) {
          PhoneLocationStatus.unavailable => 'No current location available.',
          PhoneLocationStatus.available =>
            'A captured snapshot, not live tracking.',
          PhoneLocationStatus.permissionRequired =>
            'Location permission is needed for a phone reading.',
          PhoneLocationStatus.permissionDenied => 'Permission denied. You can continue without location, or allow it in Android Settings.',
          PhoneLocationStatus.permissionPermanentlyDenied => 'Permission is blocked. Allow location in Android app settings, then explicitly retry.',
          PhoneLocationStatus.servicesDisabled => 'Device location services are off. Enable them in location settings, then retry.',
          PhoneLocationStatus.timedOut => 'Location timed out. Move somewhere with a clearer signal and retry if needed.',
          PhoneLocationStatus.error => 'A phone location could not be obtained. You can retry or continue without it.',
        }),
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
