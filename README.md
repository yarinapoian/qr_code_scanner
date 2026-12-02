# QR scanner (course project, software testing)

A QR Code scanner written from scratch: a pure-Dart core (`packages/qr_scan_core`) and a
Flutter app (`app/`). The main deliverable is the test suite of the core.

| Path | What |
| --- | --- |
| `design doc.md` | requirements, API, failure table, testing strategy (Ukrainian) |
| `packages/qr_scan_core/` | binarization → finder search → geometry → decoding; see its README |
| `app/` | camera and gallery screens with the code outline and text drawn over the image |

## Core

```bash
cd packages/qr_scan_core
dart pub get
dart test -x slow -x oracle   # fast loop
dart test                     # everything available locally
```

The comparison with ZXing and zbar and the fixture generator need external tools:

```bash
brew install zbar qrencode zxing-cpp      # ZXingReader, zbarimg, qrencode on PATH
dart test -t differential                 # skipped with a reason when the tools are missing
tool/fetch_corpus.sh                      # ZXing blackbox photos for test/e2e/corpus_test.dart
python3 -m venv tool/.venv && tool/.venv/bin/pip install segno
tool/.venv/bin/python tool/gen_fixtures.py
```

## App

```bash
cd app
flutter pub get
flutter test
flutter run            # on a phone; needs camera and photo-library permission
```

The camera screen passes the Y plane of each YUV420 frame to `QrScanner` in a background
isolate (one frame at a time); the gallery screen decodes the photo with `package:image`,
applies the EXIF orientation and scans it. Found corners and texts are drawn over the image.
