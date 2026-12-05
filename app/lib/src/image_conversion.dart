import 'dart:typed_data';

import 'package:qr_scan_core/qr_scan_core.dart';

LuminanceImage luminanceFromYPlane(
  int width,
  int height,
  Uint8List yPlane,
  int bytesPerRow,
) {
  return LuminanceImage.fromYPlane(
    width,
    height,
    yPlane,
    rowStride: bytesPerRow,
  );
}

LuminanceImage centreSquare(LuminanceImage image) {
  final side = image.width < image.height ? image.width : image.height;
  final left = (image.width - side) ~/ 2;
  final top = (image.height - side) ~/ 2;

  final out = Uint8List(side * side);
  for (var y = 0; y < side; y++) {
    final row = image.row(top + y);
    out.setRange(y * side, (y + 1) * side, row, left);
  }
  return LuminanceImage(side, side, out);
}

String resultText(ScanReport report) {
  if (report.codes.isEmpty) return 'QR не знайдено';

  final texts = <String>[];
  for (final code in report.codes) {
    texts.add(code.text);
  }
  return texts.join('\n');
}
