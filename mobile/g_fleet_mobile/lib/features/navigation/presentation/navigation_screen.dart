import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../core/widgets/service_availability_notice.dart';

import '../../../app/router/app_router.dart';
import '../../../core/location/location_preview.dart';
import '../../../core/location/location_actions.dart';
import '../../emergency/presentation/emergency_controller.dart';
import '../../emergency/presentation/emergency_screen.dart';
import '../data/navigation_repository.dart';
import '../domain/navigation_models.dart';
import 'navigation_controller.dart';
import 'widgets/illustrative_map.dart';

final class NavigationRouteArguments {
  const NavigationRouteArguments(
    this.controller,
    this.emergency, {
    this.bookingReference,
    this.isDemo = false,
  });
  final NavigationController controller;
  final EmergencyController emergency;
  final String? bookingReference;
  final bool isDemo;
}

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({super.key, required this.arguments});
  final NavigationRouteArguments arguments;
  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _input;
  NavigationController get controller => widget.arguments.controller;
  bool _openingEmergency = false;
  @override
  void initState() {
    super.initState();
    _input = TextEditingController(text: controller.input);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      controller.cancelLocation();
    } else if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.cancelLocation(notify: false);
    _input.dispose();
    super.dispose();
  }

  Future<void> _emergency() async {
    if (_openingEmergency || !controller.active) return;
    _openingEmergency = true;
    controller.cancelLocation();
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.of(context).pushNamed(
        AppRouter.emergency,
        arguments: EmergencyRouteArguments(
          widget.arguments.emergency,
          bookingReference: widget.arguments.bookingReference,
          isDemo: widget.arguments.isDemo,
        ),
      );
    } finally {
      _openingEmergency = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Navigation'),
      actions: [
        if (kDebugMode && widget.arguments.isDemo)
          const Padding(
            padding: EdgeInsets.only(right: 16),
            child: Chip(label: Text('DEMO')),
          ),
      ],
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (!controller.active) {
            return const Center(
              child: Text('Navigation unavailable for this visit.'),
            );
          }
          if (_input.text != controller.input) {
            _input.value = TextEditingValue(
              text: controller.input,
              selection: TextSelection.collapsed(
                offset: controller.input.length,
              ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const ServiceAvailabilityNotice(
                    availability: ServiceAvailability.notConfigured,
                    message: 'Live map services are not configured. No real routes or turn-by-turn navigation are available.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Illustrative map — not geographic',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  IllustrativeMap(
                    showLocation: controller.hasFreshLocation,
                    showDestination: controller.destination != null,
                    showRoute:
                        controller.routeState ==
                            NavigationRouteState.developmentPreview &&
                        controller.developmentActive,
                  ),
                  const Text(
                    'Phone coordinates are displayed as text only; this illustration does not represent them.',
                  ),
                  TextButton.icon(
                    onPressed: controller.recenter,
                    icon: const Icon(Icons.center_focus_strong),
                    label: const Text('Recenter illustration'),
                  ),
                  if (controller.recenterRevision > 0)
                    Text(
                      controller.hasFreshLocation
                          ? 'Illustration centered; location remains textual.'
                          : 'Illustration centered; no current location available.',
                    ),
                  if (controller.locating) const Text('Waiting for location…'),
                  LocationPreview(result: controller.location),
                  LocationActions(
                    service: controller.locationService,
                    result: controller.location,
                    busy: controller.locating,
                    onRequest: controller.prepareLocation,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _input,
                    onChanged: controller.editInput,
                    decoration: InputDecoration(
                      labelText: 'Destination',
                      errorText: controller.inputError,
                      errorMaxLines: 3,
                      suffixIcon: IconButton(
                        tooltip: 'Clear destination',
                        onPressed: controller.clearDestination,
                        icon: const Icon(Icons.clear),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      controller.search();
                    },
                    child: const Text('Search destination'),
                  ),
                  if (controller.developmentActive) ...[
                    const Text(
                      'Fictional debug destinations — never use for driving',
                    ),
                    for (final destination
                        in LocalNavigationRepository.destinations)
                      TextButton(
                        onPressed: () => controller
                            .selectDevelopmentDestination(destination),
                        child: Text(destination.label),
                      ),
                  ],
                  OutlinedButton(
                    onPressed: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      controller.previewRoute();
                    },
                    child: const Text('Preview route'),
                  ),
                  Text(switch (controller.routeState) {
                    NavigationRouteState.destinationNotSelected =>
                      'Destination not selected.',
                    NavigationRouteState.serviceUnavailable => 'Route service unavailable. Distance and duration unavailable.',
                    NavigationRouteState.developmentPreview => 'Fictional development route preview — not suitable for driving.',
                    NavigationRouteState.integrationError =>
                      'Navigation integration error. No route available.',
                  }),
                  if (controller.route != null &&
                      controller.developmentActive) ...[
                    Text('Destination: ${controller.route!.destination.label}'),
                    Text(controller.route!.distanceLabel),
                    Text(controller.route!.durationLabel),
                    const Text(
                      'Simulated route line only. Navigation is not active.',
                    ),
                  ],
                  const Text(
                    'Navigation readiness: unavailable. Phone GPS does not provide a driving route.',
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _emergency,
                    icon: const Icon(Icons.sos),
                    label: const Text('Emergency assistance'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
