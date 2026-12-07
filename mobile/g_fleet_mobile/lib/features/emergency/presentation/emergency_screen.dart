import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/references/reference_label.dart';
import '../../bookings/presentation/booking_scope.dart';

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
  bool _started = false;
  bool _selected = false;
  bool _reviewing = false;
  int _flowRevision = 0;

  @override
  void initState() {
    super.initState();
    if (widget.bookingReference != null) {
      widget.controller.associateBooking(widget.bookingReference);
    }
    _description = TextEditingController(text: widget.controller.description);
    _started = widget.controller.current != null;
    _selected = _started;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _flowRevision++;
      widget.controller.cancelLocation();
    } else if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _flowRevision++;
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.cancelLocation(notify: false);
    _description.dispose();
    super.dispose();
  }

  bool _valid(int revision) =>
      mounted && revision == _flowRevision && widget.controller.available;

  Future<void> _start() async {
    final c = widget.controller;
    if (_reviewing || c.busy || !c.available) return;
    final revision = ++_flowRevision;
    _reviewing = true;
    try {
      final prepared = await c.prepareLocation();
      if (!prepared ||
          !mounted ||
          !_valid(revision) ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      setState(() {
        _started = true;
        _selected = false;
      });
    } finally {
      _reviewing = false;
    }
  }

  Future<void> _review() async {
    final c = widget.controller;
    if (_reviewing || !c.available || c.busy || !_selected) return;
    final revision = _flowRevision;
    _reviewing = true;
    FocusScope.of(context).unfocus();
    try {
      bool answered = false;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          void answer(bool value) {
            if (answered ||
                !dialogContext.mounted ||
                ModalRoute.of(dialogContext)?.isCurrent != true) {
              return;
            }
            answered = true;
            Navigator.pop(dialogContext, value && _valid(revision));
          }

          return AlertDialog(
            scrollable: true,
            title: const Text('Confirm emergency assistance'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.category.label),
                if (c.description.isNotEmpty) Text(c.description),
                if (c.validatedBooking != null)
                  ReferenceLabel(
                    label: 'Booking reference',
                    value: context
                        .getInheritedWidgetOfExactType<BookingScope>()
                        ?.notifier
                        ?.findById(c.validatedBooking!)
                        ?.referenceId,
                    local: true,
                    copyLabel: 'Copy booking reference',
                  ),
                LocationPreview(result: c.location),
                const Text(localEmergencyNotice),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => answer(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => answer(true),
                child: const Text('Save locally'),
              ),
            ],
          );
        },
      );
      if (confirmed == true &&
          mounted &&
          _valid(revision) &&
          ModalRoute.of(context)?.isCurrent == true) {
        await c.save();
      }
    } finally {
      _reviewing = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final frozenRetry = c.saveTimedOut && c.current != null;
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
                    const ServiceAvailabilityNotice(
                      availability: ServiceAvailability.localPrototype,
                      message: localEmergencyNotice,
                    ),
                    if (!c.available)
                      const ServiceAvailabilityNotice(
                        availability: ServiceAvailability.notConfigured,
                        message: unavailableEmergencyNotice,
                      ),
                    if (!_started) ...[
                      Text(
                        'Request emergency assistance',
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      FilledButton(
                        key: const Key('sos-start'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red.shade800,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(144),
                        ),
                        onPressed: !c.available || c.busy ? null : _start,
                        child: const Text(
                          'SOS',
                          style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Text(
                        'Tap SOS to attempt one foreground phone location snapshot, then choose what happened. Location is optional.',
                      ),
                    ] else if (c.state != LocalEmergencyState.savedLocally) ...[
                      Text(
                        'What happened?',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      if (!frozenRetry)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final category
                                in AssistanceCategory.values.where(
                                  (v) => v != AssistanceCategory.roadside,
                                ))
                              ChoiceChip(
                                label: Text(category.label),
                                selected: _selected && c.category == category,
                                onSelected: c.busy
                                    ? null
                                    : (_) {
                                        c.setCategory(category);
                                        setState(() => _selected = true);
                                      },
                              ),
                          ],
                        )
                      else
                        Text(c.category.label),
                      if (_selected)
                        TextField(
                          key: const Key('emergency-description'),
                          controller: _description,
                          enabled: !c.busy && !frozenRetry,
                          minLines: 2,
                          maxLines: 5,
                          onChanged: c.setDescription,
                          decoration: const InputDecoration(
                            labelText: 'Incident description (optional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      LocationPreview(result: c.location),
                      if (!frozenRetry)
                        LocationActions(
                          service: c.locationService,
                          result: c.location,
                          busy: c.busy || !c.active,
                          onRequest: c.prepareLocation,
                        ),
                      if (frozenRetry)
                        const Text(
                          'The previous save timed out. Retry the same snapshot to avoid duplicates, or start a new request.',
                        ),
                      FilledButton(
                        onPressed: !c.available || c.busy || !_selected
                            ? null
                            : _review,
                        child: Text(
                          c.state == LocalEmergencyState.localSaveFailed
                              ? 'Review and retry local save'
                              : 'Review request',
                        ),
                      ),
                    ],
                    if (c.validatedBooking != null) ...[
                      ReferenceLabel(
                        label: 'Booking reference',
                        value: context
                            .getInheritedWidgetOfExactType<BookingScope>()
                            ?.notifier
                            ?.findById(c.validatedBooking!)
                            ?.referenceId,
                        local: true,
                        copyLabel: 'Copy booking reference',
                      ),
                      const Text('Not proof of an active rental.'),
                    ],
                    if (c.busy) const LinearProgressIndicator(),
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
                      ReferenceLabel(
                        label: 'SOS reference',
                        value: c.current!.referenceId,
                        local: c.current!.isLocal,
                        copyLabel: 'Copy SOS reference',
                      ),
                    if (c.state == LocalEmergencyState.savedLocally ||
                        frozenRetry)
                      OutlinedButton(
                        onPressed: c.busy
                            ? null
                            : () {
                                c.newRequest();
                                _description.clear();
                                setState(() {
                                  _started = false;
                                  _selected = false;
                                });
                              },
                        child: const Text('New request'),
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
                              ReferenceLabel(
                                label: 'Fictional SOS reference',
                                value: request.referenceId,
                                local: true,
                                copyLabel: 'Copy SOS reference',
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
