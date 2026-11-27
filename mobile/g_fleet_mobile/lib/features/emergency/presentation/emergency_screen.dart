import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/widgets/service_availability_notice.dart';

import '../../../core/location/location_preview.dart';
import '../../../core/location/location_actions.dart';
import '../domain/emergency_request.dart';
import 'emergency_controller.dart';

const localEmergencyNotice =
    'Local prototype only. No staff or emergency services are contacted. This app is not a replacement for contacting emergency services in a real emergency.';
const unavailableEmergencyNotice =
    'Emergency transmission is not configured for this customer identity. No request can be submitted to staff.';

final class EmergencyRouteArguments {
  const EmergencyRouteArguments(
    this.controller, {
    this.bookingReference,
    this.isDemo = false,
  });
  final EmergencyController controller;
  final String? bookingReference;
  final bool isDemo;
}

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({
    super.key,
    required this.controller,
    this.bookingReference,
    this.isDemo = false,
  });
  final EmergencyController controller;
  final String? bookingReference;
  final bool isDemo;
  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _description;
  bool _reviewing = false;
  @override
  void initState() {
    super.initState();
    if (widget.bookingReference != null) {
      widget.controller.associateBooking(widget.bookingReference);
    }
    _description = TextEditingController(text: widget.controller.description);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      widget.controller.cancelLocation();
    } else if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.cancelLocation(notify: false);
    _description.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    final c = widget.controller;
    if (_reviewing || !c.available || c.busy) return;
    _reviewing = true;
    FocusScope.of(context).unfocus();
    try {
      final prepared = await c.prepareLocation();
      if (!prepared || !mounted || !c.available) return;
      bool answered = false;
      void answer(BuildContext dialogContext, bool value) {
        if (answered) return;
        answered = true;
        Navigator.pop(dialogContext, value);
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Confirm local assistance request'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.category.label),
                if (c.description.isNotEmpty) Text(c.description),
                if (c.validatedBooking != null)
                  Text('Local mock booking: ${c.validatedBooking}'),
                LocationPreview(result: c.location),
                const Text(localEmergencyNotice),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => answer(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => answer(context, true),
              child: const Text('Save locally'),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) await c.save();
    } finally {
      _reviewing = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Emergency assistance'),
          actions: [
            if (kDebugMode && widget.isDemo)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Chip(label: Text('DEMO')),
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    const Icon(Icons.sos, size: 48),
                    const ServiceAvailabilityNotice(
                      availability: ServiceAvailability.localPrototype,
                      message: localEmergencyNotice,
                    ),
                    if (!c.available)
                      const ServiceAvailabilityNotice(
                        availability: ServiceAvailability.notConfigured,
                        message: unavailableEmergencyNotice,
                      ),
                    const Text(
                      'Provisional assistance categories for this demonstration.',
                    ),
                    DropdownButtonFormField<AssistanceCategory>(
                      initialValue: c.category,
                      isExpanded: true,
                      itemHeight: null,
                      isDense: false,
                      decoration: const InputDecoration(
                        labelText: 'Assistance category',
                      ),
                      items: AssistanceCategory.values
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value.label),
                            ),
                          )
                          .toList(),
                      onChanged: c.busy
                          ? null
                          : (value) {
                              if (value != null) c.setCategory(value);
                            },
                    ),
                    TextField(
                      key: const Key('emergency-description'),
                      controller: _description,
                      enabled: !c.busy,
                      minLines: 2,
                      maxLines: 5,
                      onChanged: c.setDescription,
                      decoration: const InputDecoration(
                        labelText: 'Incident description (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    Text(
                      c.validatedBooking == null
                          ? 'General assistance. No local booking associated.'
                          : 'Local mock booking: ${c.validatedBooking}. Not proof of an active rental.',
                    ),
                    LocationPreview(result: c.location),
                    LocationActions(
                      service: c.locationService,
                      result: c.location,
                      busy: c.busy || !c.active,
                      onRequest: c.prepareLocation,
                    ),
                    if (c.busy) const LinearProgressIndicator(),
                    if (c.saveTimedOut &&
                        c.state == LocalEmergencyState.localSaveFailed)
                      const ServiceAvailabilityNotice(
                        availability: ServiceAvailability.timedOut,
                        message: 'Local save timed out. Your preparation is retained; review and retry when ready.',
                      ),
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Text(switch (c.state) {
                        LocalEmergencyState.draft => 'Draft',
                        LocalEmergencyState.preparingLocation =>
                          'Preparing location',
                        LocalEmergencyState.savingLocally => 'Saving locally',
                        LocalEmergencyState.savedLocally =>
                          'Saved locally. No staff delivery.',
                        LocalEmergencyState.localSaveFailed =>
                          'Local save failed. Your details are retained.',
                      }),
                    ),
                    if (c.current != null)
                      Text('Local reference: ${c.current!.id}'),
                    FilledButton.icon(
                      onPressed:
                          !c.available ||
                              c.busy ||
                              c.state == LocalEmergencyState.savedLocally
                          ? null
                          : _review,
                      icon: const Icon(Icons.sos),
                      label: Text(
                        c.state == LocalEmergencyState.localSaveFailed
                            ? 'Review and retry local save'
                            : 'Review local assistance request',
                      ),
                    ),
                    if (c.state == LocalEmergencyState.savedLocally)
                      OutlinedButton(
                        onPressed: () {
                          c.newRequest();
                          _description.clear();
                        },
                        child: const Text('New local request'),
                      ),
                    if (c.developmentActive)
                      const Text(
                        'Fictional emergency development samples are active.',
                      ),
                    for (final request in c.requests.where((r) => r.seeded))
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Fictional development request: ${request.id}',
                              ),
                              Text(request.description),
                              Text(
                                'Local sample state: ${request.state.label}',
                              ),
                              if (request.fictionalAcknowledgment)
                                const Text(
                                  'Fictional staff acknowledgment sample. No real staff saw this request.',
                                ),
                            ],
                          ),
                        ),
                      ),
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
