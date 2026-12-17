import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../input_controller.dart';
import 'skin.dart';

export 'skin.dart' show accentCyan;

/// Height of the top bar drawn by the drive screen; the pedals start just below it.
const topBarHeight = 36.0;
const pedalWidth = 100.0;

/// Top share of a pedal (the rubber tread pad in the artwork) that counts as
/// full pedal. The finger slides from the bottom edge (0) to the bottom of the
/// pad (full).
const pedalMaxZone = 0.33;

/// Responds on pointer-down (no tap-gesture delay) and always releases on
/// up or cancel, so a control can never stay stuck. The finger's height in the
/// area is its level (bottom 0, full at the bottom of the pedal's tread pad,
/// see [pedalMaxZone]); pedals use it as analog input, and a finger that slides
/// outside the area keeps its (clamped) level.
class _HoldArea extends StatelessWidget {
  const _HoldArea({
    required this.input,
    required this.control,
    required this.builder,
  });

  final InputController input;
  final Control control;
  final Widget Function(BuildContext context, bool held) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      double level(PointerEvent e) =>
          (1 - e.localPosition.dy / box.maxHeight) / (1 - pedalMaxZone);
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => input.press(control, e.pointer, level(e)),
        onPointerMove: (e) => input.move(e.pointer, level(e)),
        onPointerUp: (e) => input.release(e.pointer),
        onPointerCancel: (e) => input.release(e.pointer),
        child: ListenableBuilder(
          listenable: input,
          builder: (context, _) => builder(context, input.isHeld(control)),
        ),
      );
    });
  }
}

/// A pedal picture and where its (blank) LED meter sits in it, in picture pixels.
class _PedalArt {
  const _PedalArt({
    required this.asset,
    required this.w,
    required this.h,
    required this.barX0,
    required this.barX1,
    required this.barTop,
    required this.barBottom,
    required this.bars,
    required this.litLow,
    required this.litHigh,
  });

  final String asset;
  final double w, h;
  final double barX0, barX1, barTop, barBottom;
  final int bars;
  final Color litLow, litHigh;
  double get aspect => w / h;
}

const _brakeArt = _PedalArt(
  asset: 'assets/skin/brake.png',
  w: 371,
  h: 1338,
  barX0: 270,
  barX1: 308,
  barTop: 492,
  barBottom: 1246,
  bars: 45,
  litLow: Color(0xFFFF2A2A),
  litHigh: Color(0xFFFF8A80),
);

const _accelArt = _PedalArt(
  asset: 'assets/skin/accel.png',
  w: 354,
  h: 1270,
  barX0: 258,
  barX1: 294,
  barTop: 463,
  barBottom: 1245,
  bars: 47,
  litLow: Color(0xFF2EE59D),
  litHigh: Color(0xFFA7FFDD),
);

/// Lights the meter bars from the bottom, in picture pixels scaled to fit.
class _MeterPainter extends CustomPainter {
  const _MeterPainter(this.art, this.level);

  final _PedalArt art;
  final double level;

  @override
  void paint(Canvas canvas, Size size) {
    final lit = (level * art.bars).ceil().clamp(0, art.bars);
    if (lit == 0) return;
    final k = size.width / art.w;
    final pitch = (art.barBottom - art.barTop) / art.bars;
    final barH = pitch * 0.62;
    final x0 = art.barX0 * k, x1 = art.barX1 * k;
    // One soft glow behind the whole lit stack.
    final top = (art.barBottom - lit * pitch) * k, bottom = art.barBottom * k;
    canvas.drawRect(
        Rect.fromLTRB(x0 - 2 * k, top, x1 + 2 * k, bottom),
        Paint()
          ..color = art.litLow.withValues(alpha: 0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * k));
    for (var i = 0; i < lit; i++) {
      final yBottom = (art.barBottom - i * pitch) * k;
      final t = i / art.bars;
      canvas.drawRect(
          Rect.fromLTRB(x0, yBottom - barH * k, x1, yBottom),
          Paint()..color = Color.lerp(art.litHigh, art.litLow, t * 0.6 + 0.2)!);
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) => old.level != level;
}

/// Tall analog pedal. Fills the height its parent gives it; the picture keeps
/// its proportions and is centred.
class PedalButton extends StatelessWidget {
  const PedalButton({
    super.key,
    required this.input,
    required this.control,
    required this.label,
    required this.color,
  });

