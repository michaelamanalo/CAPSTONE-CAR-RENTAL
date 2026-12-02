import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:g_fleet_mobile/features/navigation/presentation/widgets/current_phone_map.dart';

class MemoryTileProvider extends TileProvider {
  bool disposed = false;
  int disposals = 0;
  int requests = 0;
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    requests++;
    return MemoryImage(TileProvider.transparentImage);
  }

  @override
  Future<void> dispose() async {
    disposals++;
    disposed = true;
    super.dispose();
  }
}

Future<void> pumpMapWidget(WidgetTester tester, Widget widget) =>
    tester.pumpWidget(
      MapTileProviderScope(create: MemoryTileProvider.new, child: widget),
    );
