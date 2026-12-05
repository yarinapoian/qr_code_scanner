import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qr/qr.dart' as oracle;
import 'package:qr_scan_app/src/image_conversion.dart';
import 'package:qr_scan_core/qr_scan_core.dart';

class Frame {
  Frame(this.width, this.height, this.stride, this.plane);

  final int width;

  final int height;

  final int stride;

  final Uint8List plane;
}

Frame cameraFrameOf(String text, {required int padding}) {
  final code = oracle.QrCode(
    payload: oracle.QrPayload.fromString(text),
    errorCorrectLevel: oracle.QrErrorCorrectLevel.medium,
  );
  final symbol = oracle.QrImage(code);
  const moduleSize = 4;
  final n = symbol.moduleCount;
  final side = (n + 8) * moduleSize;
  final stride = side + padding;
  final plane = Uint8List(stride * side);
  plane.fillRange(0, plane.length, 230);

  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final mx = x ~/ moduleSize - 4;
      final my = y ~/ moduleSize - 4;
      final inside = mx >= 0 && my >= 0 && mx < n && my < n;
      if (inside && symbol.isDark(my, mx)) plane[y * stride + x] = 20;
    }
  }
  return Frame(side, side, stride, plane);
}

void main() {
  test('a camera Y plane with padded rows is scanned', () {
    final f = cameraFrameOf('CAMERA FRAME', padding: 24);

    final image = luminanceFromYPlane(f.width, f.height, f.plane, f.stride);

    expect(resultText(QrScanner().scan(image)), 'CAMERA FRAME');
  });

  test('a dense camera Y plane is scanned', () {
    final f = cameraFrameOf('DENSE', padding: 0);

    final image = luminanceFromYPlane(f.width, f.height, f.plane, f.stride);

    expect(resultText(QrScanner().scan(image)), 'DENSE');
  });

  test('a frame without a code says that no QR was found', () {
    final empty = Uint8List(64 * 64);
    empty.fillRange(0, empty.length, 230);

    final image = luminanceFromYPlane(64, 64, empty, 64);

    expect(resultText(QrScanner().scan(image)), 'QR не знайдено');
  });

  test('centreSquare keeps the middle square of a landscape frame', () {
    final bytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]);

    final square = centreSquare(LuminanceImage(4, 2, bytes));

    expect(square.width, 2);
    expect(square.height, 2);
    expect(square.bytes, [2, 3, 6, 7]);
  });

  test('centreSquare keeps the middle square of a portrait frame', () {
    final bytes = Uint8List.fromList([1, 2, 3, 4, 5, 6]);

    final square = centreSquare(LuminanceImage(1, 6, bytes));

    expect(square.bytes, [3]);
  });
}
