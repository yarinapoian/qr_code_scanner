@Tags(['unit'])
library;

import 'dart:typed_data';

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:qr_scan_core/src/detect/finder_pattern.dart';
import 'package:qr_scan_core/src/detect/finder_selection.dart';
import 'package:qr_scan_core/src/scanner/scan_round.dart';
import 'package:test/test.dart';

class Label {
  Label(this.name, double left, double top)
    : topLeft = FinderPattern(left, top, 4),
      topRight = FinderPattern(left + 120, top, 4),
      bottomLeft = FinderPattern(left, top + 120, 4),
      corners = Quad(
        Point(left - 14, top - 14),
        Point(left + 134, top - 14),
        Point(left + 134, top + 134),
        Point(left - 14, top + 134),
      );

  final String name;

  final FinderPattern topLeft;

  final FinderPattern topRight;

  final FinderPattern bottomLeft;

  final Quad corners;

  bool isTriplet(FinderTriplet t) {
    return identical(t.topLeft, topLeft) &&
        identical(t.topRight, topRight) &&
        identical(t.bottomLeft, bottomLeft);
  }
}

class FakeSheet implements RoundSource {
  FakeSheet(this.labels);

  final List<Label> labels;

  int decodeCalls = 0;

  final List<String> decoded = [];

  @override
  List<FinderPattern> finders() {
    final out = <FinderPattern>[];
    for (final l in labels) {
      out.add(l.topLeft);
      out.add(l.topRight);
      out.add(l.bottomLeft);
    }
    return out;
  }

  @override
  List<FinderTriplet> rank(List<FinderTriplet> triplets) {
    final crossCodeFirst = <FinderTriplet>[];
    final real = <FinderTriplet>[];
    for (final t in triplets) {
      if (_labelOf(t) == null) {
        crossCodeFirst.add(t);
      } else {
        real.add(t);
      }
    }
    return crossCodeFirst + real;
  }

  @override
  bool countsAsCandidate(FinderTriplet triplet) => _labelOf(triplet) != null;

  @override
  TripletOutcome decode(FinderTriplet triplet) {
    decodeCalls++;
    decoded.add(keyOf(triplet));
    final label = _labelOf(triplet);
    if (label == null) return const TripletFailed(FormatInfoUnreadable());
    return TripletDecoded(codeOf(label.name), label.corners);
  }

  Label? _labelOf(FinderTriplet t) {
    for (final l in labels) {
      if (l.isTriplet(t)) return l;
    }
    return null;
  }
}

String keyOf(FinderTriplet t) {
  final names = <String>[];
  for (final p in t.patterns) {
    names.add('${p.x},${p.y}');
  }
  names.sort();
  return names.join(' ');
}

QrCode codeOf(String text) {
  return QrCode(
    text: text,
    bytes: Uint8List.fromList(text.codeUnits),
    version: 5,
    ecLevel: EcLevel.M,
    mask: 0,
    correctedErrors: 0,
  );
}

List<Label> gridOfFour() {
  return [
    Label('A', 60, 60),
    Label('B', 300, 60),
    Label('C', 60, 300),
    Label('D', 300, 300),
  ];
}

void main() {
  test('B1: cross-code triangles ranked first do not hide any label', () {
    final sheet = FakeSheet(gridOfFour());
    final state = ScanState(4);

    ScanRound(sheet, state, maxAttempts: 1000).run();

    final names = <String>{};
    for (final c in state.codes) {
      names.add(c.code.text);
    }
    expect(names, {'A', 'B', 'C', 'D'});
    expect(state.report(1).failure, isNull);
  });

  test(
    'cluster A: a label never tried because of the attempt cap is reported',
    () {
      final sheet = FakeSheet(gridOfFour());
      final state = ScanState(4);

      ScanRound(sheet, state, maxAttempts: 3).run();

      expect(state.codes.length, lessThan(4));
      expect(state.report(1).failure, isNotNull);
    },
  );

  test('maxCodes stops the round inside it', () {
    final sheet = FakeSheet(gridOfFour());
    final state = ScanState(2);

    ScanRound(sheet, state, maxAttempts: 1000).run();

    expect(state.codes, hasLength(2));
  });

  test('a decoded label is not decoded twice', () {
    final sheet = FakeSheet([Label('A', 60, 60)]);
    final state = ScanState(4);

    ScanRound(sheet, state, maxAttempts: 1000).run();
    ScanRound(sheet, state, maxAttempts: 1000).run();

    expect(state.codes, hasLength(1));
    expect(sheet.decodeCalls, 1);
  });

  test('the attempt cap allows exactly maxAttempts decodes per round', () {
    final sheet = FakeSheet(gridOfFour());

    ScanRound(sheet, ScanState(4), maxAttempts: 3).run();

    expect(sheet.decodeCalls, 3);
  });

  test('re-ranking after a decoded label never retries a triplet', () {
    final sheet = FakeSheet(gridOfFour());

    ScanRound(sheet, ScanState(4), maxAttempts: 1000).run();

    expect(sheet.decoded.toSet(), hasLength(sheet.decoded.length));
  });
}
