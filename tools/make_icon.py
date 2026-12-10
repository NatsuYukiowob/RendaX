#!/usr/bin/env python3
"""產生 App 圖示（RX 字母＋黃色連打條）：SVG → PNG（ImageMagick 7 `magick`）。

全部是幾何圖形（多邊形、取樣成折線的圓弧），不用字型。
輸出到 <out>（預設 repo 的 icon/）：
  icon.svg／icon.png          專案圖示 512，圓角方形、含底色
  launcher_192.png            Android 傳統圖示 192（同上縮小）
  adaptive_fg.png             adaptive 前景 432，透明底，圖形落在中央 66dp 安全圓內
  adaptive_bg.png             adaptive 背景 432，純深墨色
  adaptive_mono.png           adaptive 單色層 432（只看 alpha），重疊處切出細縫

用法：python3 tools/make_icon.py [--variant A|B|C --out DIR] [--check]
  不帶參數：用預設變體重產 icon/。非預設變體一定要給 --out（icon/ 只放出貨的那組）。
  --check：預設變體產到暫存資料夾，與 icon/ 逐位元組比對，一致 exit 0、不一致列出檔名並 exit 1。

SVG 一律用 ImageMagick 7 內建的 MSVG 轉換器（輸入加 `MSVG:` 前綴），不走 rsvg 等外部轉換器，
換機器重跑才會得到相同位元組。icon/ 現有的 PNG 是在 ImageMagick 7.1.2-18 Q16 下產生的；
別的版本可能差幾個位元組，--check 會抓出來。
"""
import argparse
import filecmp
import math
import os
import subprocess
import sys
import tempfile

INK = "#1e1a2b"
CREAM = "#fff6e6"
RED = "#ff5148"
BLUE = "#2fb4e8"
YELLOW = "#ffc233"
MONO = "#ffffff"

# adaptive 圖示：108dp 畫布，安全區是直徑 66dp 的圓 → 432px 上半徑 132px
ADAPTIVE = 432
SAFE_R = ADAPTIVE * 33 / 108

# 構圖參數（單位：字母高 100）
VARIANTS = {
    # A：R 與 X 分開、黃條與字同寬
    "A": dict(stem=25, bowl_h=66, bowl_t=21, leg_w=29, leg_slope=0.75, x_gap=7, x_w=31, x_span=96,
              bar_gap=13, bar_h=17, bar_inset=3, x_tuck=0),
    # B：X 左下腳塞到 R 的腿旁邊（緊排）
    "B": dict(stem=25, bowl_h=66, bowl_t=21, leg_w=29, leg_slope=0.75, x_gap=7, x_w=31, x_span=96,
              bar_gap=13, bar_h=17, bar_inset=3, x_tuck=20),
    # C：筆畫更粗、黃條更粗更短
    "C": dict(stem=29, bowl_h=64, bowl_t=24, leg_w=33, leg_slope=0.7, x_gap=6, x_w=35, x_span=98,
              bar_gap=12, bar_h=21, bar_inset=14, x_tuck=0),
}
DEFAULT_VARIANT = "B"
ICON_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "icon"))
OUTPUTS = ("icon.svg", "icon.png", "launcher_192.png", "adaptive_fg.png", "adaptive_bg.png", "adaptive_mono.png")
MONO_GAP = 5.0  # 單色層：上層筆畫周圍切掉的寬度（字母高 100 的單位）


def arc(cx, cy, r, a0, a1, n=48):
    """從角度 a0 到 a1（度，y 向下）取樣的折線點。"""
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def rounded_rect(x0, y0, x1, y1, r):
    return (arc(x1 - r, y0 + r, r, -90, 0, 12) + arc(x1 - r, y1 - r, r, 0, 90, 12)
            + arc(x0 + r, y1 - r, r, 90, 180, 12) + arc(x0 + r, y0 + r, r, 180, 270, 12))


