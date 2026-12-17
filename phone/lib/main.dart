import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/connect.dart';
import 'screens/drive.dart';
import 'sensor_source.dart';
import 'settings.dart';
import 'udp_transport.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  runApp(const RacingApp());
}

class RacingApp extends StatelessWidget {
  const RacingApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Racing Controller',
        theme: ThemeData.dark(useMaterial3: true),
        home: const _Home(),
      );
}

class _Home extends StatelessWidget {
  const _Home();

  Future<void> _connect(BuildContext context, String ip, int port, int token) async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final settings = await SettingsStore.load();
      final transport = await UdpTransport.open(ip, port);
      await nav.push(MaterialPageRoute<void>(
        builder: (_) => DriveScreen(
          settings: settings,
          sensor: DeviceSensorSource(),
          transport: transport,
          token: token,
        ),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not open connection: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => ConnectScreen(
        onConnect: (ip, port, token) => _connect(context, ip, port, token),
      );
}
