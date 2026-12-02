import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

/// Replace this widget with a configured provider; geometry has no geographic meaning.
class IllustrativeMap extends StatelessWidget {
  const IllustrativeMap({
    super.key,
    required this.showLocation,
    required this.showDestination,
    required this.showRoute,
  });
  final bool showLocation, showDestination, showRoute;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Illustrative map. Does not represent phone coordinates.',
    child: Container(
      height: 200,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _Roads(
                Theme.of(context).colorScheme.outlineVariant,
                Theme.of(context).colorScheme.primary,
                showRoute,
              ),
            ),
          ),
          if (showLocation)
            const Positioned(
              left: 30,
              bottom: 30,
              child: Icon(Icons.my_location),
            ),
          if (showDestination)
            const Positioned(right: 36, top: 30, child: Icon(Icons.flag)),
          const Positioned(
            left: 12,
            right: 12,
            bottom: 4,
            child: Text(
              'Illustration only; markers are symbolic',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Roads extends CustomPainter {
  _Roads(this.road, this.route, this.showRoute);
  final Color road, route;
  final bool showRoute;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = road
      ..strokeWidth = 12;
    canvas.drawLine(
      Offset(0, size.height * .4),
      Offset(size.width, size.height * .4),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * .5, 0),
      Offset(size.width * .5, size.height),
      paint,
    );
    if (showRoute) {
      paint
        ..color = route
        ..strokeWidth = 4;
      canvas.drawLine(
        Offset(40, size.height - 50),
        Offset(size.width - 45, 45),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Roads old) =>
      old.road != road || old.route != route || old.showRoute != showRoute;
}
