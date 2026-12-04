@Tags(['unit'])
library;

import 'package:qr_scan_core/src/detect/finder_pattern.dart';
import 'package:qr_scan_core/src/detect/finder_selection.dart';
import 'package:test/test.dart';

class Label {
  const Label(this.left, this.top);

  final double left;

  final double top;

  FinderPattern get topLeft => FinderPattern(left, top, 4);

  FinderPattern get topRight => FinderPattern(left + 120, top, 4);

  FinderPattern get bottomLeft => FinderPattern(left, top + 120, 4);
}

const labels = [Label(60, 60), Label(300, 60), Label(60, 300), Label(300, 300)];

bool isTripletOf(FinderTriplet t, Label l) {
  return t.topLeft.point == l.topLeft.point &&
      t.topRight.point == l.topRight.point &&
      t.bottomLeft.point == l.bottomLeft.point;
}

void main() {
  test('B1: the real triplets of four labels on a regular finder grid are all kept', () {
    final finders = <FinderPattern>[];
    for (final l in labels) {
      finders.add(l.topLeft);
      finders.add(l.topRight);
      finders.add(l.bottomLeft);
    }

    final triplets = FinderSelector.triplets(finders);

    for (final l in labels) {
      expect(
        triplets.any((t) => isTripletOf(t, l)),
        isTrue,
        reason: 'label at (${l.left}, ${l.top})',
      );
    }
  });

  test('orientation: top-right and bottom-left follow the cross product', () {
    const l = Label(60, 60);

    final t = FinderSelector.evaluate(l.bottomLeft, l.topLeft, l.topRight)!;

    expect(t.topLeft.point, l.topLeft.point);
    expect(t.topRight.point, l.topRight.point);
    expect(t.bottomLeft.point, l.bottomLeft.point);
  });

  test('a mirrored triangle swaps top-right and bottom-left', () {
    const l = Label(60, 60);
    final mirroredTopRight = const FinderPattern(60, 180, 4);
    final mirroredBottomLeft = const FinderPattern(180, 60, 4);

    final t = FinderSelector.evaluate(
      l.topLeft,
      mirroredTopRight,
      mirroredBottomLeft,
    )!;

    expect(t.topRight.point, mirroredBottomLeft.point);
    expect(t.bottomLeft.point, mirroredTopRight.point);
  });

  test('a degenerate (collinear) triple is rejected', () {
    final t = FinderSelector.evaluate(
      const FinderPattern(0, 0, 4),
      const FinderPattern(100, 0, 4),
      const FinderPattern(200, 0, 4),
    );

    expect(t, isNull);
  });
}
