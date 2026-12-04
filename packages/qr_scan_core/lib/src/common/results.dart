import 'dart:typed_data';

import 'ec_level.dart';
import 'geometry.dart';

/// Why a scan or a decode produced no text.
///
/// The library never throws on bad data: every data problem is one of these
/// values. Exceptions are reserved for programmer errors ([ArgumentError]).
/// The kinds follow the pipeline stages, in this order: [NotFound],
/// [GeometryRejected], [FormatInfoUnreadable], [VersionMismatch],
/// [TooManyErrors], [MalformedData], [UnsupportedMode].
sealed class ScanFailure {
  const ScanFailure();
}

/// No three finder patterns form a code, or a candidate was never tried
/// because of the per-round attempt limit.
final class NotFound extends ScanFailure {
  const NotFound();

  @override
  String toString() => 'NotFound';

  @override
  bool operator ==(Object other) => other is NotFound;

  @override
  int get hashCode => 0;
}

/// Finder patterns were found, but their layout gives no valid symbol size,
/// or the symbol would extend beyond the image.
final class GeometryRejected extends ScanFailure {
  const GeometryRejected(this.reason);

  final String reason;

  @override
  String toString() => 'GeometryRejected($reason)';

  @override
  bool operator ==(Object other) {
    return other is GeometryRejected && other.reason == reason;
  }

  @override
  int get hashCode => reason.hashCode;
}

/// Both copies of the format information (ISO 18004 §7.9) are more than
/// 3 bits away from every valid word.
final class FormatInfoUnreadable extends ScanFailure {
  const FormatInfoUnreadable();

  @override
  String toString() => 'FormatInfoUnreadable';

  @override
  bool operator ==(Object other) => other is FormatInfoUnreadable;

  @override
  int get hashCode => 2;
}

/// The version information (ISO 18004 §7.10) names a different version than
/// the symbol size measured in the photo.
final class VersionMismatch extends ScanFailure {
  const VersionMismatch({
    required this.versionFromInfo,
    required this.versionFromSize,
  });

  /// The version read from the version information.
  final int versionFromInfo;

  /// The version whose size (17 + 4 × version modules) was measured.
  final int versionFromSize;

  @override
  String toString() {
    return 'VersionMismatch(versionInfo: $versionFromInfo, size: $versionFromSize)';
  }

  @override
  bool operator ==(Object other) {
    return other is VersionMismatch &&
        other.versionFromInfo == versionFromInfo &&
        other.versionFromSize == versionFromSize;
  }

  @override
  int get hashCode => Object.hash(versionFromInfo, versionFromSize);
}

/// At least one Reed–Solomon block has more errors than it can correct.
final class TooManyErrors extends ScanFailure {
  const TooManyErrors({required this.blockIndex});

  /// Index of the first uncorrectable block, in de-interleaved order.
  final int blockIndex;

  @override
  String toString() => 'TooManyErrors(block: $blockIndex)';

  @override
  bool operator ==(Object other) {
    return other is TooManyErrors && other.blockIndex == blockIndex;
  }

  @override
  int get hashCode => blockIndex;
}

/// The corrected bitstream is invalid: an unknown mode, a count past the end,
/// a value outside the alphabet, invalid UTF-8 under ECI 26, or non-zero
/// bits after the terminator.
final class MalformedData extends ScanFailure {
  const MalformedData(this.reason);

  final String reason;

  @override
  String toString() => 'MalformedData($reason)';

  @override
  bool operator ==(Object other) {
    return other is MalformedData && other.reason == reason;
  }

  @override
  int get hashCode => reason.hashCode;
}

/// The symbol uses a feature outside the MVP: Kanji, FNC1, Structured
/// Append or an ECI other than 1, 3 and 26.
final class UnsupportedMode extends ScanFailure {
  const UnsupportedMode(this.feature);

  final String feature;

  @override
  String toString() => 'UnsupportedMode($feature)';

  @override
  bool operator ==(Object other) {
    return other is UnsupportedMode && other.feature == feature;
  }

  @override
  int get hashCode => feature.hashCode;
}

/// One decoded symbol.
class QrCode {
  QrCode({
    required this.text,
    required Uint8List bytes,
    required this.version,
    required this.ecLevel,
    required this.mask,
    required this.correctedErrors,
    this.mirrored = false,
    this.corners,
  }) : bytes = Uint8List.fromList(bytes).asUnmodifiableView();

  /// The decoded text: byte segments are read in the character set of the ECI
  /// in force, or as UTF-8 (falling back to ISO-8859-1) when there is none.
  final String text;

  /// The raw data bytes of all segments. Read-only.
  final Uint8List bytes;

  /// Symbol version, 1–40.
  final int version;

  /// Error-correction level from the format information.
  final EcLevel ecLevel;

  /// Data mask pattern, 0–7 (ISO 18004 Table 10).
  final int mask;

  /// Codewords corrected by Reed–Solomon, summed over all blocks.
  final int correctedErrors;

  /// True when the symbol was read from its transposed (mirrored) image.
  final bool mirrored;

  /// The symbol's own top-left, top-right, bottom-right and bottom-left
  /// corners (outer edge of the modules, without the quiet zone), in pixels of
  /// the image passed to `QrScanner.scan`, also when the scanner downscaled it.
  /// For a mirrored code they run the other way round in the photo; for a code
  /// turned by 180° the top-left corner is at the bottom right of the photo.
  /// Null for results of `QrMatrixDecoder.decode`, which has no photo.
  final Quad? corners;

  /// A copy of this code with [corners] set.
  QrCode withCorners(Quad corners) {
    return QrCode(
      text: text,
      bytes: bytes,
      version: version,
      ecLevel: ecLevel,
      mask: mask,
      correctedErrors: correctedErrors,
      mirrored: mirrored,
      corners: corners,
    );
  }

  @override
  String toString() {
    return 'QrCode(v$version-${ecLevel.name}, mask $mask, '
        'corrected $correctedErrors${mirrored ? ', mirrored' : ''}: "$text")';
  }
}

/// The result of `QrMatrixDecoder.decode`: [DecodeSuccess] or [DecodeFailure].
sealed class DecodeResult {
  const DecodeResult();
}

/// The matrix decoded to [code].
final class DecodeSuccess extends DecodeResult {
  const DecodeSuccess(this.code);

  final QrCode code;
}

/// The matrix did not decode; [failure] says why.
final class DecodeFailure extends DecodeResult {
  const DecodeFailure(this.failure);

  final ScanFailure failure;
}

/// The failure of the later pipeline stage; [a] on a tie.
ScanFailure moreInformative(ScanFailure a, ScanFailure b) {
  if (_pipelineStage(b) > _pipelineStage(a)) return b;
  return a;
}

int _pipelineStage(ScanFailure f) {
  switch (f) {
    case NotFound():
      return 0;
    case GeometryRejected():
      return 1;
    case FormatInfoUnreadable():
      return 2;
    case VersionMismatch():
      return 3;
    case TooManyErrors():
      return 4;
    case MalformedData():
      return 5;
    case UnsupportedMode():
      return 6;
  }
}
