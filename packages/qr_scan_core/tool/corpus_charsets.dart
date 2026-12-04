import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../test/support/image_io.dart';

const root = 'test/fixtures/corpus';
const outPath = 'test/fixtures/corpus_charset_bytes.json';

bool isImage(String path) {
  return const {
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
  }.contains(p.extension(path).toLowerCase());
}

bool isAscii(String s) {
  for (final c in s.codeUnits) {
    if (c > 0x7F) return false;
  }
  return true;
}

String hex(List<int> bytes) {
  final out = <String>[];
  for (final b in bytes) {
    out.add(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.join(' ');
}

void main() {
  if (!hasZxing) {
    stderr.writeln('ZXingReader is needed: brew install zxing-cpp');
    exit(1);
  }

  final expectations = <String, String>{};
  final files = Directory(root)
      .listSync(recursive: true)
      .whereType<File>()
      .toList();
  files.sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    if (!isImage(f.path)) continue;
    final txt = File(p.setExtension(f.path, '.txt'));
    if (!txt.existsSync()) continue;
    if (isAscii(txt.readAsStringSync())) continue;

    final reads = zxingRead(f.path);
    if (reads.isEmpty) continue;
    expectations[p.relative(f.path, from: root)] = hex(reads.first);
  }

  File(outPath).writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(expectations)}\n',
  );
  stdout.writeln('${expectations.length} photos → $outPath');
}
