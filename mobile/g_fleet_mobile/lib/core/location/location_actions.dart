import 'package:flutter/material.dart';

import 'phone_location_service.dart';

/// User-triggered permission/settings actions; never acquires on build or resume.
class LocationActions extends StatefulWidget {
  const LocationActions({
    super.key,
    required this.service,
    required this.result,
    required this.busy,
    required this.onRequest,
  });
  final PhoneLocationService service;
  final PhoneLocationResult result;
  final bool busy;
  final Future<bool> Function() onRequest;

  @override
  State<LocationActions> createState() => _LocationActionsState();
}

class _LocationActionsState extends State<LocationActions> {
  bool _openingSettings = false;
  String? _settingsNotice;

  Future<void> _settings(bool device) async {
    if (_openingSettings) return;
    setState(() => _openingSettings = true);
    bool opened;
    try {
      opened = await (device
          ? widget.service.openLocationSettings()
          : widget.service.openAppSettings());
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    setState(() {
      _openingSettings = false;
      _settingsNotice = opened
          ? 'After returning, tap Use my location to check again. No automatic capture.'
          : 'Settings could not be opened. Open Android Settings manually, then retry.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.result.status;
    final denied =
        status == PhoneLocationStatus.permissionDenied ||
        status == PhoneLocationStatus.permissionPermanentlyDenied;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Use my location requests one foreground phone snapshot. Android may '
          'ask for permission. No background tracking. SOS records stay in this '
          'local visit. Maps request visible tiles from OpenStreetMap, exposing '
          'your IP and the viewed map area. Location is optional.',
        ),
        OutlinedButton.icon(
          onPressed: widget.busy ? null : () => widget.onRequest(),
          icon: const Icon(Icons.my_location),
          label: const Text('Use my location'),
        ),
        if (denied)
          TextButton(
            onPressed: _openingSettings ? null : () => _settings(false),
            child: const Text('Open app settings'),
          ),
        if (status == PhoneLocationStatus.servicesDisabled)
          TextButton(
            onPressed: _openingSettings ? null : () => _settings(true),
            child: const Text('Open location settings'),
          ),
        if (_settingsNotice != null) Text(_settingsNotice!),
      ],
    );
  }
}
