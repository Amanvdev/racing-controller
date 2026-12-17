import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../input_controller.dart';
import 'skin.dart' show accentCyan;

/// Steering wheel that turns with the phone's tilt, with its caption beside it.
/// Shows a warning instead when the tilt sensor failed.
class SteeringIndicator extends StatelessWidget {
  const SteeringIndicator({
    super.key,
    required this.input,
    required this.sensorFailed,
  });

  final InputController input;
  final bool sensorFailed;

  @override
  Widget build(BuildContext context) {
    if (sensorFailed) {
      return const Text(
        'Tilt sensor unavailable: steering will not work.',
        style: TextStyle(color: Colors.orange, fontSize: 12),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          ValueListenableBuilder<double>(
            valueListenable: input.steerView,
            builder: (context, v, _) => Transform.rotate(
              angle: v * math.pi / 2, // quarter turn at full lock
              child: const RepaintBoundary(
                child: CustomPaint(size: Size(78, 78), painter: WheelPainter()),
              ),
            ),
          ),
          const Text(
            'GYRO STEERING ACTIVE',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 10,
              letterSpacing: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// A flat-bottomed leather racing wheel: stitched grip, metal spokes, centre
/// marker at the top. Drawn in a 100 x 100 box scaled to fit.
class WheelPainter extends CustomPainter {
  const WheelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 100);

    Path flat(double r, double bottom) => Path.combine(
      PathOperation.intersect,
      Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)),
      Path()..addRect(Rect.fromLTRB(-60, -60, 60, bottom)),
    );
    final outer = flat(47, 39);
    final inner = flat(35, 28);
    final ring = Path.combine(PathOperation.difference, outer, inner);

    // Cast shadow.
    canvas.drawPath(
      ring.shift(const Offset(1.5, 3.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.7)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // Leather grip: dark with glints, lit from the top left.
    canvas.drawPath(
      ring,
      Paint()
        ..shader = const SweepGradient(
          transform: GradientRotation(-math.pi / 3),
          colors: [
            Color(0xFF3B434B),
            Color(0xFF14181C),
            Color(0xFF2A3037),
            Color(0xFF0F1215),
            Color(0xFF353D44),
            Color(0xFF3B434B),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 47)),
    );
    // Soft specular along the upper left, and a dark inner edge.
    canvas.save();
    canvas.clipPath(ring);
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: 43),
      math.pi * 0.95,
      math.pi * 0.55,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
    );
    canvas.drawPath(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.black.withValues(alpha: 0.6),
    );
    canvas.restore();
    canvas.drawPath(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    // Stitching along the middle of the grip.
    final stitch = Paint()
      ..color = const Color(0xFFAEB8C0).withValues(alpha: 0.85)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    for (var deg = 0; deg < 360; deg += 7) {
      final a = deg * math.pi / 180;
      final p = Offset(math.cos(a), math.sin(a)) * 41;
      if (p.dy > 24) continue; // the flat bottom
      canvas.drawCircle(p, 0.55, stitch);
    }

    // Top centre marker.
    final mark = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-2.4, -46, 2.4, -36),
      const Radius.circular(1.5),
    );
    canvas.drawRRect(
      mark,
      Paint()
        ..color = accentCyan.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawRRect(mark, Paint()..color = accentCyan);

    // Spokes: left, right and bottom, brushed metal.
    void spoke(Offset to, double w) {
      canvas.drawLine(
        Offset.zero + const Offset(0.8, 1.8),
        to + const Offset(0.8, 1.8),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.55)
          ..strokeWidth = w + 1
          ..strokeCap = StrokeCap.butt
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
      );
      canvas.drawLine(
        Offset.zero,
        to,
        Paint()
          ..color = const Color(0xFF15191D)
          ..strokeWidth = w + 2
          ..strokeCap = StrokeCap.butt,
      );
      canvas.drawLine(
        Offset.zero,
        to,
        Paint()
          ..strokeWidth = w
          ..strokeCap = StrokeCap.butt
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF8D98A2), Color(0xFF4A535C), Color(0xFF2B3137)],
          ).createShader(Rect.fromPoints(Offset.zero, to).inflate(w)),
      );
    }

    spoke(const Offset(-36, 7), 9);
    spoke(const Offset(36, 7), 9);
    spoke(const Offset(0, 28), 8);

    // Hub: metal rim around a dark centre with a cyan ring.
    final hub = Rect.fromCircle(center: Offset.zero, radius: 15);
    canvas.drawCircle(
      const Offset(0.5, 2),
      15,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
    );
    canvas.drawCircle(
      Offset.zero,
      15,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.4, -0.5),
          colors: [Color(0xFFE4EAEF), Color(0xFF7C8791), Color(0xFF262C32)],
        ).createShader(hub),
    );
    canvas.drawCircle(
      Offset.zero,
      11.5,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFF2A3138), Color(0xFF0B0E11)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 11.5)),
    );
    canvas.drawCircle(
      Offset.zero,
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = accentCyan.withValues(alpha: 0.9),
    );
    canvas.drawCircle(Offset.zero, 2.2, Paint()..color = accentCyan);
    canvas.restore();
  }

  @override
  bool shouldRepaint(WheelPainter old) => false;
}
