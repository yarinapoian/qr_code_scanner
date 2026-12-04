import '../common/geometry.dart';
import '../common/results.dart';
import '../detect/finder_pattern.dart';
import '../detect/finder_selection.dart';
import 'scan_report.dart';

sealed class TripletOutcome {
  const TripletOutcome();
}

final class TripletDecoded extends TripletOutcome {
  const TripletDecoded(this.code, this.corners);

  final QrCode code;

  final Quad corners;
}

final class TripletFailed extends TripletOutcome {
  const TripletFailed(this.failure);

  final ScanFailure failure;
}

/// One round of the scanner: the finders of one binarized image, how its
/// triplets are ranked, which of them count as candidates, and how one is
/// decoded. Tests replace it with a fake.
abstract interface class RoundSource {
  List<FinderPattern> finders();

  List<FinderTriplet> rank(List<FinderTriplet> triplets);

  bool countsAsCandidate(FinderTriplet triplet);

  TripletOutcome decode(FinderTriplet triplet);
}

class FoundCode {
  const FoundCode(this.code, this.corners);

  final QrCode code;

  final Quad corners;
}

class UnresolvedCandidate {
  const UnresolvedCandidate(this.finderCentres, this.failure);

  final List<Point> finderCentres;

  final ScanFailure failure;
}

class ScanState {
  ScanState(this.maxCodes);

  final int maxCodes;

  final List<FoundCode> codes = [];

  final List<UnresolvedCandidate> _failures = [];

  bool get full => codes.length >= maxCodes;

  bool get hasOpenFailures => openFailures().isNotEmpty;

  bool insideKnownCode(Point p) {
    for (final c in codes) {
      if (c.corners.contains(p)) return true;
    }
    return false;
  }

  bool add(FoundCode found) {
    if (insideKnownCode(found.corners.center)) return false;
    codes.add(found);
    return true;
  }

  void fail(FinderTriplet t, ScanFailure failure) {
    _failures.add(UnresolvedCandidate(finderCentresOf(t), failure));
  }

  List<ScanFailure> openFailures() {
    final open = <ScanFailure>[];
    for (final f in _failures) {
      if (!_allInsideKnownCodes(f.finderCentres)) open.add(f.failure);
    }
    return open;
  }

  bool accountsFor(FinderTriplet t) {
    final centres = finderCentresOf(t);
    if (_allInsideKnownCodes(centres)) return true;
    for (final f in _failures) {
      if (_samePoints(f.finderCentres, centres)) return true;
    }
    return false;
  }

  bool _allInsideKnownCodes(List<Point> points) {
    for (final p in points) {
      if (!insideKnownCode(p)) return false;
    }
    return true;
  }

  static bool _samePoints(List<Point> a, List<Point> b) {
    for (final p in a) {
      if (!b.contains(p)) return false;
    }
    return true;
  }

  ScanReport report(int downscaleFactor) {
    final scaled = <QrCode>[];
    final f = downscaleFactor.toDouble();
    for (final c in codes) {
      final q = c.corners;
      final corners = Quad(
        q.topLeft * f,
        q.topRight * f,
        q.bottomRight * f,
        q.bottomLeft * f,
      );
      scaled.add(c.code.withCorners(corners));
    }

    final open = openFailures();
    if (open.isEmpty) {
      if (scaled.isEmpty) return ScanReport(scaled, const NotFound());
      return ScanReport(scaled, null);
    }

    var best = open.first;
    for (final failure in open) {
      best = moreInformative(best, failure);
    }
    return ScanReport(scaled, best);
  }

  static List<Point> finderCentresOf(FinderTriplet t) {
    return [t.topLeft.point, t.topRight.point, t.bottomLeft.point];
  }
}

/// Tries triplets best first, ranks again after each decoded code, and
/// reports every counted candidate it could not try.
class ScanRound {
  ScanRound(this.source, this.state, {required this.maxAttempts});

  final RoundSource source;

  final ScanState state;

  final int maxAttempts;

  final List<FinderTriplet> _tried = [];

  bool run() {
    var finders = <FinderPattern>[];
    for (final f in source.finders()) {
      if (!state.insideKnownCode(f.point)) finders.add(f);
    }

    var ranked = _rank(finders);
    var attempts = 0;
    var foundAny = false;
    while (ranked.isNotEmpty && !state.full) {
      if (attempts >= maxAttempts) {
        _reportUntried(ranked);
        break;
      }

      final triplet = ranked.removeAt(0);
      _tried.add(triplet);
      attempts++;

      switch (source.decode(triplet)) {
        case TripletDecoded(:final code, :final corners):
          if (state.add(FoundCode(code, corners))) foundAny = true;
          finders = _withoutDecoded(finders, triplet);
          ranked = _rank(finders);
        case TripletFailed(:final failure):
          state.fail(triplet, failure);
      }
    }

    assert(state.full || _everyCandidateAccountedFor(finders));
    return foundAny;
  }

  List<FinderTriplet> _rank(List<FinderPattern> finders) {
    final fresh = <FinderTriplet>[];
    for (final t in FinderSelector.triplets(finders)) {
      if (!_wasTried(t)) fresh.add(t);
    }
    return source.rank(fresh);
  }

  bool _wasTried(FinderTriplet t) {
    for (final u in _tried) {
      if (_samePatterns(u, t)) return true;
    }
    return false;
  }

  static bool _samePatterns(FinderTriplet a, FinderTriplet b) {
    final others = b.patterns;
    for (final p in a.patterns) {
      if (!others.contains(p)) return false;
    }
    return true;
  }

  List<FinderPattern> _withoutDecoded(
    List<FinderPattern> finders,
    FinderTriplet triplet,
  ) {
    final kept = <FinderPattern>[];
    for (final f in finders) {
      if (triplet.patterns.contains(f)) continue;
      if (state.insideKnownCode(f.point)) continue;
      kept.add(f);
    }
    return kept;
  }

  void _reportUntried(List<FinderTriplet> untried) {
    for (final t in untried) {
      if (source.countsAsCandidate(t)) state.fail(t, const NotFound());
    }
  }

  bool _everyCandidateAccountedFor(List<FinderPattern> finders) {
    for (final t in FinderSelector.triplets(finders)) {
      if (!source.countsAsCandidate(t)) continue;
      if (_wasTried(t) || state.accountsFor(t)) continue;
      return false;
    }
    return true;
  }
}
