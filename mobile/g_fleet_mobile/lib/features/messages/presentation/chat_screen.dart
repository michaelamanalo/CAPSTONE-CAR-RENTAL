import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../app/theme/app_theme.dart';

import '../../../core/widgets/service_availability_notice.dart';

import '../domain/local_message.dart';
import 'messaging_controller.dart';
import 'messages_screen.dart';

final class ChatRouteArguments {
  const ChatRouteArguments(this.controller, {this.isDemo = false});
  final MessagingController controller;
  final bool isDemo;
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.controller, this.isDemo = false});
  final MessagingController controller;
  final bool isDemo;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final TextEditingController _input;

  @override
  void initState() {
    super.initState();
    _input = TextEditingController(text: widget.controller.draft);
    widget.controller.addListener(_syncDraft);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.setReading(true);
    });
  }

  void _syncDraft() {
    final draft = widget.controller.draft;
    if (_input.text != draft) {
      _input.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncDraft);
    widget.controller.setReading(false);
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final messages = controller.messages.reversed.toList();
      return Scaffold(
        appBar: AppBar(
          title: const Text('SGT Car Rentals'),
          actions: [
            if (kDebugMode && widget.isDemo)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Chip(label: Text('DEMO')),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (controller.loading) ...[
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: const Text('Loading local conversation…'),
                ),
                const LinearProgressIndicator(),
              ],
              Expanded(
                child: ListView.builder(
                  key: const PageStorageKey('shop-chat-history'),
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: messages.length + 1,
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          children: [
                            const CircleAvatar(
                              child: Icon(
                                Icons.storefront,
                                semanticLabel: 'Rental shop avatar',
                              ),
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
                              const Text(
                                'Fictional development samples are active.',
                              ),
                            if (controller.loadFailed) ...[
                              ServiceAvailabilityNotice(
                                availability: controller.loadTimedOut
                                    ? ServiceAvailability.timedOut
                                    : ServiceAvailability
                                          .temporarilyUnavailable,
                                message: controller.loadTimedOut
                                    ? 'Local conversation loading timed out. Retry when ready.'
                                    : 'Local conversation could not be loaded.',
                              ),
                              TextButton(
                                onPressed: controller.load,
                                child: const Text('Retry loading'),
                              ),
                            ],
                            if (controller.available &&
                                messages.isEmpty &&
                                !controller.loading)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('No local messages yet'),
                              ),
                          ],
                        ),
                      );
                    }
                    return _MessageBubble(
                      message: messages[index],
                      controller: controller,
                    );
                  },
                ),
              ),
              if (controller.available)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Local only. No staff delivery.',
                      textAlign: TextAlign.center,
                    ),
                    if (controller.saveTimedOut)
                      const ServiceAvailabilityNotice(
                        availability: ServiceAvailability.timedOut,
                        message: 'Local save timed out. Your text is retained. Retry when ready.',
                        textAlign: TextAlign.center,
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('message-input'),
                              controller: _input,
                              onChanged: controller.setDraft,
                              minLines: 1,
                              maxLines: 3,
                              textCapitalization: TextCapitalization.sentences,
                              keyboardType: TextInputType.multiline,
                              decoration: const InputDecoration(
                                labelText: 'Message',
                                hintText: 'Write a local message',
                              ),
                            ),
                          ),
                          IconButton.filled(
                            tooltip: 'Save message locally',
                            onPressed:
                                controller.sending ||
                                    controller.loading ||
                                    controller.draft.trim().isEmpty
                                ? null
                                : controller.send,
                            icon: controller.sending
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.send),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.controller});
  final LocalMessage message;
  final MessagingController controller;

  @override
  Widget build(BuildContext context) {
    final customer = message.sender == MessageSender.customer;
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: customer ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        key: ValueKey(message.id),
        constraints: const BoxConstraints(maxWidth: 560),
        margin: EdgeInsets.only(
          bottom: 12,
          left: customer ? 24 : 0,
          right: customer ? 0 : 24,
        ),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: customer
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              customer ? 'You' : 'Shop sample (fictional)',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Text(message.text),
            Text(
              messageTime(message.createdAt),
              style: Theme.of(context).textTheme.labelSmall,
            ),
            if (customer)
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(switch (message.state) {
                  LocalSendState.sending => 'Saving locally…',
                  LocalSendState.saved => 'Saved locally',
                  LocalSendState.failed => 'Local save failed',
                }),
              ),
            if (message.state == LocalSendState.failed)
              TextButton(
                onPressed: controller.sending || !controller.available
                    ? null
                    : () => controller.retry(message.id),
                child: const Text('Retry local save'),
              ),
          ],
        ),
      ),
    );
  }
}
