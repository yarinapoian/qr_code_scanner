import '../common/bit_matrix.dart';
import '../common/version.dart';
import 'format_info.dart' show bchRemainder, bitCount;

sealed class VersionInfoReading {
  const VersionInfoReading();
}

final class VersionInfoRead extends VersionInfoReading {
  const VersionInfoRead(this.version, this.bitErrors);

  final int version;

  final int bitErrors;
}

final class VersionInfoUnreadable extends VersionInfoReading {
  const VersionInfoUnreadable();
}

abstract final class VersionInfoCodec {
  static const int generator = 0x1F25;

  static const int maxBitErrors = 3;

  static final List<int> validCodewords = _buildValidCodewords();

  static List<int> _buildValidCodewords() {
    final out = <int>[];
    for (var v = Version.firstWithVersionInfo; v <= Version.maxNumber; v++) {
      out.add(encode(v));
    }
    return List.unmodifiable(out);
  }

  static int encode(int version) {
    RangeError.checkValueInInterval(
      version,
      Version.firstWithVersionInfo,
      Version.maxNumber,
      'version',
    );
    return (version << 12) | bchRemainder(version << 12, generator, 12);
  }

  static VersionInfoReading decode(List<int> readings) {
    var best = -1;
    var bestDistance = 19;
    for (final r in readings) {
      for (var i = 0; i < validCodewords.length; i++) {
        final d = bitCount(r ^ validCodewords[i]);
        if (d < bestDistance) {
          bestDistance = d;
          best = i + Version.firstWithVersionInfo;
        }
      }
    }
    if (bestDistance > maxBitErrors) return const VersionInfoUnreadable();
    return VersionInfoRead(best, bestDistance);
  }

  static List<int> read(BitMatrix m) {
    final n = m.height;
    var bl = 0;
    var tr = 0;
    for (var i = 17; i >= 0; i--) {
      final a = n - 11 + i % 3;
      final b = i ~/ 3;
      bl = (bl << 1) | (m.get(b, a) ? 1 : 0);
      tr = (tr << 1) | (m.get(a, b) ? 1 : 0);
    }
    return [bl, tr];
  }
}
