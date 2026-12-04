import 'dart:math' as math;
import 'dart:typed_data';

abstract final class Gf256 {
  static const int primitive = 0x11D;

  static const int size = 256;

  static const int multiplicativeOrder = size - 1;

  static const int maxElement = size - 1;

  static final Uint8List _exp = _buildExp();
  static final Uint8List _log = _buildLog();

  static Uint8List _buildExp() {
    final t = Uint8List(2 * size);
    var x = 1;
    for (var i = 0; i < multiplicativeOrder; i++) {
      t[i] = x;
      x <<= 1;
      if (x >= size) x ^= primitive;
    }
    for (var i = multiplicativeOrder; i < t.length; i++) {
      t[i] = t[i - multiplicativeOrder];
    }
    return t;
  }

  static Uint8List _buildLog() {
    final t = Uint8List(size);
    for (var i = 0; i < multiplicativeOrder; i++) {
      t[_exp[i]] = i;
    }
    return t;
  }

  static void _checkElement(int a) {
    if (a < 0 || a > maxElement) {
      throw RangeError.range(a, 0, maxElement, 'element');
    }
  }

  static int add(int a, int b) {
    _checkElement(a);
    _checkElement(b);
    return a ^ b;
  }

  static int mul(int a, int b) {
    _checkElement(a);
    _checkElement(b);
    if (a == 0 || b == 0) return 0;
    return _exp[_log[a] + _log[b]];
  }

  static int div(int a, int b) {
    _checkElement(a);
    _checkElement(b);
    if (b == 0) throw ArgumentError('division by zero in GF(256)');
    if (a == 0) return 0;
    return _exp[_log[a] + multiplicativeOrder - _log[b]];
  }

  static int inv(int a) => div(1, a);

  static int expAlpha(int e) => _exp[e % multiplicativeOrder];
}

class GfPoly {
  GfPoly(List<int> lowToHigh) : coefficients = _trim(lowToHigh);

  factory GfPoly.fromHighToLow(List<int> highToLow) {
    return GfPoly(highToLow.reversed.toList());
  }

  final List<int> coefficients;

  static List<int> _trim(List<int> c) {
    var n = c.length;
    while (n > 0 && c[n - 1] == 0) {
      n--;
    }
    for (var i = 0; i < n; i++) {
      Gf256._checkElement(c[i]);
    }
    return List.unmodifiable(c.sublist(0, n));
  }

  int get degree => coefficients.length - 1;

  bool get isZero => coefficients.isEmpty;

  int evaluateAt(int x) {
    var r = 0;
    for (var i = coefficients.length - 1; i >= 0; i--) {
      r = Gf256.mul(r, x) ^ coefficients[i];
    }
    return r;
  }

  GfPoly operator *(GfPoly other) {
    assert(!isZero && !other.isZero);
    final r = List<int>.filled(degree + other.degree + 1, 0);
    for (var i = 0; i < coefficients.length; i++) {
      final a = coefficients[i];
      if (a == 0) continue;
      for (var j = 0; j < other.coefficients.length; j++) {
        r[i + j] ^= Gf256.mul(a, other.coefficients[j]);
      }
    }
    return GfPoly(r);
  }

  GfPoly truncate(int n) {
    return GfPoly(coefficients.sublist(0, math.min(n, coefficients.length)));
  }

  GfPoly derivative() {
    final out = <int>[];
    for (var i = 1; i < coefficients.length; i++) {
      out.add(i.isOdd ? coefficients[i] : 0);
    }
    return GfPoly(out);
  }

  @override
  String toString() => 'GfPoly($coefficients)';
}
