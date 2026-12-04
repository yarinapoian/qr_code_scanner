import '../common/results.dart';

/// The outcome of one `QrScanner.scan`.
class ScanReport {
  ScanReport(List<QrCode> codes, this.failure)
    : codes = List.unmodifiable(codes);

  /// The decoded codes, each with corners, at most `ScanOptions.maxCodes`.
  final List<QrCode> codes;

  /// Null when every candidate in the photo was resolved. Otherwise the
  /// failure of the latest pipeline stage among the candidates that are not
  /// part of a returned code; [NotFound] when nothing was found at all.
  final ScanFailure? failure;

  /// True when at least one code was decoded.
  bool get isSuccess => codes.isNotEmpty;

  @override
  String toString() => 'ScanReport(codes: $codes, failure: $failure)';
}