  final InputController input;
  final Control control;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final art = control == Control.throttle ? _accelArt : _brakeArt;
    return SizedBox(
      width: pedalWidth,
      child: _HoldArea(
        input: input,
        control: control,
        builder: (context, held) {
          final level = control == Control.throttle ? input.state.throttle : input.state.brake;
          return LayoutBuilder(builder: (context, box) {
            final aw = math.min(box.maxWidth, box.maxHeight * art.aspect);
            final ah = aw / art.aspect;
            final m = 1 + 0.35 * level; // brightens as it is pressed
            return Semantics(
              label: label,
              child: Stack(children: [
                Positioned(
                  left: (box.maxWidth - aw) / 2,
                  top: (box.maxHeight - ah) / 2,
                  width: aw,
                  height: ah,
                  child: Transform.scale(
                    scale: held ? 0.985 : 1,
                    child: Stack(fit: StackFit.expand, children: [
                      ColorFiltered(
                        colorFilter: ColorFilter.matrix(
                            [m, 0, 0, 0, 0, 0, m, 0, 0, 0, 0, 0, m, 0, 0, 0, 0, 0, 1, 0]),
                        child: Image.asset(art.asset,
                            fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                      ),
                      CustomPaint(painter: _MeterPainter(art, level)),
                    ]),
                  ),
                ),
              ]),
            );
          });
        },
      ),
    );
  }
}

/// A button that is a picture; sinks and glows while held.
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.input,
    required this.control,
    required this.width,
    required this.height,
    required this.asset,
    required this.label,
    this.glow = accentCyan,
  });

  final InputController input;
  final Control control;
  final double width;
  final double height;
  final String asset;
  final String label;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: _HoldArea(
        input: input,
        control: control,
        builder: (context, held) => Semantics(
          label: label,
          child: Stack(alignment: Alignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 60),
              margin: EdgeInsets.all(held ? 3 : 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: held
                    ? [BoxShadow(color: glow.withValues(alpha: 0.75), blurRadius: 14, spreadRadius: 1)]
                    : null,
              ),
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(
                    held ? const Color(0x33000000) : Colors.transparent, BlendMode.srcATop),
                child: Image.asset(asset, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Reference layout: gear buttons and handbrake on the left, brake and
/// accelerator tall on the right running up to the top bar.
class DriveControls extends StatelessWidget {
  const DriveControls({super.key, required this.input});

  final InputController input;

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFFF4B4B);
    return Stack(
      children: [
        Positioned(
          right: 16,
          top: topBarHeight + 8,
          bottom: 12,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              PedalButton(
                  key: const Key('brake'),
                  input: input,
                  control: Control.brake,
                  label: 'BRAKE',
                  color: red),
              PedalButton(
                  key: const Key('throttle'),
                  input: input,
                  control: Control.throttle,
                  label: 'ACCELERATOR',
                  color: const Color(0xFF2EE59D)),
            ],
          ),
        ),
        Positioned(
          left: 16,
          bottom: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              ActionButton(
                key: const Key('shiftUp'),
                input: input,
                control: Control.shiftUp,
                width: 104,
                height: 64,
                asset: 'assets/skin/up.png',
                label: 'Gear up',
              ),
              ActionButton(
                key: const Key('shiftDown'),
                input: input,
                control: Control.shiftDown,
                width: 104,
                height: 64,
                asset: 'assets/skin/down.png',
                label: 'Gear down',
              ),
              const SizedBox(height: 4),
              ActionButton(
                key: const Key('handbrake'),
                input: input,
                control: Control.handbrake,
                width: 250,
                height: 52,
                asset: 'assets/skin/handbrake.png',
                label: 'Handbrake',
                glow: red,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
