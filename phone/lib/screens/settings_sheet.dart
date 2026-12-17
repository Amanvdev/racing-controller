import 'package:flutter/material.dart';

import '../settings.dart';

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.settings,
    required this.onChanged,
    required this.onCalibrate,
    required this.onDisconnect,
  });

  final AppSettings settings;
  final VoidCallback onChanged;
  final VoidCallback onCalibrate;
  final VoidCallback onDisconnect;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  Widget _slider(Key key, String label, double value, double min, double max,
      void Function(double) set, String Function(double) show) {
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label)),
        Expanded(
          child: Slider(
            key: key,
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: (v) {
              setState(() => set(v));
              widget.onChanged();
            },
          ),
        ),
        SizedBox(width: 56, child: Text(show(value))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.settings.steering;
    final pedals = widget.settings.pedals;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _slider(const Key('maxAngle'), 'Max angle', c.maxAngleDeg, 30, 120,
                (v) => c.maxAngleDeg = v, (v) => '${v.round()}°'),
            _slider(const Key('deadzone'), 'Deadzone', c.deadzone, 0, 0.10,
                (v) => c.deadzone = v, (v) => '${(v * 100).round()}%'),
            _slider(const Key('curve'), 'Curve', c.curve, 0.5, 2.0,
                (v) => c.curve = v, (v) => v.toStringAsFixed(2)),
            _slider(const Key('smoothing'), 'Smoothing', c.smoothing, 0, 1,
                (v) => c.smoothing = v, (v) => v.toStringAsFixed(2)),
            _slider(const Key('throttleSens'), 'Gas sens.', pedals.throttleSensitivity,
                0.5, 2.0, (v) => pedals.throttleSensitivity = v,
                (v) => v.toStringAsFixed(2)),
            _slider(const Key('brakeSens'), 'Brake sens.', pedals.brakeSensitivity,
                0.5, 2.0, (v) => pedals.brakeSensitivity = v,
                (v) => v.toStringAsFixed(2)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton(
                  key: const Key('calibrate'),
                  onPressed: widget.onCalibrate,
                  child: const Text('Calibrate (hold level)'),
                ),
                OutlinedButton(
                  key: const Key('disconnect'),
                  onPressed: widget.onDisconnect,
                  child: const Text('Disconnect'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
