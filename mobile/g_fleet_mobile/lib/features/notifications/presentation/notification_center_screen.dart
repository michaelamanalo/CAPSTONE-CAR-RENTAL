import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../core/widgets/service_availability_notice.dart';

import '../domain/customer_notification.dart';
import 'notification_controller.dart';

class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({
    super.key,
    required this.controller,
    required this.onOpen,
    this.isDemo = false,
  });
  final NotificationController controller;
  final Future<bool> Function(CustomerNotification) onOpen;
  final bool isDemo;
  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  bool _unreadOnly = false;
  bool _opening = false;
  String? _destinationError;
  Future<void> _open(CustomerNotification n) async {
    if (_opening || !widget.controller.available) return;
    _opening = true;
    try {
      final opened = await widget.onOpen(n);
      if (mounted) {
        setState(
          () => _destinationError = opened ? null : 'Associated record unavailable. It may have been cleared or belong to another visit.',
        );
      }
    } finally {
      _opening = false;
    }
  }

  String _timestamp(BuildContext context, DateTime createdAt) {
    final local = createdAt.toLocal();
    final l10n = MaterialLocalizations.of(context);
    final date = l10n.formatMediumDate(local);
    final time = l10n.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '$date $time';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final items = c.notifications
          .where((n) => !_unreadOnly || !n.read)
          .toList();
      return Scaffold(
        appBar: AppBar(
          actions: [
            if (kDebugMode && widget.isDemo)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Chip(
                  label: Text('DEMO'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
          ],
          title: const Text(
            'Notification Center',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Notification Center',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const ServiceAvailabilityNotice(
                      availability: ServiceAvailability.localPrototype,
                      message: 'Local notification prototype. No push delivery, live shop updates or staff confirmations.',
                    ),
                    if (!c.available) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Notification service unavailable',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const ServiceAvailabilityNotice(
                        availability: ServiceAvailability.notConfigured,
                        message: 'Notification history is not configured for this customer identity. Return to Home; no staff updates can be received.',
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('All'),
                            selected: !_unreadOnly,
                            onSelected: (_) =>
                                setState(() => _unreadOnly = false),
                          ),
                          ChoiceChip(
                            label: const Text('Unread'),
                            selected: _unreadOnly,
                            onSelected: (_) =>
                                setState(() => _unreadOnly = true),
                          ),
                        ],
                      ),
                      Text('${c.unreadCount} unread'),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: c.unreadCount > 0 ? c.markAllRead : null,
                          child: const Text('Mark all as read'),
                        ),
                      ),
                      if (c.loading)
                        const LinearProgressIndicator(
                          semanticsLabel: 'Loading notifications',
                        ),
                      if (c.loadFailed) ...[
                        const Text(
                          'Notification history could not be loaded. Existing local notices are retained.',
                        ),
                        TextButton(
                          onPressed: c.loading ? null : c.load,
                          child: const Text('Retry notification history'),
                        ),
                      ],
                      if (_destinationError != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(_destinationError!),
                        ),
                      if (!c.loading && items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                            _unreadOnly
                                ? 'No unread notifications'
                                : 'No notifications yet',
                          ),
                        ),
                      for (final n in items)
                        Card(
                          color: n.read
                              ? null
                              : Theme.of(context)
                                    .colorScheme
                                    .secondaryContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${n.read ? 'Read' : 'Unread'} - ${n.category.label}',
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                                Text(
                                  n.title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                Text(n.body),
                                Text(_timestamp(context, n.createdAt)),
                                Text(
                                  n.seeded
                                      ? 'Fictional development sample'
                                      : 'Created locally on this visit',
                                ),
                                if (!n.read)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton(
                                      onPressed: () => c.markRead(n.id),
                                      child: const Text('Mark as read'),
                                    ),
                                  ),
                                if (n.reference != null)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: OutlinedButton(
                                      onPressed: () => _open(n),
                                      child: const Text(
                                        'Open associated record',
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
