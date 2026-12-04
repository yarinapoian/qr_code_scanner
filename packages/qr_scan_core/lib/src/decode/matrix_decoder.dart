import 'dart:typed_data';

import '../common/bit_matrix.dart';
import '../common/results.dart';
import '../common/version.dart';
import 'bitstream.dart';
import 'codeword_placement.dart';
import 'data_blocks.dart';
import 'format_info.dart';
import 'mask.dart';
import 'reed_solomon.dart';
import 'version_info.dart';

/// Decodes a sampled module matrix (one cell per module, dark = true).
abstract final class QrMatrixDecoder {
  /// Decodes [matrix]; with [tryMirrored] it also tries the transposed
  /// matrix. When both orientations fail, the normal orientation's failure is
  /// returned, unless the mirrored attempt got past Reed–Solomon.
  static DecodeResult decode(BitMatrix matrix, {bool tryMirrored = true}) {
    final normal = _decodeOriented(matrix, mirrored: false);
    if (normal is DecodeSuccess || !tryMirrored) return normal;

    final mirrored = _decodeOriented(matrix.transposed(), mirrored: true);
    switch (mirrored) {
      case DecodeSuccess():
        return mirrored;
      case DecodeFailure(:final failure):
        if (_passedErrorCorrection(failure)) return mirrored;
        return normal;
    }
  }

  static bool _passedErrorCorrection(ScanFailure f) {
    return f is MalformedData || f is UnsupportedMode;
  }

  static DecodeResult _decodeOriented(BitMatrix m, {required bool mirrored}) {
    if (m.width != m.height) {
      return const DecodeFailure(GeometryRejected('matrix is not square'));
    }
    final sized = Version.forSize(m.width);
    if (sized == null) {
      return DecodeFailure(GeometryRejected('invalid symbol size ${m.width}'));
    }

    final format = FormatInfoCodec.decode(FormatInfoCodec.read(m));
    if (format == null) return const DecodeFailure(FormatInfoUnreadable());

    final version = sized;
    final mismatch = _versionMismatch(m, sized);
    if (mismatch != null) return DecodeFailure(mismatch);

    final unmasked = DataMask.unmask(m, version, format.mask);
    final raw = CodewordPlacement.read(unmasked, version);

    final blocks = DataBlocks.deinterleave(raw, version, format.ecLevel);
    var corrected = 0;
    final data = BytesBuilder(copy: false);
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      final n = ReedSolomon.correct(b.codewords, b.ecCount);
      if (n == null) return DecodeFailure(TooManyErrors(blockIndex: i));
      corrected += n;
      data.add(Uint8List.sublistView(b.codewords, 0, b.dataCount));
    }

    final parsed = BitstreamParser.parse(data.toBytes(), version);
    switch (parsed) {
      case ParseFailure(:final failure):
        return DecodeFailure(failure);
      case ParseSuccess(:final message):
        return DecodeSuccess(
          _code(message, version, format, corrected, mirrored),
        );
    }
  }

  static VersionMismatch? _versionMismatch(BitMatrix m, Version sized) {
    if (!sized.hasVersionInfo) return null;

    final reading = VersionInfoCodec.decode(VersionInfoCodec.read(m));
    switch (reading) {
      case VersionInfoUnreadable():
        return null;
      case VersionInfoRead(:final version):
        if (version == sized.number) return null;
        return VersionMismatch(
          versionFromInfo: version,
          versionFromSize: sized.number,
        );
    }
  }

  static QrCode _code(
    Message msg,
    Version version,
    FormatInfo format,
    int corrected,
    bool mirrored,
  ) {
    return QrCode(
      text: msg.text,
      bytes: msg.bytes,
      version: version.number,
      ecLevel: format.ecLevel,
      mask: format.mask,
      correctedErrors: corrected,
      mirrored: mirrored,
    );
  }
}
