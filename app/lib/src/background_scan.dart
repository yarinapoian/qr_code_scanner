import 'dart:isolate';

import 'package:qr_scan_core/qr_scan_core.dart';

Future<ScanReport> scanInBackground(LuminanceImage image) {
  return Isolate.run(() => QrScanner().scan(image));
}