def clip_outside(poly, a, b, gap):
    """多邊形留在有向直線 a→b 右側（y 向下時的外側）且距離 > gap 的部分（Sutherland–Hodgman）。"""
    dx, dy = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dy)
    nx, ny = dy / ln, -dx / ln  # 順時針多邊形的外法線

    def d(p):
        return (p[0] - a[0]) * nx + (p[1] - a[1]) * ny - gap

    out = []
    for i, p in enumerate(poly):
        q = poly[(i + 1) % len(poly)]
        dp, dq = d(p), d(q)
        if dp > 0:
            out.append(p)
        if (dp > 0) != (dq > 0):
            t = dp / (dp - dq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def minus_convex(poly, cut, gap):
    """poly 去掉「凸多邊形 cut 外擴 gap」的部分，回傳一組可重疊的片（同色填滿時聯集正確）。"""
    pieces = [clip_outside(poly, cut[i], cut[(i + 1) % len(cut)], gap) for i in range(len(cut))]
    return [p for p in pieces if len(p) >= 3]


def clockwise(poly):
    area = sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(poly, poly[1:] + poly[:1]))
    return poly if area > 0 else poly[::-1]  # y 向下時 area>0 即畫面上順時針


def shapes(v):
    """回傳 [(顏色名, 多邊形或 (外框, 洞))...]，由下往上畫；以及 X 兩筆與 R 腿的多邊形（單色層切縫用）。"""
    s, bh, bt = v["stem"], v["bowl_h"], v["bowl_t"]
    ry = bh / 2
    bx = s + 7  # 碗的直段終點
    outer = [(0, 0), (bx, 0)] + arc(bx, ry, ry, -90, 90)[1:-1] + [(bx, bh), (0, bh)]
    ir = ry - bt
    counter = [(s, bt), (bx, bt)] + arc(bx, ry, ir, -90, 90)[1:-1] + [(bx, bh - bt), (s, bh - bt)]
    stem = [(0, 0), (s, 0), (s, 100), (0, 100)]
    leg_top = bh - 10
    lx = s - 3
    k = v["leg_slope"]
    leg = [(lx, leg_top), (lx + v["leg_w"], leg_top),
           (lx + v["leg_w"] + k * (100 - leg_top), 100), (lx + k * (100 - leg_top), 100)]
    r_right = leg[2][0]
    x0 = r_right + v["x_gap"] - v["x_tuck"]
    w, span = v["x_w"], v["x_span"]
    blue = [(x0 + span - w, 0), (x0 + span, 0), (x0 + w, 100), (x0, 100)]
    red = [(x0, 0), (x0 + w, 0), (x0 + span, 100), (x0 + span - w, 100)]
    right = x0 + span
    bar_y = 100 + v["bar_gap"]
    bi = v["bar_inset"]
    bar = rounded_rect(bi, bar_y, right - bi, bar_y + v["bar_h"], v["bar_h"] / 2)
    items = [("blue", blue), ("red", red), ("cream", stem), ("cream", (outer, counter)), ("cream", leg),
             ("yellow", bar)]
    return items, dict(blue=blue, red=red, leg=leg), (right, bar_y + v["bar_h"])


def mono_shapes(v):
    items, parts, size = shapes(v)
    red, blue, leg = (clockwise(parts[k]) for k in ("red", "blue", "leg"))
    out = []
    # 藍筆：去掉紅筆（外擴）與 R 腿（外擴）
    for piece in minus_convex(blue, red, MONO_GAP):
        out += [("mono", p) for p in minus_convex(clockwise(piece), leg, MONO_GAP)]
    # 紅筆：去掉 R 腿（只有緊排時才碰得到）
    out += [("mono", p) for p in minus_convex(red, leg, MONO_GAP)]
    out += [("mono", g) for c, g in items if c in ("cream", "yellow")]
    return out, size


def all_points(items):
    for _, g in items:
        polys = g if isinstance(g, tuple) else (g,)
        for poly in polys:
            yield from poly


def path_d(poly, tf):
    return "M" + " L".join("%.2f,%.2f" % tf(p) for p in poly) + " Z"


COLORS = dict(blue=BLUE, red=RED, cream=CREAM, yellow=YELLOW, mono=MONO)


