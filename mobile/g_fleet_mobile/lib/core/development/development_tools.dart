import 'package:flutter/material.dart';

import 'development_seed_controller.dart';
import 'development_fixtures.dart';
import '../../features/messages/presentation/messaging_controller.dart';
import '../../features/emergency/presentation/emergency_controller.dart';
import '../../features/navigation/domain/navigation_models.dart';

class DevelopmentTools extends StatelessWidget {
  const DevelopmentTools({
    super.key,
    required this.controller,
    this.messaging,
    this.emergency,
  });
  final DevelopmentSeedController controller;
  final MessagingController? messaging;
  final EmergencyController? emergency;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (!controller.available) return const SizedBox.shrink();
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Developer Tools (debug only)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                controller.active
                    ? 'Development samples active'
                    : 'Development samples inactive',
              ),
              const Text(
                'Fictional local data for this visit. Reset replaces seeded records; Clear removes seeded records. Manual mock bookings, local messages and drafts are preserved.',
              ),
              TextButton(
                onPressed: controller.load,
                child: const Text('Load development sample data'),
              ),
              TextButton(
                onPressed: controller.reset,
                child: const Text('Reset development sample data'),
              ),
              TextButton(
                onPressed: controller.clear,
                child: const Text('Clear development sample data'),
              ),
              DropdownButtonFormField<DevelopmentBookingScenario>(
                itemHeight: null,
                isDense: false,
                initialValue: controller.bookingScenario,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Booking lifecycle fixture (debug only)',
                ),
                items: DevelopmentBookingScenario.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(value.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) controller.selectBookingScenario(value);
                },
              ),
              DropdownButtonFormField<DevelopmentNotificationScenario>(
                itemHeight: null,
                isDense: false,
                initialValue: controller.notificationScenario,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Notification sample scenario',
                ),
                items: DevelopmentNotificationScenario.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(value.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    controller.selectNotificationScenario(value);
                  }
                },
              ),
              DropdownButtonFormField<DevelopmentNavigationScenario>(
                itemHeight: null,
                isDense: false,
                initialValue: controller.navigationScenario,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Navigation sample scenario',
                ),
                items: DevelopmentNavigationScenario.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(value.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) controller.selectNavigationScenario(value);
                },
              ),
              if (emergency != null)
                DropdownButtonFormField<DevelopmentEmergencyScenario>(
                  itemHeight: null,
                  isDense: false,
                  initialValue: controller.emergencyScenario,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Emergency sample scenario',
                  ),
                  items: DevelopmentEmergencyScenario.values
                      .map(
                        (value) => DropdownMenuItem(
                          value: value,
                          child: Text(value.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      controller.selectEmergencyScenario(value);
                    }
                  },
                ),
              if (messaging != null) ...[
                DropdownButtonFormField<DevelopmentMessageScenario>(
                  itemHeight: null,
                  isDense: false,
                  initialValue: controller.messageScenario,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Message sample scenario',
                  ),
                  items: DevelopmentMessageScenario.values
                      .map(
                        (scenario) => DropdownMenuItem(
                          value: scenario,
                          child: Text(scenario.name),
                        ),
                      )
                      .toList(),
                  onChanged: (scenario) {
                    if (scenario != null) {
                      controller.selectMessageScenario(scenario);
                    }
                  },
                ),
                TextButton(
                  onPressed: controller.active
                      ? messaging!.simulateIncoming
                      : null,
                  child: const Text('Simulate fictional incoming message'),
                ),
                TextButton(
                  onPressed: controller.active
                      ? messaging!.simulateNextFailure
                      : null,
                  child: const Text('Fail next local message save'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
