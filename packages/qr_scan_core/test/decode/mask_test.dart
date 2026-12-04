@Tags(['unit'])
library;

import 'package:qr_scan_core/src/decode/mask.dart';
import 'package:test/test.dart';

const isoTable10 = <List<String>>[
  ['#.#.#.', '.#.#.#', '#.#.#.', '.#.#.#', '#.#.#.', '.#.#.#'],
  ['######', '......', '######', '......', '######', '......'],
  ['#..#..', '#..#..', '#..#..', '#..#..', '#..#..', '#..#..'],
  ['#..#..', '..#..#', '.#..#.', '#..#..', '..#..#', '.#..#.'],
  ['###...', '###...', '...###', '...###', '###...', '###...'],
  ['######', '#.....', '#..#..', '#.#.#.', '#..#..', '#.....'],
  ['######', '###...', '##.##.', '#.#.#.', '#.##.#', '#...##'],
  ['#.#.#.', '...###', '#...##', '.#.#.#', '###...', '.###..'],
];

void main() {
  for (var pattern = 0; pattern < 8; pattern++) {
    test('ISO 18004 §7.8.2 Table 10: mask $pattern, top-left 6×6 modules', () {
      final picture = isoTable10[pattern];

      for (var i = 0; i < 6; i++) {
        for (var j = 0; j < 6; j++) {
          final expected = picture[i][j] == '#';
          expect(
            DataMask.isMasked(pattern, i, j),
            expected,
            reason: 'row $i, column $j',
          );
        }
      }
    });
  }

  test('guard: mask pattern 8 does not exist', () {
    expect(() => DataMask.isMasked(8, 0, 0), throwsRangeError);
  });
}
