import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/service_availability_notice.dart';
import 'connectivity_controller.dart';
import 'connectivity_service.dart';

class ConnectivityIndicator extends StatelessWidget {
  const ConnectivityIndicator({
    super.key,
    required this.controller,
    required this.child,
  });
  final ConnectivityController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      // Preserve scarce editing space for the focused form/composer. Status
      // returns when the keyboard closes; interface observation still continues.
      if (controller.state == NetworkInterfaceState.available ||
          MediaQuery.viewInsetsOf(context).bottom > 0) {
        return child;
      }
      final offline = controller.state == NetworkInterfaceState.unavailable;
      return LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            Material(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              child: SafeArea(
                bottom: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.min(128, constraints.maxHeight * .22),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ServiceAvailabilityNotice(
                          availability: offline
                              ? ServiceAvailability.offline
                              : ServiceAvailability.unknown,
                          message: offline
                              ? 'Offline: no network interface'
                              : 'Connectivity unknown',
                        ),
                        const Text(
                          'Local samples and preparation remain usable. Online services are not verified.',
                        ),
                        TextButton(
                          onPressed: controller.checking
                              ? null
                              : controller.refresh,
                          child: const Text('Check connection'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      );
    },
  );
}
