import 'dart:async';

import 'package:flutter/material.dart';

import '../settings.dart';
import '../validation.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.onConnect});

  /// May return a Future; the Connect button stays disabled until it completes.
  final FutureOr<void> Function(String ip, int port, int token) onConnect;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _ip = TextEditingController();
  final _port = TextEditingController(text: '$defaultPort');
  final _token = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_ip, _port, _token]) {
      c.addListener(() => setState(() {}));
    }
    SettingsStore.load().then((s) {
      if (!mounted) return;
      _ip.text = s.ip;
      _port.text = '${s.port}';
      final t = s.token;
      _token.text = t == null ? '' : t.toString().padLeft(4, '0');
    });
  }

  @override
  void dispose() {
    _ip.dispose();
    _port.dispose();
    _token.dispose();
    super.dispose();
  }

  bool get _valid =>
      validateIp(_ip.text) == null &&
      validatePort(_port.text) == null &&
      parseToken(_token.text) != null;

  Future<void> _connect() async {
    final ip = _ip.text.trim();
    final port = int.parse(_port.text.trim());
    final token = parseToken(_token.text)!;
    setState(() => _busy = true);
    try {
      // Reload so steering values tuned in the Drive sheet are not overwritten.
      final s = await SettingsStore.load();
      s
        ..ip = ip
        ..port = port
        ..token = token;
      await SettingsStore.save(s);
      await widget.onConnect(ip, port, token);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const Key('ip'),
                    controller: _ip,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'PC address',
                      errorText: _ip.text.isEmpty ? null : validateIp(_ip.text),
                    ),
                  ),
                  TextField(
                    key: const Key('port'),
                    controller: _port,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Port',
                      errorText: validatePort(_port.text),
                    ),
                  ),
                  TextField(
                    key: const Key('token'),
                    controller: _token,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    decoration: InputDecoration(
                      labelText: 'Code from the PC window (4 digits)',
                      errorText: _token.text.isEmpty || parseToken(_token.text) != null
                          ? null
                          : 'Enter exactly 4 digits',
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    key: const Key('connect'),
                    onPressed: _valid && !_busy ? _connect : null,
                    child: const Text('Connect'),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Phone and PC must be on the same Wi-Fi network. If it will not '
                    'connect, your router may have client isolation or a guest '
                    'network turned on. Turn that off, and allow UDP 9876 on '
                    'Private networks in Windows Firewall.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
