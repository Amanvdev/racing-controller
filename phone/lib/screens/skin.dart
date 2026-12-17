import 'package:flutter/material.dart';

/// Shared "hardware" look: metal bevels, carbon weave, glowing LEDs.

const accentCyan = Color(0xFF4FC3F7);
const ledOff = Color(0xFF1A2026);

const _bezel = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFF1F5F8), Color(0xFF8E99A3), Color(0xFF353C44), Color(0xFFA5AFB8), Color(0xFF444C55)],
  stops: [0, 0.22, 0.5, 0.78, 1],
);

// Light comes from the opposite corner while the part is pressed in.
const _bezelPressed = LinearGradient(
  begin: Alignment.bottomRight,
  end: Alignment.topLeft,
  colors: [Color(0xFF9AA5AF), Color(0xFF5A646E), Color(0xFF2A3036), Color(0xFF6B7681), Color(0xFF30363D)],
  stops: [0, 0.22, 0.5, 0.78, 1],
);

/// Metal-rimmed part with a dark face, a thin glow line inside the rim and a
/// drop shadow; it sinks and lights up while [pressed].
class Bevel extends StatelessWidget {
  const Bevel({
    super.key,
    required this.radius,
    required this.glow,
    required this.child,
    this.pressed = false,
    this.rim = 3.5,
  });

  final double radius;
  final Color glow;
  final bool pressed;
  final double rim;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final inner = radius - rim;
    return Container(
      padding: EdgeInsets.all(rim),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: pressed ? _bezelPressed : _bezel,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.75),
              blurRadius: pressed ? 4 : 12,
              offset: Offset(0, pressed ? 1 : 5)),
          BoxShadow(color: glow.withValues(alpha: pressed ? 0.6 : 0.22), blurRadius: pressed ? 22 : 12),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(inner),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: pressed
                  ? [const Color(0xFF0D1115), Color.lerp(const Color(0xFF12161B), glow, 0.3)!]
                  : const [Color(0xFF2B333B), Color(0xFF12161B)],
            ),
          ),
          child: CustomPaint(
            foregroundPainter: _InnerBevelPainter(inner, glow, pressed),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _InnerBevelPainter extends CustomPainter {
  const _InnerBevelPainter(this.radius, this.glow, this.pressed);

  final double radius;
  final Color glow;
  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Machined edge: light on the top-left, shadow on the bottom-right.
    canvas.drawRRect(
        RRect.fromRectAndRadius(rect.deflate(0.75), Radius.circular(radius)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: pressed ? 0.06 : 0.3),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.6),
            ],
          ).createShader(rect));
    // Thin lit line just inside the rim.
    final g = RRect.fromRectAndRadius(rect.deflate(3.5), Radius.circular(radius > 4 ? radius - 3 : 2));
    canvas.drawRRect(
        g,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = glow.withValues(alpha: pressed ? 0.5 : 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawRRect(
        g,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = glow.withValues(alpha: pressed ? 1 : 0.8));
  }

  @override
  bool shouldRepaint(_InnerBevelPainter old) =>
      old.pressed != pressed || old.glow != glow || old.radius != radius;
}

/// A small push button in the bevel style (top bar). Reacts on pointer-down.
class BevelButton extends StatefulWidget {
  const BevelButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.label,
    this.radius = 10,
    this.glow = accentCyan,
  });

  final VoidCallback onPressed;
  final Widget child;
  final String? label;
  final double radius;
  final Color glow;

  @override
  State<BevelButton> createState() => _BevelButtonState();
}

class _BevelButtonState extends State<BevelButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) {
          setState(() => _down = false);
          widget.onPressed();
        },
        onPointerCancel: (_) => setState(() => _down = false),
        child: Bevel(
          radius: widget.radius,
          rim: 2.5,
          glow: widget.glow,
          pressed: _down,
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}

/// Carbon-fibre weave: a fine two-tone checker.
class CarbonPainter extends CustomPainter {
  const CarbonPainter({this.cell = 3.0, this.strength = 0.75});

  final double cell;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final light = Paint()..color = Colors.white.withValues(alpha: 0.05 * strength);
    final dark = Paint()..color = Colors.black.withValues(alpha: 0.22 * strength);
    var j = 0;
    for (var y = 0.0; y < size.height; y += cell, j++) {
      var i = 0;
      for (var x = 0.0; x < size.width; x += cell, i++) {
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), (i + j).isEven ? light : dark);
      }
    }
  }

  @override
  bool shouldRepaint(CarbonPainter old) => old.cell != cell || old.strength != strength;
}

/// Row or column of LED segments; lit ones glow. Segment 0 is the left end
/// (row) or the bottom (column).
class LedStripPainter extends CustomPainter {
  const LedStripPainter({
    required this.count,
    required this.lit,
    required this.colorFor,
    this.vertical = false,
    this.gap = 3.0,
  });

  final int count;
  final int lit;
  final Color Function(int index) colorFor;
  final bool vertical;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final len = vertical ? size.height : size.width;
    final seg = (len - gap * (count - 1)) / count;
    for (var i = 0; i < count; i++) {
      final start = i * (seg + gap);
      final rect = vertical
          ? Rect.fromLTWH(0, size.height - start - seg, size.width, seg)
          : Rect.fromLTWH(start, 0, seg, size.height);
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(2));
      if (i < lit) {
        final c = colorFor(i);
        canvas.drawRRect(
            rr.inflate(1),
            Paint()
              ..color = c.withValues(alpha: 0.7)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
        canvas.drawRRect(rr, Paint()..color = c);
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                vertical
                    ? Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height * 0.4)
                    : Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height * 0.4),
                const Radius.circular(2)),
            Paint()..color = Colors.white.withValues(alpha: 0.45));
      } else {
        canvas.drawRRect(rr, Paint()..color = ledOff);
        canvas.drawRRect(
            rr.deflate(0.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = Colors.black.withValues(alpha: 0.6));
      }
    }
  }

  @override
  bool shouldRepaint(LedStripPainter old) =>
      old.lit != lit || old.count != count || old.vertical != vertical;
}

/// Soft curved reflection across the top-left of a glass or glossy part.
class Sheen extends StatelessWidget {
  const Sheen({super.key, this.strength = 0.13});

  final double strength;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: const Alignment(0.2, 0.2),
            colors: [Colors.white.withValues(alpha: strength), Colors.transparent],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
