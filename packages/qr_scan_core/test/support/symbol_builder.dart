library;

import 'package:qr_scan_core/src/common/bit_matrix.dart';
import 'package:qr_scan_core/src/common/version.dart';
import 'package:qr_scan_core/src/decode/codeword_placement.dart';
import 'package:qr_scan_core/src/decode/mask.dart';

import 'oracle_qr.dart';
import 'symbols.dart';

int carryLessMul(int a, int b) {
  var r = 0;
  var x = a;
  var y = b;
  while (y > 0) {
    if (y & 1 != 0) r ^= x;
    x <<= 1;
    if (x & 0x100 != 0) x ^= 0x11D;
    y >>= 1;
  }
  return r;
}

List<int> generatorPolynomial(int degree) {
  var g = <int>[1];
  var alphaI = 1;
  for (var i = 0; i < degree; i++) {
    final next = List<int>.filled(g.length + 1, 0);
    for (var k = 0; k < g.length; k++) {
      next[k] ^= g[k];
      next[k + 1] ^= carryLessMul(g[k], alphaI);
    }
    g = next;
    alphaI = carryLessMul(alphaI, 2);
  }
  return g;
}

List<int> ecCodewords(List<int> data, int ecCount) {
  final g = generatorPolynomial(ecCount);
  final r = List<int>.of(data);
  r.addAll(List<int>.filled(ecCount, 0));
  for (var i = 0; i < data.length; i++) {
    final factor = r[i];
    if (factor == 0) continue;
    for (var k = 0; k < g.length; k++) {
      r[i + k] ^= carryLessMul(g[k], factor);
    }
  }
  return r.sublist(data.length);
}

const int v1LowDataCodewords = 19;

const int v1LowEcCodewords = 7;

BitMatrix v1LowSymbolWithData(List<int> data) {
  if (data.length != v1LowDataCodewords) {
    throw ArgumentError('v1-L holds 19 data codewords');
  }
  final v = Version.byNumber(1);
  final oracle = oracleEncode('X', ec: OracleEc.l, mask: 0);
  final symbol = matrixOf(oracle);

  final old = CodewordPlacement.read(DataMask.unmask(symbol, v, 0), v);
  final wanted = List<int>.of(data);
  wanted.addAll(ecCodewords(data, v1LowEcCodewords));
  for (var i = 0; i < wanted.length; i++) {
    final diff = old[i] ^ wanted[i];
    if (diff != 0) corruptCodeword(symbol, v, i, diff);
  }
  return symbol;
}