def svg(items, size, tf, bg=None, bg_radius=0):
    out = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % ((size,) * 4)]
    if bg:
        if bg_radius:
            out.append('<path fill="%s" d="%s"/>' % (bg, path_d(rounded_rect(0, 0, size, size, bg_radius), lambda p: p)))
        else:
            out.append('<rect width="%d" height="%d" fill="%s"/>' % (size, size, bg))
    for color, g in items:
        if isinstance(g, tuple):
            d = " ".join(path_d(p, tf) for p in g)
            out.append('<path fill="%s" fill-rule="evenodd" d="%s"/>' % (COLORS[color], d))
        else:
            out.append('<path fill="%s" d="%s"/>' % (COLORS[color], path_d(g, tf)))
    out.append("</svg>\n")
    return "\n".join(out)


def fit(content_size, canvas, scale_px):
    """把內容（寬,高）以每單位 scale_px 像素放在畫布正中。"""
    w, h = content_size
    ox, oy = (canvas - w * scale_px) / 2, (canvas - h * scale_px) / 2
    return lambda p: (ox + p[0] * scale_px, oy + p[1] * scale_px)


def to_png(svg_text, png_path, tmpdir):
    svg_path = os.path.join(tmpdir, "in.svg")
    with open(svg_path, "w", encoding="utf-8") as f:
        f.write(svg_text)
    subprocess.run(["magick", "-background", "none", "MSVG:" + svg_path, "-strip",
                    "-define", "png:exclude-chunks=date,time", "PNG32:" + png_path], check=True)


def generate(v, out):
    items, _, size = shapes(v)
    mono, _ = mono_shapes(v)
    w, h = size

    # adaptive：整個圖形（最遠的頂點）落在安全圓內，留 2% 餘裕
    c = ADAPTIVE / 2
    far = max(math.hypot(x - w / 2, y - h / 2) for x, y in all_points(items))
    k = SAFE_R * 0.98 / far
    tf = fit(size, ADAPTIVE, k)
    assert max(math.hypot(x - c, y - c) for x, y in map(tf, all_points(items + mono))) <= SAFE_R
    os.makedirs(out, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        to_png(svg(items, ADAPTIVE, tf), os.path.join(out, "adaptive_fg.png"), tmp)
        to_png(svg(mono, ADAPTIVE, tf), os.path.join(out, "adaptive_mono.png"), tmp)
        to_png(svg([], ADAPTIVE, tf, bg=INK), os.path.join(out, "adaptive_bg.png"), tmp)

        # 專案圖示／傳統圖示：圓角方形底，圖形寬佔 72%
        for px, name in ((512, "icon"), (192, "launcher_192")):
            tf = fit(size, px, px * 0.72 / w)
            text = svg(items, px, tf, bg=INK, bg_radius=px * 0.2)
            to_png(text, os.path.join(out, name + ".png"), tmp)
            if name == "icon":
                with open(os.path.join(out, "icon.svg"), "w", encoding="utf-8") as f:
                    f.write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--variant", default=DEFAULT_VARIANT, choices=sorted(VARIANTS))
    ap.add_argument("--out", help="輸出資料夾；預設變體可省略（＝repo 的 icon/）")
    ap.add_argument("--check", action="store_true", help="預設變體重產到暫存資料夾，與 icon/ 逐位元組比對")
    args = ap.parse_args()
    if args.check:
        if args.out or args.variant != DEFAULT_VARIANT:
            ap.error("--check 只比對預設變體與 icon/，不能和 --variant／--out 一起用")
        with tempfile.TemporaryDirectory() as tmp:
            generate(VARIANTS[DEFAULT_VARIANT], tmp)
            bad = [f for f in OUTPUTS
                   if not os.path.exists(os.path.join(ICON_DIR, f))
                   or not filecmp.cmp(os.path.join(tmp, f), os.path.join(ICON_DIR, f), shallow=False)]
        if bad:
            print("icon mismatch: " + " ".join(bad), file=sys.stderr)
            return 1
        print("icon ok: %d files" % len(OUTPUTS))
        return 0
    if args.out is None and args.variant != DEFAULT_VARIANT:
        ap.error("非預設變體（%s）要用 --out 指定輸出資料夾：icon/ 是出貨的圖，只放預設變體 %s"
                 % (args.variant, DEFAULT_VARIANT))
    generate(VARIANTS[args.variant], args.out or ICON_DIR)
    return 0


if __name__ == "__main__":
    sys.exit(main())
