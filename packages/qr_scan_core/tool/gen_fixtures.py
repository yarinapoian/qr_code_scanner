#!/usr/bin/env python3
"""Generate oracle symbol fixtures with segno and qrencode.

Deterministic: re-running produces identical output. Writes
test/fixtures/oracle_symbols.json, a list of
  {source, label, version, ec, mask?, expect, rows}
where `expect` is the expected decode result: {"text": ...} or
{"failure": "UnsupportedMode" | "MalformedData", "detail": ...}, and `rows`
are hex-packed module rows (MSB first, dark = 1, no quiet zone).

Usage (from packages/qr_scan_core):
  python3 -m venv tool/.venv && tool/.venv/bin/pip install segno
  tool/.venv/bin/python tool/gen_fixtures.py
qrencode must be on PATH (brew install qrencode).
"""
import json
import random
import subprocess
import sys

import segno

OUT = "test/fixtures/oracle_symbols.json"
rnd = random.Random(18004)


def pack(rows):
    out = []
    for r in rows:
        bits = "".join("1" if v else "0" for v in r)
        bits += "0" * (-len(bits) % 4)
        out.append("%0*x" % (len(bits) // 4, int(bits, 2)))
    return out


def segno_rows(qr):
    return [list(row) for row in qr.matrix_iter(border=0)]


fixtures = []


def add(source, label, rows, version, ec, expect, mask=None):
    fixtures.append({
        "source": source, "label": label, "version": version, "ec": ec,
        "mask": mask, "expect": expect, "size": len(rows), "rows": pack(rows),
    })


def seg(label, content, expect=None, **kw):
    qr = segno.make_qr(content, boost_error=False, **kw)
    add("segno", label, segno_rows(qr), qr.version, qr.error.upper(),
        expect or {"text": content}, qr.mask)


# 1. Every mask × every level, a few versions; each data mode.
for mask in range(8):
    for ec in "LMQH":
        seg(f"numeric m{mask} {ec}", "0123456789" * 3, mode="numeric", error=ec, mask=mask, version=2)
        seg(f"alnum m{mask} {ec}", "HELLO WORLD $%*+-./:", mode="alphanumeric", error=ec, mask=mask, version=3)
        seg(f"byte m{mask} {ec}", "https://example.com/?q=dart", mode="byte", error=ec, mask=mask, version=4)

# 2. Version sweep with random printable text.
alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 -_.:/?=&"
for v in list(range(1, 11)) + [14, 20, 27, 33, 40]:
    ec = "LMQH"[v % 4]
    text = "".join(rnd.choice(alphabet) for _ in range(rnd.randint(1, 15)))
    seg(f"version sweep v{v}", text, version=v, error=ec, mask=v % 8)

# 3. Count-indicator boundaries 9/10 and 26/27 in every mode.
for v in (9, 10, 26, 27):
    seg(f"numeric v{v}", "31415926535", mode="numeric", version=v, error="M")
    seg(f"alnum v{v}", "QR CODE 2015", mode="alphanumeric", version=v, error="M")
    seg(f"byte v{v}", "byte mode", mode="byte", version=v, error="M")

# 4. Character sets and ECI.
seg("utf8 eci", "Привіт, світ ✓", encoding="utf-8", eci=True, error="M")
seg("latin1 eci", "café crème", encoding="iso-8859-1", eci=True, error="M")
seg("utf8 no eci", "Ґанок 🌻", encoding="utf-8", error="M")
seg("cp1251 eci", "Київ", encoding="cp1251", eci=True,
    expect={"failure": "UnsupportedMode", "detail": "ECI 22"}, error="M")
seg("cp1251 no eci (ISO default ECI 3)", "Київ", encoding="cp1251",
    expect={"text": "Київ".encode("cp1251").decode("latin-1")}, error="M")

# 5. Out-of-MVP features from an independent encoder.
seg("kanji", "点茗", mode="kanji", expect={"failure": "UnsupportedMode", "detail": "Kanji"})
seg("hanzi (GB 2312, not in ISO 18004)", "汉字", mode="hanzi",
    expect={"failure": "MalformedData", "detail": "unknown mode indicator 13"})
for i, qr in enumerate(segno.make_sequence("structured append " * 6, symbol_count=2)):
    add("segno", f"structured append {i}", segno_rows(qr), qr.version, qr.error.upper(),
        {"failure": "UnsupportedMode", "detail": "Structured Append"}, qr.mask)

# 6. qrencode: independent generator, own mask selection.
def qrencode(label, text, args, expect=None):
    out = subprocess.run(["qrencode", "-t", "ASCII", "-m", "0", *args, "-o", "-"],
                         input=text.encode("utf-8"), capture_output=True, check=True).stdout.decode()
    rows = [[line[i] == "#" for i in range(0, len(line), 2)] for line in out.splitlines() if line]
    v = (len(rows) - 17) // 4
    ec = args[args.index("-l") + 1] if "-l" in args else "L"
    add("qrencode", label, rows, v, ec, expect or {"text": text})

for v in (1, 2, 5, 7, 12, 20, 31, 40):
    for ec in "LMQH":
        text = "".join(rnd.choice(alphabet) for _ in range(rnd.randint(1, 30)))
        qrencode(f"qrencode v{v} {ec}", text, ["-l", ec, "-v", str(v)])
qrencode("qrencode 8bit utf8", "Слава Україні 🇺🇦", ["-8", "-l", "M"])
qrencode("qrencode mixed modes", "ABC12345678901234567890xyz", ["-l", "Q"])

with open(OUT, "w") as f:
    json.dump(fixtures, f, ensure_ascii=False, indent=0)
print(f"wrote {len(fixtures)} fixtures to {OUT}", file=sys.stderr)
