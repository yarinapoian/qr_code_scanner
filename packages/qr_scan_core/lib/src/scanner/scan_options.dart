/// Settings of `QrScanner`. The scanner constructor checks them and throws
/// [ArgumentError] for a value that is out of range.
class ScanOptions {
  const ScanOptions({
    this.tryInverted = true,
    this.tryMirrored = true,
    this.maxCodes = 4,
    this.downscaleAbove = 2048,
  });

  /// Also scan the inverted image, for light-on-dark codes. Default true.
  final bool tryInverted;

  /// Also decode the transposed matrix, for mirrored codes. Default true.
  final bool tryMirrored;

  /// Stop after this many codes, ≥ 1. Default 4.
  final int maxCodes;

  /// Images whose longer side exceeds this many pixels (≥ 1) are shrunk by
  /// an integer factor before scanning: ⌈side / downscaleAbove⌉, reduced so
  /// that the smallest finder module stays at least 2 px. Default 2048.
  final int downscaleAbove;
}
