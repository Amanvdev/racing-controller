import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../input_controller.dart';
import '../link.dart';
import '../sensor_source.dart';
import '../settings.dart';
import '../steering.dart';
import 'dashboard.dart';
import 'drive_controls.dart';
import 'skin.dart';
import 'wheel.dart';
import 'settings_sheet.dart';

class DriveScreen extends StatefulWidget {
  const DriveScreen({
    super.key,
    required this.settings,
    required this.sensor,
    required this.transport,
    required this.token,
    this.setDriving = setDrivingMode,
    this.nowMs,
  });

  final AppSettings settings;
  final SensorSource sensor;
  final DatagramTransport transport;
  final int token;
  final Future<void> Function(bool on) setDriving;
  final int Function()? nowMs;

  @override
  State<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends State<DriveScreen> with WidgetsBindingObserver {
  late final InputController _input = InputController(
    pedals: widget.settings.pedals,
  );
  late final SteeringProcessor _processor;
  late final ControllerLink _link;
  late final StreamSubscription<double> _sensorSub;
  final _stopwatch = Stopwatch()..start();
  double _lastAngle = 0;
  bool _backgrounded = false;
  bool _sensorFailed = false;

  @override
  void initState() {
    super.initState();
    _processor = SteeringProcessor(widget.settings.steering);
    _link = ControllerLink(
      transport: widget.transport,
      token: widget.token,
      readInput: () => _input.state,
      nowMs: widget.nowMs ?? () => _stopwatch.elapsedMilliseconds,
    );
    _sensorSub = widget.sensor.angleDegrees.listen(
      (a) {
        _lastAngle = a;
        if (!_backgrounded) _input.setSteer(_processor.process(a));
      },
      onError: (Object _) {
        // No sensor: steering would stay dead and silent. Pedals still work.
        _input.setSteer(0);
        if (mounted) setState(() => _sensorFailed = true);
      },
    );
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    widget.setDriving(true);
    _link.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Backgrounded (call, Home): nothing may stay held, including steering,
    // since background apps stop getting sensor events and the value would freeze.
    _backgrounded = state != AppLifecycleState.resumed;
    if (_backgrounded) {
      _input.releaseAll();
      _input.setSteer(0);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sensorSub.cancel();
    _input.releaseAll();
    _link.stop();
    widget.transport.close();
    widget.setDriving(false);
    _input.dispose();
    super.dispose();
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SettingsSheet(
        settings: widget.settings,
        onChanged: () => SettingsStore.save(widget.settings),
        onCalibrate: () => _processor.calibrate(_lastAngle),
        onDisconnect: () {
          Navigator.of(sheetContext).pop();
          Navigator.of(context).maybePop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            DriveControls(input: _input),
            // Between the left buttons and the pedals; shrinks on narrow screens.
            Positioned(
              left: 128,
              right: 16 + 2 * pedalWidth + 14 + 8,
              top: topBarHeight + 12,
                bottom: 12 + 78 + 8, // above the steering wheel
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: Dashboard(input: _input),
              ),
            ),
            // Bottom centre, between the handbrake and the pedals.
            Positioned(
              left: 16 + 250 + 8,
              right: 16 + 2 * pedalWidth + 14 + 8,
              bottom: 12,
              child: Center(
                  child: SteeringIndicator(input: _input, sensorFailed: _sensorFailed)),
            ),
            _topBar(),
          ],
        ),
      ),
    );
  }

  Widget _topBar() {
    return CustomPaint(
      painter: const _TopBarPainter(),
      child: SizedBox(
        height: topBarHeight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 3, 10, 5),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: BevelButton(
                  key: const Key('settings'),
                  label: 'Settings',
                  onPressed: _openSettings,
                  child: const Icon(Icons.menu, size: 16, color: Colors.white),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 116,
                child: BevelButton(
                  key: const Key('gyroReset'),
                  label: 'Gyro reset',
                  onPressed: () => _processor.calibrate(_lastAngle),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Icon(Icons.refresh, size: 13, color: Colors.white),
                        Text(
                          'GYRO RESET',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<LinkStatus>(
                valueListenable: _link.status,
                builder: (context, s, _) {
                  final c = s.connected
                      ? const Color(0xFF3DDC84)
                      : const Color(0xFFFF5252);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF0B1210), Color(0xFF16201C)],
                      ),
                      border: Border.all(
                        color: c.withValues(alpha: 0.65),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c.withValues(alpha: 0.25),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          s.connected ? Icons.wifi : Icons.wifi_off,
                          size: 16,
                          color: c,
                          shadows: [Shadow(color: c, blurRadius: 6)],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.connected
                              ? 'PC CONNECTED • ${s.rttMs ?? 0}ms'
                              : 'PC DISCONNECTED',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: c,
                            shadows: [
                              Shadow(
                                color: c.withValues(alpha: 0.7),
                                blurRadius: 5,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Top bar with a shallow tab under the middle where the instrument cluster sits.
class _TopBarPainter extends CustomPainter {
  const _TopBarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const tab = 8.0;
    const r = 12.0;
    final left = w / 2 - 150;
    final right = w / 2 + 150;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(right + 30, h)
      ..cubicTo(right + 14, h, right + 14, h + tab, right, h + tab)
      ..lineTo(left, h + tab)
      ..cubicTo(left - 14, h + tab, left - 14, h, left - 30, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();
    canvas.drawShadow(path, Colors.black, 10, false);
    final box = Offset.zero & Size(w, h + tab);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B323A), Color(0xFF181D23), Color(0xFF0F1318)],
          stops: [0, 0.55, 1],
        ).createShader(box),
    );
    canvas.save();
    canvas.clipPath(path);
    canvas.drawLine(
      const Offset(0, 1),
      Offset(w, 1),
      Paint()
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.2),
    );
    canvas.restore();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF5A646E), Color(0xFF20262D)],
        ).createShader(box),
    );
  }

  @override
  bool shouldRepaint(_TopBarPainter old) => false;
}
