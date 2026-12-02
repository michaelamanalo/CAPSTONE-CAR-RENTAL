import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/location/phone_location_service.dart';
import '../navigation_controller.dart';

/// Supply an independent provider per mounted tile layer, including in tests.
class MapTileProviderScope extends InheritedWidget {
  const MapTileProviderScope({
    super.key,
    required this.create,
    required super.child,
  });
  final TileProvider Function() create;
  static TileProvider createProvider(BuildContext context) =>
      _OwnedTileProvider(
        context
                .dependOnInheritedWidgetOfExactType<MapTileProviderScope>()
                ?.create() ??
            NetworkTileProvider(
              headers: {
                'User-Agent': 'G-FLEET/1.0 (com.example.g_fleet_mobile)',
              },
            ),
      );
  @override
  bool updateShouldNotify(MapTileProviderScope oldWidget) =>
      create != oldWidget.create;
}

/// Both lifecycle suspension and TileLayer teardown may close the same owner.
final class _OwnedTileProvider extends TileProvider {
  _OwnedTileProvider(this.delegate) : super(headers: delegate.headers);
  final TileProvider delegate;
  bool _closed = false;
  @override
  bool get supportsCancelLoading => delegate.supportsCancelLoading;
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      delegate.getImage(coordinates, options);
  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) => delegate.getImageWithCancelLoadingSupport(
    coordinates,
    options,
    cancelLoading,
  );
  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    delegate.dispose();
  }
}

class CurrentPhoneMap extends StatefulWidget {
  const CurrentPhoneMap({
    super.key,
    required this.controller,
    required this.active,
  });
  final NavigationController controller;
  final bool active;
  @override
  State<CurrentPhoneMap> createState() => _CurrentPhoneMapState();
}

class _CurrentPhoneMapState extends State<CurrentPhoneMap>
    with WidgetsBindingObserver {
  final _map = MapController();
  TileProvider? _tiles;
  PhoneLocationFix? _displayedFix;
  int _recenter = -1;
  bool _ready = false;
  bool _tileError = false;
  bool _errorScheduled = false;
  int _tileRevision = 0;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (!_foreground) return;
      // Hidden apps may stop rendering frames: close HTTP immediately.
      _tiles?.dispose();
      _tiles = null;
      _tileRevision++;
      _tileError = false;
      _errorScheduled = false;
      setState(() => _foreground = false);
    } else if (state == AppLifecycleState.resumed) {
      setState(() => _foreground = true);
    }
  }

  @override
  void didUpdateWidget(CurrentPhoneMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _tiles?.dispose();
      _tiles = null;
      _tileRevision++;
      _tileError = false;
      _errorScheduled = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _map.dispose();
    super.dispose();
  }

  PhoneLocationFix? get _phoneFix {
    final c = widget.controller;
    return c.hasFreshLocation && c.location.fix?.source == LocationSource.phone
        ? c.location.fix
        : null;
  }

  void _syncCamera() {
    if (!_ready || !widget.active || !_foreground) return;
    final fix = _phoneFix;
    final changed = !identical(fix, _displayedFix);
    final recenter = _recenter != widget.controller.recenterRevision;
    _displayedFix = fix;
    _recenter = widget.controller.recenterRevision;
    if (!changed && !recenter) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active || !_foreground) return;
      _map.move(
        fix == null ? const LatLng(0, 0) : LatLng(fix.latitude, fix.longitude),
        fix == null ? 2 : 15,
      );
    });
  }

  Future<void> _attribution() async {
    bool opened;
    try {
      opened = await launchUrl(
        Uri.parse('https://www.openstreetmap.org/copyright'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Open https://www.openstreetmap.org/copyright for map attribution and licensing.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncCamera();
    final fix = _phoneFix;
    final generation = _tileRevision;
    if (widget.active && _foreground) {
      _tiles ??= MapTileProviderScope.createProvider(context);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 300,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: fix == null
                    ? const LatLng(0, 0)
                    : LatLng(fix.latitude, fix.longitude),
                initialZoom: fix == null ? 2 : 15,
                minZoom: 2,
                maxZoom: 19,
                onMapReady: () {
                  _ready = true;
                  _displayedFix = null;
                  _syncCamera();
                },
              ),
              children: [
                if (widget.active && _foreground)
                  TileLayer(
                    key: ValueKey(_tileRevision),
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.g_fleet_mobile',
                    tileProvider: _tiles!,
                    maxNativeZoom: 19,
                    // Load only viewed tiles. Preserve the provider's HTTP-aware cache.
                    panBuffer: 0,
                    keepBuffer: 0,
                    errorTileCallback: (_, _, _) {
                      if (!_foreground ||
                          !widget.active ||
                          generation != _tileRevision ||
                          _tileError ||
                          _errorScheduled) {
                        return;
                      }
                      _errorScheduled = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _errorScheduled = false;
                        if (mounted &&
                            widget.active &&
                            _foreground &&
                            generation == _tileRevision) {
                          setState(() => _tileError = true);
                        }
                      });
                      WidgetsBinding.instance.ensureVisualUpdate();
                    },
                  ),
                if (fix != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(fix.latitude, fix.longitude),
                        width: 48,
                        height: 48,
                        child: Semantics(
                          label: 'Current phone location snapshot',
                          child: const Icon(
                            Icons.my_location,
                            size: 36,
                            color: Colors.blue,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _attribution,
            child: const Text('© OpenStreetMap contributors'),
          ),
        ),
        if (!widget.active)
          const Text('Map paused while this screen is not active.'),
        if (fix == null)
          const Text('Default world view — no current phone location.'),
        if (_tileError && widget.active) ...[
          const Text(
            'Map tiles unavailable. Check your connection or try again. Your location status is shown below.',
          ),
          TextButton(
            onPressed: () => setState(() {
              _tiles = MapTileProviderScope.createProvider(context);
              _tileRevision++;
              _tileError = false;
            }),
            child: const Text('Retry map tiles'),
          ),
        ],
      ],
    );
  }
}
