# qr_scan_core

Pure-Dart QR Code reader (ISO/IEC 18004, MVP: versions 1–40, numeric / alphanumeric /
byte / ECI UTF-8 and ISO-8859-1). No Flutter, no `dart:io` in `lib/`.

```dart
final report = QrScanner().scan(LuminanceImage(width, height, bytes));
for (final code in report.codes) {
  print('${code.text} at ${code.corners}');
}
```

Every data problem is a `ScanFailure` value (see the failure table in the design doc);
only programmer errors throw `ArgumentError`.

## Tests

```bash
dart pub get
dart analyze --fatal-infos
dart test -x slow -x oracle                         # fast loop
dart test -t differential                           # needs ZXingReader and zbarimg on PATH
dart run coverage:test_with_coverage -- -x oracle   # coverage/lcov.info
dart run mutation_test mutation_test.xml --rules rules.xml -f md
dart run tool/loc.dart                              # core size
```

External tools (macOS): `brew install zbar qrencode zxing-cpp`. Tests that need a missing
tool skip with a reason.
