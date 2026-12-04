// ignore_for_file: avoid_print
import 'dart:io';

const target = 3000;

void main() {
  final counts = <String, int>{};
  for (final f in Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart')) continue;
    final parts = f.uri.pathSegments;
    final i = parts.indexOf('src');
    final module = i >= 0 && i + 2 < parts.length ? parts[i + 1] : '(api)';
    counts[module] = (counts[module] ?? 0) + _loc(f.readAsLinesSync());
  }
  final total = counts.values.fold(0, (a, b) => a + b);
  for (final e
      in counts.entries.toList()..sort((a, b) => a.key.compareTo(b.key))) {
    print('${e.key.padRight(10)} ${e.value.toString().padLeft(6)}');
  }
  print(
    '${'total'.padRight(10)} ${total.toString().padLeft(6)}  (target ~$target+)',
  );
}

int _loc(List<String> lines) {
  var n = 0;
  var inBlock = false;
  for (final raw in lines) {
    final l = raw.trim();
    if (inBlock) {
      if (l.contains('*/')) inBlock = false;
      continue;
    }
    if (l.isEmpty || l.startsWith('//')) continue;
    if (l.startsWith('/*')) {
      if (!l.contains('*/')) inBlock = true;
      continue;
    }
    n++;
  }
  return n;
}
