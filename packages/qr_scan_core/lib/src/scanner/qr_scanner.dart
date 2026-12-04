import '../common/bit_matrix.dart';
import '../common/geometry.dart';
import '../common/results.dart';
import '../common/version.dart';
import '../decode/matrix_decoder.dart';
import '../detect/detector.dart';
import '../detect/finder_pattern.dart';
import '../detect/finder_selection.dart';
import '../image/binarizer.dart';
import '../image/luminance_image.dart';
import 'scan_options.dart';
import 'scan_report.dart';
import 'scan_round.dart';

/// Finds and decodes up to `ScanOptions.maxCodes` QR codes in a grey-scale photo.
///
/// The attempt order is fixed (local binarizer, global binarizer, then the
/// same on the inverted image), so the same image always gives the same
/// report. The scanner never throws on image content.
class QrScanner {
  /// Throws [ArgumentError] when [options] are out of range.
  QrScanner({this.options = const ScanOptions()}) {
    if (options.maxCodes < 1) {
      throw ArgumentError.value(options.maxCodes, 'maxCodes', 'must be ≥ 1');
    }
    if (options.downscaleAbove < 1) {
      throw ArgumentError.value(
        options.downscaleAbove,
        'downscaleAbove',
        'must be ≥ 1',
      );
    }
  }

  final ScanOptions options;

  static const int maxAttemptsPerRound = 24;

  static const double minModulePixels = 2;

  static const List<Binarizer> _binarizers = [
    LocalBlockBinarizer(),
    OtsuBinarizer(),
  ];

  /// Scans [image] and returns every code found and the reason for any miss.
  ScanReport scan(LuminanceImage image) {
    if (image.width == 0 || image.height == 0) {
      return ScanReport(const [], const NotFound());
    }

    final factor = _downscaleFactor(image);
    final downscaledImage = image.downscaled(factor);
    final state = ScanState(options.maxCodes);

    _tryBinarizers(downscaledImage, state);
    if (!state.full && options.tryInverted) {
      _tryBinarizers(downscaledImage.inverted(), state);
    }
    return state.report(factor);
  }

  void _tryBinarizers(LuminanceImage source, ScanState state) {
    for (final binarizer in _binarizers) {
      if (state.full) return;
      final round = ScanRound(
        _ImageRound(binarizer.binarize(source), options),
        state,
        maxAttempts: maxAttemptsPerRound,
      );
      final found = round.run();
      if (found && !state.hasOpenFailures) return;
    }
  }

  int _downscaleFactor(LuminanceImage image) {
    final longer = image.width > image.height ? image.width : image.height;
    final frameFactor = (longer / options.downscaleAbove).ceil();
    if (frameFactor <= 1) return 1;

    final preview = image.downscaled(frameFactor);
    final binary = const LocalBlockBinarizer().binarize(preview);
    final finders = FinderPatternFinder(binary).find();
    if (finders.isEmpty) return frameFactor;

    var smallestModule = finders.first.moduleSize;
    for (final f in finders) {
      if (f.moduleSize < smallestModule) smallestModule = f.moduleSize;
    }
    return _factorKeepingModule(smallestModule * frameFactor, frameFactor);
  }

  static int _factorKeepingModule(double modulePixels, int frameFactor) {
    final allowed = (modulePixels / minModulePixels).floor();
    if (allowed < 1) return 1;
    if (allowed > frameFactor) return frameFactor;
    return allowed;
  }
}

class _ImageRound implements RoundSource {
  _ImageRound(this.binary, this.options) : detector = Detector(binary);

  final BitMatrix binary;

  final ScanOptions options;

  final Detector detector;

  @override
  List<FinderPattern> finders() => FinderPatternFinder(binary).find();

  @override
  List<FinderTriplet> rank(List<FinderTriplet> triplets) {
    return detector.rankTriplets(triplets);
  }

  @override
  bool countsAsCandidate(FinderTriplet triplet) {
    return detector.hasTimingPatterns(triplet);
  }

  @override
  TripletOutcome decode(FinderTriplet triplet) {
    final detection = detector.detect(triplet);
    switch (detection) {
      case DetectionRejected(:final failure):
        return TripletFailed(failure);
      case DetectionSampled(:final candidates):
        return _decodeCandidates(triplet, candidates);
    }
  }

  TripletOutcome _decodeCandidates(
    FinderTriplet triplet,
    List<DetectedSymbol> candidates,
  ) {
    ScanFailure best = const NotFound();
    final queue = List.of(candidates);
    final triedSizes = <int>{};

    while (queue.isNotEmpty) {
      final candidate = queue.removeAt(0);
      triedSizes.add(candidate.dimension);

      final result = QrMatrixDecoder.decode(
        candidate.modules,
        tryMirrored: options.tryMirrored,
      );
      switch (result) {
        case DecodeSuccess(:final code):
          final corners = detector.refinedCorners(candidate);
          return TripletDecoded(code, _cornersInCodeOrder(code, corners));
        case DecodeFailure(:final failure):
          best = moreInformative(best, failure);
          if (failure is VersionMismatch) {
            final size = Version.sizeOf(failure.versionFromInfo);
            if (triedSizes.add(size)) {
              queue.addAll(_resample(triplet, size));
            }
          }
      }
    }
    return TripletFailed(best);
  }

  List<DetectedSymbol> _resample(FinderTriplet triplet, int size) {
    final detection = detector.detect(triplet, dimension: size);
    switch (detection) {
      case DetectionRejected():
        return const [];
      case DetectionSampled(:final candidates):
        return candidates;
    }
  }

  static Quad _cornersInCodeOrder(QrCode code, Quad q) {
    if (!code.mirrored) return q;
    return Quad(q.topLeft, q.bottomLeft, q.bottomRight, q.topRight);
  }
}
