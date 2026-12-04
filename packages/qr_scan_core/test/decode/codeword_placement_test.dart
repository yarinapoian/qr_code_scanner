@Tags(['unit'])
library;

import 'package:qr_scan_core/src/common/version.dart';
import 'package:qr_scan_core/src/decode/codeword_placement.dart';
import 'package:test/test.dart';

String at(List<ModulePosition> order, int i) =>
    '(${order[i].x}, ${order[i].y})';

void main() {
  final v1 = CodewordPlacement.order(Version.byNumber(1));

  test('ISO 18004 §7.7.3: v1 starts at the bottom-right and moves up in a column pair', () {
    final first = <String>[];
    for (var i = 0; i < 8; i++) {
      first.add(at(v1, i));
    }

    expect(first, [
      '(20, 20)',
      '(19, 20)',
      '(20, 19)',
      '(19, 19)',
      '(20, 18)',
      '(19, 18)',
      '(20, 17)',
      '(19, 17)',
    ]);
  });

  test('ISO 18004 §7.7.3: v1 turns down in the next column pair under the format area', () {
    expect(at(v1, 23), '(19, 9)');
    expect(at(v1, 24), '(18, 9)');
    expect(at(v1, 25), '(17, 9)');
  });

  test('ISO 18004 §7.7.3: the vertical timing column 6 is skipped', () {
    for (final p in CodewordPlacement.order(Version.byNumber(7))) {
      expect(p.x, isNot(6));
    }
  });

  test('ISO 18004 Table 1: v1 has 26 codewords and no remainder bits', () {
    expect(v1, hasLength(26 * 8));
  });
}
