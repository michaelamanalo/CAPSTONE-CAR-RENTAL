import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/service_availability_notice.dart';
import 'messaging_controller.dart';

String messageTime(DateTime value) {
  final local = value.toLocal();
  return '${local.month}/${local.day} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

const localMessagingNotice =
    'Local prototype only. Messages stay in memory for this visit. No message is sent to rental shop staff.';
const unavailableMessagingNotice =
    'Messaging service unavailable. Customer messaging is not connected to the rental shop yet.';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({
    super.key,
    required this.controller,
    required this.onOpenChat,
  });
  final MessagingController controller;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppTheme.dashboardMaxWidth,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppTheme.fieldSpacing,
            children: [
              Text(
                'Messages',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              ServiceAvailabilityNotice(
                availability: controller.available
                    ? ServiceAvailability.localPrototype
                    : ServiceAvailability.notConfigured,
                message: controller.available
                    ? localMessagingNotice
                    : unavailableMessagingNotice,
              ),
              if (controller.developmentActive)
                const Text('Fictional development samples are active.'),
              if (controller.loading) ...[
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: const Text('Loading local conversation…'),
                ),
                const LinearProgressIndicator(),
              ],
              if (controller.loadFailed) ...[
                ServiceAvailabilityNotice(
                  availability: controller.loadTimedOut
                      ? ServiceAvailability.timedOut
                      : ServiceAvailability.temporarilyUnavailable,
                  message: controller.loadTimedOut
                      ? 'Local conversation loading timed out. Retry when ready.'
                      : 'Local conversation could not be loaded.',
                ),
                TextButton(
                  onPressed: controller.load,
                  child: const Text('Retry loading'),
                ),
              ],
              Card(
                child: ListTile(
                  isThreeLine: true,
                  leading: const CircleAvatar(
                    child: Icon(
                      Icons.storefront,
                      semanticLabel: 'Rental shop avatar',
                    ),
                  ),
                  title: const Text('SGT Car Rentals'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        controller.available
                            ? (controller.latest?.text ??
                                  'No local messages yet')
                            : 'Service unavailable',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (controller.latest case final latest?)
                        Text(messageTime(latest.createdAt)),
                      if (controller.unreadCount > 0)
                        Text(
                          '${controller.unreadCount} unread sample messages',
                          semanticsLabel:
                              '${controller.unreadCount} unread sample messages',
                        ),
                    ],
                  ),
                  onTap: onOpenChat,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
