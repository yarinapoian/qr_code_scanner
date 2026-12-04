#!/usr/bin/env bash
# Downloads the ZXing QR "blackbox" test images (Apache License 2.0) into
# test/fixtures/corpus/zxing/ (gitignored). Pinned to one commit so the corpus
# never changes under the tests. Each image has a sidecar .txt with the
# expected text. Usage (from packages/qr_scan_core): tool/fetch_corpus.sh
set -euo pipefail
SHA=56b8a9a7b53392097891463023a26c406b422225
BASE="https://raw.githubusercontent.com/zxing/zxing/$SHA/core/src/test/resources/blackbox"
API="https://api.github.com/repos/zxing/zxing/contents/core/src/test/resources/blackbox"
DEST="test/fixtures/corpus/zxing"
for set in qrcode-1 qrcode-2 qrcode-3 qrcode-4 qrcode-5 qrcode-6; do
  mkdir -p "$DEST/$set"
  names=$(curl -fsS "$API/$set?ref=$SHA" | python3 -c 'import sys,json; print("\n".join(x["name"] for x in json.load(sys.stdin)))')
  for f in $names; do
    [ -f "$DEST/$set/$f" ] || curl -fsS -o "$DEST/$set/$f" "$BASE/$set/$f"
  done
  echo "$set: $(ls "$DEST/$set" | grep -c -E '\.(png|jpg|gif)$') images"
done
