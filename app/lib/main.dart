import 'package:flutter/material.dart';

import 'src/camera_screen.dart';

void main() {
  runApp(const QrScanApp());
}

class QrScanApp extends StatelessWidget {
  const QrScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QR сканер',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const CameraScreen(),
    );
  }
}
