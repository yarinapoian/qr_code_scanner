import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../common/results.dart';
import '../common/version.dart';
import 'bit_source.dart';

enum Mode {
  terminator(0x0),
  numeric(0x1),
  alphanumeric(0x2),
  structuredAppend(0x3),
  byte(0x4),
  fnc1First(0x5),
  eci(0x7),
  kanji(0x8),
  fnc1Second(0x9);

  const Mode(this.indicator);

  final int indicator;

  static Mode? fromIndicator(int indicator) {
    for (final m in Mode.values) {
      if (m.indicator == indicator) return m;
    }
    return null;
  }

  int countBits(int versionGroup) {
    switch (this) {
      case Mode.numeric:
        return const [10, 12, 14][versionGroup];
      case Mode.alphanumeric:
        return const [9, 11, 13][versionGroup];
      case Mode.byte:
        return const [8, 16, 16][versionGroup];
      default:
        throw ArgumentError('mode $name has no character count in the MVP');
    }
  }
}

const String alphanumericTable =
    r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';

enum Charset { latin1, utf8 }

class Message {
  Message(this.text, this.bytes);

  final String text;

  final Uint8List bytes;
}

sealed class ParseResult {
  const ParseResult();
}

final class ParseSuccess extends ParseResult {
  const ParseSuccess(this.message);

  final Message message;
}

final class ParseFailure extends ParseResult {
  const ParseFailure(this.failure);

  final ScanFailure failure;
}

abstract final class BitstreamParser {
  static ParseResult parse(List<int> data, Version version) {
    final src = BitSource(data);
    final group = version.countGroup;
    final text = StringBuffer();
    final bytes = BytesBuilder(copy: false);
    Charset? eciCharset;
    var sawTerminator = false;

    ParseResult fail(ScanFailure f) => ParseFailure(f);

    while (src.available >= 4) {
      final indicator = src.read(4);
      final mode = Mode.fromIndicator(indicator);
      if (mode == null) {
        return fail(MalformedData('unknown mode indicator $indicator'));
      }
      switch (mode) {
        case Mode.terminator:
          sawTerminator = true;
        case Mode.numeric:
          final r = _numeric(src, mode.countBits(group));
          if (r == null) {
            return fail(const MalformedData('bad numeric segment'));
          }
          text.write(r);
          bytes.add(ascii.encode(r));
        case Mode.alphanumeric:
          final r = _alphanumeric(src, mode.countBits(group));
          if (r == null) {
            return fail(const MalformedData('bad alphanumeric segment'));
          }
          text.write(r);
          bytes.add(ascii.encode(r));
        case Mode.byte:
          final raw = _bytes(src, mode.countBits(group));
          if (raw == null) return fail(const MalformedData('bad byte segment'));
          final s = decodeBytes(raw, eciCharset);
          if (s == null) {
            return fail(const MalformedData('byte segment is not valid UTF-8'));
          }
          text.write(s);
          bytes.add(raw);
        case Mode.eci:
          final value = _eciDesignator(src);
          if (value == null) {
            return fail(const MalformedData('bad ECI designator'));
          }
          final cs = charsetForEci(value);
          if (cs == null) return fail(UnsupportedMode('ECI $value'));
          eciCharset = cs;
        case Mode.kanji:
          return fail(const UnsupportedMode('Kanji'));
        case Mode.fnc1First:
        case Mode.fnc1Second:
          return fail(const UnsupportedMode('FNC1'));
        case Mode.structuredAppend:
          return fail(const UnsupportedMode('Structured Append'));
      }
      if (sawTerminator) break;
    }

    final padding = _checkPadding(src);
    if (padding != null) return fail(padding);
    return ParseSuccess(Message(text.toString(), bytes.toBytes()));
  }

  static String? _numeric(BitSource src, int countBits) {
    if (src.available < countBits) return null;
    var count = src.read(countBits);
    final sb = StringBuffer();
    while (count > 0) {
      final digits = math.min(3, count);
      final bits = const [0, 4, 7, 10][digits];
      if (src.available < bits) return null;
      final v = src.read(bits);
      if (v >= const [1, 10, 100, 1000][digits]) return null;
      sb.write(v.toString().padLeft(digits, '0'));
      count -= digits;
    }
    return sb.toString();
  }

  static String? _alphanumeric(BitSource src, int countBits) {
    if (src.available < countBits) return null;
    var count = src.read(countBits);
    final sb = StringBuffer();
    while (count > 1) {
      if (src.available < 11) return null;
      final v = src.read(11);
      if (v >= 45 * 45) return null;
      sb.write(alphanumericTable[v ~/ 45]);
      sb.write(alphanumericTable[v % 45]);
      count -= 2;
    }

    if (count == 1) {
      if (src.available < 6) return null;
      final v = src.read(6);
      if (v >= 45) return null;
      sb.write(alphanumericTable[v]);
    }
    return sb.toString();
  }

  static Uint8List? _bytes(BitSource src, int countBits) {
    if (src.available < countBits) return null;
    final count = src.read(countBits);
    if (src.available < count * 8) return null;
    final out = Uint8List(count);
    for (var i = 0; i < count; i++) {
      out[i] = src.read(8);
    }
    return out;
  }

  static int? _eciDesignator(BitSource src) {
    if (src.available < 8) return null;
    final first = src.read(8);
    if (first & 0x80 == 0) return first;
    if (first & 0xC0 == 0x80) {
      if (src.available < 8) return null;
      return ((first & 0x3F) << 8) | src.read(8);
    }
    if (first & 0xE0 == 0xC0) {
      if (src.available < 16) return null;
      return ((first & 0x1F) << 16) | src.read(16);
    }
    return null;
  }

  static Charset? charsetForEci(int value) {
    if (value == 1 || value == 3) return Charset.latin1;
    if (value == 26) return Charset.utf8;
    return null;
  }

  static String? decodeBytes(List<int> raw, Charset? charset) {
    switch (charset) {
      case Charset.latin1:
        return latin1.decode(raw);
      case Charset.utf8:
        return _strictUtf8(raw);
      case null:
        return _strictUtf8(raw) ?? latin1.decode(raw);
    }
  }

  static String? _strictUtf8(List<int> raw) {
    try {
      return const Utf8Decoder().convert(raw);
    } on FormatException {
      return null;
    }
  }

  static ScanFailure? _checkPadding(BitSource src) {
    final toBoundary = src.available % 8;
    if (toBoundary > 0 && src.read(toBoundary) != 0) {
      return const MalformedData('non-zero bits after terminator');
    }
    return null;
  }
}
