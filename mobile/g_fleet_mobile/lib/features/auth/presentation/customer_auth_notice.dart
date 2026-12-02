import 'package:flutter/material.dart';

import '../../../core/widgets/service_availability_notice.dart';

import '../customer_auth.dart';
import '../customer_auth_scope.dart';

class CustomerAuthNotice extends StatelessWidget {
  const CustomerAuthNotice({super.key});
  @override
  Widget build(BuildContext context) {
    final controller = CustomerAuthScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    final status = controller.status;
    final busy = [
      CustomerAuthStatus.initializing,
      CustomerAuthStatus.restoring,
      CustomerAuthStatus.establishing,
    ].contains(status);
    if (status == CustomerAuthStatus.authenticated) {
      return Semantics(
        container: true,
        liveRegion: true,
        child: const Text(
          'Customer session verified. Bookings here remain local examples.',
        ),
      );
    }
    final message = switch (status) {
      CustomerAuthStatus.initializing => 'Preparing customer access…',
      CustomerAuthStatus.restoring => 'Restoring customer access…',
      CustomerAuthStatus.establishing => 'Establishing customer access…',
      CustomerAuthStatus.configurationUnavailable =>
        'Local preview. Customer authentication is not configured.',
      CustomerAuthStatus.networkUnavailable =>
        'Connection unavailable. You can browse local samples and retry.',
      CustomerAuthStatus.verificationCancelled =>
        'Security check cancelled. Retry when you are ready.',
      CustomerAuthStatus.recoveryRequired => 'Your previous identity could not be restored. Retry or ask shop staff for help. Creating a new identity could lose access to earlier records.',
      CustomerAuthStatus.preview => 'Local preview. No backend authentication.',
      _ =>
        'Customer access unavailable. You can browse local samples and retry.',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ServiceAvailabilityNotice(
          availability: switch (status) {
            CustomerAuthStatus.configurationUnavailable =>
              ServiceAvailability.notConfigured,
            CustomerAuthStatus.networkUnavailable ||
            CustomerAuthStatus.error ||
            CustomerAuthStatus.verificationCancelled =>
              ServiceAvailability.temporarilyUnavailable,
            CustomerAuthStatus.recoveryRequired =>
              ServiceAvailability.authenticationRequired,
            CustomerAuthStatus.preview => ServiceAvailability.localPrototype,
            _ => ServiceAvailability.unknown,
          },
          message: message,
          textAlign: TextAlign.center,
        ),
        if (busy) const LinearProgressIndicator(),
        if (!busy && status != CustomerAuthStatus.preview)
          TextButton(
            onPressed: controller.start,
            child: const Text('Retry customer access'),
          ),
      ],
    );
  }
}
