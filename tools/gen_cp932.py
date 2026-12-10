#!/usr/bin/env python3
"""產生 src/text/cp932_table.gd（CP932 雙位元組 → UTF-16 碼位對照表）。

無參數：重新產生檔案。--check：比對現有檔案與重新計算的表，一致 exit 0。
"""
import base64
import os
import re
import struct
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "text", "cp932_table.gd")
LEADS = list(range(0x81, 0xA0)) + list(range(0xE0, 0xFD))
TRAILS = list(range(0x40, 0x7F)) + list(range(0x80, 0xFD))


def build() -> bytes:
    out = bytearray()
    for l in LEADS:
        for t in TRAILS:
            try:
                s = bytes([l, t]).decode("cp932")
            except UnicodeDecodeError:
                out += struct.pack("<H", 0)
                continue
            assert len(s) == 1 and ord(s) <= 0xFFFF, (hex(l), hex(t), s)
            out += struct.pack("<H", ord(s))
    assert len(out) == 60 * 188 * 2
    return bytes(out)


def defined(raw: bytes) -> int:
    return sum(1 for i in range(0, len(raw), 2) if raw[i] or raw[i + 1])


def main() -> int:
    raw = build()
    if "--check" in sys.argv[1:]:
        with open(OUT, encoding="utf-8") as f:
            m = re.search(r'const B64: String = "([A-Za-z0-9+/=]*)"', f.read())
        if not m or base64.b64decode(m.group(1)) != raw:
            print("cp932 table mismatch", file=sys.stderr)
            return 1
        print("cp932 table ok: %d defined" % defined(raw))
        return 0
    b64 = base64.b64encode(raw).decode("ascii")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("class_name Cp932Table\nextends RefCounted\n")
        f.write("## 由 tools/gen_cp932.py 產生，不要手改。\n")
        f.write("## 60 個 lead（0x81-0x9F、0xE0-0xFC）x 188 個 trail（0x40-0x7E、0x80-0xFC），每格 u16 little-endian，0 = 無對應。\n\n")
        f.write('const B64: String = "%s"\n' % b64)
    print("wrote %s (%d defined)" % (os.path.normpath(OUT), defined(raw)))
    return 0


sys.exit(main())
