@Tags(['e2e'])
library;

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/corners.dart';
import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';

void main() {
  test(
    'regression: v1 under tilt, bottom-right corner was 0.53 module off',
    () {
      final photo = rotatePhoto90(
        renderCode(
          matrixOf(oracleEncode('038855', minVersion: 1)),
          pose: const Pose(
            moduleSize: 4,
            rotationDeg: 328.3327720186293,
            tiltXDeg: 10,
          ),
        ),
      );

      final code = QrScanner().scan(photo.image).codes.single;

      expect(code.text, '038855');
      expectCornersNear(code, photo.placements.single);
    },
  );

  test(
    'regression: v36 tilted 27°, a false alignment hit moved a corner 12.8 px',
    () {
      final photo = renderCode(
        matrixOf(oracleEncode('1410022236', ec: OracleEc.l, minVersion: 36)),
        pose: const Pose(
          moduleSize: 3.5,
          rotationDeg: 207.4671454943604,
          tiltXDeg: 26.925520231583373,
          tiltYDeg: -3.671022729162826,
        ),
        options: const PhotoOptions(
          noiseSigma: 2.266344661135773,
          gradient: 0.01105765220824284,
          seed: 65,
        ),
      );

      final code = QrScanner().scan(photo.image).codes.single;

      expect(code.text, '1410022236');
      expectCornersNear(code, photo.placements.single);
    },
  );
}
