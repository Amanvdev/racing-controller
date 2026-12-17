import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../dashboard_sim.dart';
import '../input_controller.dart';
import '../protocol.dart';
import 'skin.dart' show accentCyan;

const _tickMs = 33;
const _tachSize = 128.0;

// The panel artwork is 887 x 639 pixels; positions below are in those pixels.
const _panelW = 178.0;
const _pw = 887.0;
const _panelH = _panelW * 639 / _pw;
const _k = _panelW / _pw;

/// Tachometer, speed / gear readout, shift lights and fuel bar from the
/// artwork, driven by [DashboardSim] (simulated, not game data).
class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.input});

  final InputController input;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final _sim = DashboardSim();
  late final Timer _timer;
  int _lastButtons = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: _tickMs), (_) => _tick());
  }

  void _tick() {
    final s = widget.input.state;
    final pressed = s.buttons & ~_lastButtons; // rising edges only
    _lastButtons = s.buttons;
    if (pressed & Buttons.shiftUp != 0) _sim.shiftUp();
    if (pressed & Buttons.shiftDown != 0) _sim.shiftDown();
    _sim.step(_tickMs / 1000,
        throttle: s.throttle,
        brake: s.brake,
        handbrake: s.buttons & Buttons.handbrake != 0);
    setState(() {});
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: 8,
          children: [
            SizedBox(
              width: _tachSize,
              height: _tachSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset('assets/skin/tach.png', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                  CustomPaint(painter: _NeedlePainter(_sim.rpmK)),
                ],
              ),
            ),
            _Panel(sim: _sim, throttle: widget.input.state.throttle),
          ],
        ),
      ],
    );
  }
}

/// Keeps what lies inside a wedge from [center], so a lit overlay can sweep
/// along a curved LED bar as the value rises.
class _WedgeClipper extends CustomClipper<Path> {
  const _WedgeClipper(this.center, this.startDeg, this.sweepDeg);

  final Offset center;
  final double startDeg, sweepDeg;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(center.dx, center.dy)
    ..arcTo(Rect.fromCircle(center: center, radius: 2000), startDeg * math.pi / 180,
        sweepDeg * math.pi / 180, false)
    ..close();

  @override
  bool shouldReclip(_WedgeClipper old) => old.sweepDeg != sweepDeg;
}

class _FuelPainter extends CustomPainter {
  const _FuelPainter(this.fuel);

  final double fuel;

  @override
  void paint(Canvas canvas, Size size) {
    final lit = (fuel * 10 - 1e-9).ceil().clamp(0, 10);
    final low = fuel < 0.2;
    for (var i = 0; i < lit; i++) {
      final r = RRect.fromRectAndRadius(
          Rect.fromLTWH((223.5 + 29 * i) * _k, 547 * _k, 25.5 * _k, 33 * _k), Radius.circular(3 * _k));
      canvas.drawRRect(
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: low
                  ? const [Color(0xFFFFC27A), Color(0xFFE08A2E)]
                  : const [Color(0xFFEAFBFF), Color(0xFFB4DBEA)],
            ).createShader(r.outerRect));
    }
  }

  @override
  bool shouldRepaint(_FuelPainter old) => old.fuel != fuel;
}

class _Panel extends StatelessWidget {
  const _Panel({required this.sim, required this.throttle});

  final DashboardSim sim;
  final double throttle;

  Widget _digits(String text, double cx, double cy, double size, Key key) {
    const w = 130.0, h = 70.0;
    return Positioned(
      left: cx * _k - w / 2,
      top: cy * _k - h / 2,
      width: w,
      height: h,
      child: Center(
        child: Text(text,
            key: key,
            style: TextStyle(
              fontSize: size,
              height: 1,
              fontWeight: FontWeight.w700,
              color: const Color(0xFFE6F7FC),
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: const [Shadow(color: Color(0xAA4FC3F7), blurRadius: 9)],
            )),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Quantised so the lit bars step like LEDs.
    double q(double v) => (v.clamp(0.0, 1.0) * 40).round() / 40;
    final shift = q(sim.rpmK / DashboardSim.redlineRpmK);
    return SizedBox(
      width: _panelW,
      height: _panelH,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/skin/panel.png', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
          ClipPath(
            clipper: _WedgeClipper(Offset(600 * _k, 480 * _k), 176, 110 * shift),
            child: Image.asset('assets/skin/arc_lit.png', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
          ),
          ClipPath(
            clipper: _WedgeClipper(Offset(830 * _k, 610 * _k), 176, 104 * q(throttle)),
            child: Image.asset('assets/skin/turbo_lit.png', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
          ),
          CustomPaint(key: const Key('fuel'), painter: _FuelPainter(sim.fuel)),
          _digits('${sim.speedKmh.round()}', 440, 300, 218 * _k, const Key('speed')),
          _digits('${sim.gear}', 748, 300, 168 * _k, const Key('gear')),
        ],
      ),
    );
  }
}

/// Dial angle for a reading in thousands of rpm: 0 at lower left, 9 at lower
/// right, 270 degrees between.
double _dialAngle(double rpmK) => (135 + 270 * rpmK / 9) * math.pi / 180;

/// Needle drawn over the dial picture (which has none). Sizes are the picture's
/// own needle: 366 px long, 107 px tail, 22 px wide, on a 990 px dial.
class _NeedlePainter extends CustomPainter {
  const _NeedlePainter(this.rpmK);

  final double rpmK;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 990;
    canvas.save();
    canvas.translate(size.width * 0.4995, size.height * 0.501);
    canvas.rotate(_dialAngle(rpmK.clamp(0.0, 9.0)));
    final body = Rect.fromLTRB(-107 * k, -11 * k, 366 * k, 11 * k);
    canvas.drawRect(body.shift(Offset(1.5 * k * 3, 3 * k * 3)),
        Paint()..color = Colors.black.withValues(alpha: 0.5)..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * k));
    canvas.drawRect(body.inflate(4 * k),
        Paint()..color = const Color(0xFF4FC3F7).withValues(alpha: 0.55)..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * k));
    canvas.drawRect(
        body,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFBFE9F7), Color(0xFFF2FCFF), Color(0xFF9ED6EA)],
          ).createShader(body));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NeedlePainter old) => old.rpmK != rpmK;
}
