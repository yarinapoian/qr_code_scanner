library;

import 'dart:convert';
import 'dart:io';

import 'package:qr_scan_core/qr_scan_core.dart';

class Fixture {
  Fixture(Map<String, Object?> j)
    : source = j['source']! as String,
      label = j['label']! as String,
      version = j['version']! as int,
      ec = j['ec']! as String,
      mask = j['mask'] as int?,
      expect = (j['expect']! as Map).cast<String, Object?>(),
      matrix = _unpack(j['size']! as int, (j['rows']! as List).cast<String>());

  final String source;
  final String label;
  final int version;
  final String ec;
  final int? mask;
  final Map<String, Object?> expect;
  final BitMatrix matrix;

  static BitMatrix _unpack(int n, List<String> rows) {
    final m = BitMatrix.square(n);
    for (var y = 0; y < n; y++) {
      final bits = BigInt.parse(
        rows[y],
        radix: 16,
      ).toRadixString(2).padLeft(rows[y].length * 4, '0');
      for (var x = 0; x < n; x++) {
        if (bits[x] == '1') m.set(x, y);
      }
    }
    return m;
  }

  @override
  String toString() => '$source "$label" v$version-$ec';
}

List<Fixture> loadFixtures() {
  final raw = jsonDecode(
    File('test/fixtures/oracle_symbols.json').readAsStringSync(),
  ) as List;
  return [for (final j in raw) Fixture((j as Map).cast<String, Object?>())];
}
