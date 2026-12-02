import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

/// Text branding only; no official logo asset is supplied with this project.
class AutomotiveBrand extends StatelessWidget {
  const AutomotiveBrand({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'G-FLEET',
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 1.6),
      ),
      const SizedBox(height: 4),
      Text(
        'SGT CAR RENTALS',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w900,
          letterSpacing: .6,
        ),
      ),
    ],
  );
}

/// Corner roads stay behind the scrollable content and never receive input.
class AutomotiveEntry extends StatelessWidget {
  const AutomotiveEntry({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: CustomPaint(
              painter: _CornerRoads(
                Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF283747)
                    : AppTheme.navy,
              ),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

class _CornerRoads extends CustomPainter {
  const _CornerRoads(this.roadColor);

  final Color roadColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Small cropped arcs leave the central reading and interaction area clear.
    final radius = math.min(size.width * .34, 150.0);
    for (final center in [
      Offset(-radius * .5, 6),
      Offset(size.width + radius * .5, size.height - 6),
    ]) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = roadColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 36,
      );
      final lane = Paint()
        ..color = AppTheme.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (var angle = 0.0; angle < math.pi * 2; angle += .28) {
        canvas.drawArc(rect, angle, .13, false, lane);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CornerRoads oldDelegate) =>
      oldDelegate.roadColor != roadColor;
}
