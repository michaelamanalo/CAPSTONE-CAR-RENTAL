import 'package:flutter/material.dart';

enum ServiceAvailability {
  localPrototype,
  offline,
  temporarilyUnavailable,
  notConfigured,
  authenticationRequired,
  timedOut,
  permissionDenied,
  unknown,
}

/// Shared semantic state while features retain their own recovery controls.
class ServiceAvailabilityNotice extends StatelessWidget {
  const ServiceAvailabilityNotice({
    super.key,
    required this.availability,
    required this.message,
    this.textAlign,
  });
  final ServiceAvailability availability;
  final String message;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    value: switch (availability) {
      ServiceAvailability.localPrototype => 'Local prototype',
      ServiceAvailability.offline => 'Offline',
      ServiceAvailability.temporarilyUnavailable => 'Temporarily unavailable',
      ServiceAvailability.notConfigured => 'Not configured',
      ServiceAvailability.authenticationRequired => 'Authentication required',
      ServiceAvailability.timedOut => 'Request timed out',
      ServiceAvailability.permissionDenied => 'Permission denied',
      ServiceAvailability.unknown => 'Availability unknown',
    },
    child: Text(message, textAlign: textAlign),
  );
}
