"""Default Skin 產生器：扁平向量風的最小一套素材——演奏畫面（音符、軌道、判定字、魂槽、鼓面、分數與連段數字、打擊音），以及選曲與成績畫面（條、難度面板與卡、牌、王冠段位、成績面板與數字、背景）。

用法：python3 -B tools/default_skin.py <輸出皮膚資料夾> [步驟名 ...] [--zip <zip 檔>]（只重畫列出的步驟；步驟名＝下面的函式名）
--zip：步驟跑完後把輸出資料夾打成 zip（路徑相對皮膚根、不含目錄項）。位元組可重現：名字排序、時間戳固定 1980-01-01、權限固定、
不壓縮（PNG 已壓過，也不依賴 zlib 版本）。只能配完整產生、輸出資料夾要是空的、zip 不能在輸出資料夾裡（否則直接退出）。要打包進 APK 的版本放在 skins/default.zip。
需要 ImageMagick 7（magick）與 Noto Sans CJK JP（判定字、魂、クリア）。全部圖形在這裡畫，不讀任何現成皮膚。

畫布尺寸與格子切法照程式讀圖的方式（src/view/fx/*.gd 的 src 矩形計算、data/layout.json 的錨點），所以 layout 不用改：
- Notes/Normal/<face>/<i>.png：195×195（10 是 390×195）。i：0 咚、1 咔、2 大咚、3 大咔、4–6 黃條頭身尾、7–9 大黃條、10 氣球。
  face：0 平常、1 連段 10 起的拍點、2 Go-Go（notes.gd face()）。這裡不畫表情，用核心的亮環表現拍點。
- Judge.png 150×450：三列 良／可／不可（judge_text.gd）。
- Gauge/Gauge_Base.png 1195×756：9 列 84 高，0–2 紅槽（norma 80／70／60）、3–5 青槽、6–8 刻度層（gauge.gd gauge_row）。
  填充區＝layout gauge_fill 減 gauge 原點：x 13..1063、紅段 y 45..78、クリア 段 y 12..78，一格 21 寬。
- Gauge/Gauge_Light.png 126×66：6 欄 21 寬；下半 33 高 紅／青／黃短格，第 3–5 欄整欄高格（gauge.gd gauge_cell）。
- MiniTaiko/MiniTaiko.png 180×1000：5 格 200 高：鼓身、右面、左面、右邊、左邊（taiko_panel.gd、drum_pad.gd frame_of）。
- Effects/Hit_Effects.png：格寬＝圖高 195，4 格：良、可、大良、大可（hit_disc.gd）。
- MiniTaiko/Combo_Number.png 660×234（10×3 格 66×78；列 0 白 10–49、1 銀 50–99、2 金 100＋，推進 51）、
  Score.png 390×150（10×3 格 39×50；列 0 白＝分數、1 橘＝加分字、2 青，推進 30）、Combo_MiniText 134×47、
  Background_Score 499×264（底板 (0,8)–(304,64)）（taiko_panel.gd、score_add.gd）。
- Sound/Taiko/0.Taiko/don.ogg、ka.ogg、Sound/Taiko/Balloon.ogg：合成的打擊音。內容是 WAV（SkinLoader 看檔頭 magic，
  路徑寫死在 SkinLoader.REQUIRED 與 play_session.gd；手機 SoundPool 吃 WAV，現成皮膚也是這樣）。
"""
import math
import os
import random
import shutil
import struct
import subprocess
import sys
import wave
import zipfile
from pathlib import Path

S = 4  # 超取樣倍率：放大畫再縮回 1×
FONT = "Noto-Sans-CJK-JP-Black"

INK = "#1e1a2b"
CREAM = "#fff6e6"
DON = "#ff5148"
KA = "#2fb4e8"
ROLL = "#ffc233"
BALLOON = "#ff8a2a"
LANE = "#2b2740"
LANE_DARK = "#1c1929"
SE_ROW = "#3a3555"
PANEL = "#3a2f52"
PANEL_PLATE = "#4a3e68"
GAUGE_RED = "#ff4a5a"
GAUGE_RED_EMPTY = "#4a2333"
GAUGE_BLUE_EMPTY = "#1f3a4a"
CLEAR_YELLOW = "#ffd23a"
CLEAR_EMPTY = "#4d4220"

NOTE = 195
SMALL_R, BIG_R = 52, 80  # 音符外緣半徑（含描邊）
INK_W = 5
RIM = 9  # 奶油色外圈寬


# magick 預設把建檔／改檔時間寫進 PNG（tEXt date:*、tIME）→ 同樣的輸入每次位元組都不同。拿掉這些塊，產物才可重現
PNG_OUT = ["-strip", "-define", "png:exclude-chunks=date,time"]


def s(v: float) -> str:
    return f"{v * S:g}"


def circle(cx, cy, r, fill, stroke="none", sw=0):
    return ["-fill", fill, "-stroke", stroke, "-strokewidth", s(sw), "-draw", f"circle {s(cx)},{s(cy)} {s(cx + r)},{s(cy)}"]


def rect(x0, y0, x1, y1, fill, rad=0, stroke="none", sw=0):
    """x1、y1 不含（magick 的 rectangle 右下角含在內 → 放大後減 1 個超取樣像素）。"""
    e1, f1 = f"{x1 * S - 1:g}", f"{y1 * S - 1:g}"
    prim = f"roundrectangle {s(x0)},{s(y0)} {e1},{f1} {s(rad)},{s(rad)}" if rad else \
        f"rectangle {s(x0)},{s(y0)} {e1},{f1}"
    return ["-fill", fill, "-stroke", stroke, "-strokewidth", s(sw), "-draw", prim]


def path(d, fill, stroke="none", sw=0):
    return ["-fill", fill, "-stroke", stroke, "-strokewidth", s(sw), "-draw", f"path '{d}'"]


def text(cx, cy, w, h, txt, size, fill, stroke=INK, sw=0):
    """在 w×h 畫布上以 (cx, cy) 為中心寫字；描邊先畫、填色後畫，邊才不會吃進字裡。"""
    at = f"{'+' if cx - w / 2 >= 0 else ''}{s(cx - w / 2)}{'+' if cy - h / 2 >= 0 else ''}{s(cy - h / 2)}"
    out = ["-font", FONT, "-pointsize", s(size), "-gravity", "center"]
    if sw:
        out += ["-fill", stroke, "-stroke", stroke, "-strokewidth", s(sw), "-annotate", at, txt]
    out += ["-fill", fill, "-stroke", "none", "-annotate", at, txt, "-gravity", "NorthWest"]
    return out


def glow(w, h, ops, blur):
    """ops 畫在獨立圖層、模糊後疊回（光暈）。"""
    return ["(", "-size", f"{s(w)}x{s(h)}", "xc:none", *ops, "-blur", f"0x{s(blur)}", ")", "-composite"]


def render(out: Path, w: int, h: int, ops: list):
    out.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["magick", "-size", f"{s(w)}x{s(h)}", "xc:none", *ops,
           "-filter", "Box", "-resize", f"{w}x{h}!", "-depth", "8", *PNG_OUT, f"PNG32:{out}"]
    subprocess.run(cmd, check=True)


def half_disc(cx, cy, r, right):
    sweep = 1 if right else 0
    return f"M {s(cx)},{s(cy - r)} A {s(r)},{s(r)} 0 0,{sweep} {s(cx)},{s(cy + r)} Z"


def half_ring(cx, cy, r_out, r_in, right):
    a, b = (1, 0) if right else (0, 1)
    return (f"M {s(cx)},{s(cy - r_out)} A {s(r_out)},{s(r_out)} 0 0,{a} {s(cx)},{s(cy + r_out)} "
            f"L {s(cx)},{s(cy + r_in)} A {s(r_in)},{s(r_in)} 0 0,{b} {s(cx)},{s(cy - r_in)} Z")


# ---------- 音符 ----------

def note(cx, cy, r, color, face):
    core = r - INK_W - RIM
    ops = circle(cx, cy, r - INK_W / 2, CREAM, INK, INK_W)
    ops += circle(cx, cy, core, color)
    if face >= 1:  # 拍點：核心內一圈亮環
        ops += circle(cx, cy, core * 0.62, "none", "#ffffff99", core * 0.12)
    if face == 2:  # Go-Go：再亮一點、中心加點
        ops += circle(cx, cy, core * 0.22, "#ffffffcc")
    ops += path(f"M {s(cx - core * 0.62)},{s(cy - core * 0.30)} A {s(core * 0.7)},{s(core * 0.7)} 0 0,1 "
                f"{s(cx - core * 0.05)},{s(cy - core * 0.80)}", "none", "#ffffff88", core * 0.13)
    return ops


def roll_body(r):
    c = NOTE / 2
    return rect(-INK_W, c - r + INK_W / 2, NOTE + INK_W, c + r - INK_W / 2, ROLL, stroke=INK, sw=INK_W)


def roll_cap(r):
    """圓頭在畫布左緣（notes.gd roll_cap_rect 以左緣對齊 tail）；只描弧，接身體那條直邊不描。"""
    c, rr = NOTE / 2, r - INK_W / 2
    arc = f"M 0,{s(c - rr)} A {s(rr)},{s(rr)} 0 0,1 0,{s(c + rr)}"
    return path(arc + " Z", ROLL) + path(arc, "none", INK, INK_W)


def balloon(face):
    c = NOTE / 2
    bx, br = 292, 64
    r = br - INK_W
    # 頸從音符這端細、往氣球平滑變粗。外框要是聯集的輪廓：先用兩倍粗的線描全部、再只填色蓋掉內半圈
    # 頸在圓上 θ＝50° 那一點接上去，最後一段沿圓的切線進來 → 接縫沒有折角；收尾繞進圓心（被圓的填色蓋掉）
    th = math.radians(50)
    px, py = bx - r * math.cos(th), r * math.sin(th)
    qx, qy = px - 40 * math.sin(th), py - 40 * math.cos(th)
    neck = (f"M {s(140)},{s(c - 9)} C {s(185)},{s(c - 9)} {s(qx)},{s(c - qy)} {s(px)},{s(c - py)} "
            f"L {s(bx)},{s(c)} L {s(px)},{s(c + py)} "
            f"C {s(qx)},{s(c + qy)} {s(185)},{s(c + 9)} {s(140)},{s(c + 9)} Z")
    ops = path(neck, INK, INK, INK_W * 2) + circle(bx, c, r, INK, INK, INK_W * 2)
    ops += path(neck, BALLOON) + circle(bx, c, r, BALLOON)
    ops += path(f"M {s(bx - br * 0.55)},{s(c - br * 0.25)} A {s(br * 0.6)},{s(br * 0.6)} 0 0,1 "
                f"{s(bx - br * 0.05)},{s(c - br * 0.65)}", "none", "#ffffff88", br * 0.11)
    ops += note(c, c, SMALL_R, BALLOON, face)
    return ops


def notes(root: Path):
    c = NOTE / 2
    d = root / "Image/04.EnsoGame/Notes"
    for face in range(3):
        f = d / "Normal" / str(face)
        render(f / "0.png", NOTE, NOTE, note(c, c, SMALL_R, DON, face))
        render(f / "1.png", NOTE, NOTE, note(c, c, SMALL_R, KA, face))
        render(f / "2.png", NOTE, NOTE, note(c, c, BIG_R, DON, face))
        render(f / "3.png", NOTE, NOTE, note(c, c, BIG_R, KA, face))
        render(f / "4.png", NOTE, NOTE, note(c, c, SMALL_R, ROLL, face))
        render(f / "5.png", NOTE, NOTE, roll_body(SMALL_R))
        render(f / "6.png", NOTE, NOTE, roll_cap(SMALL_R))
        render(f / "7.png", NOTE, NOTE, note(c, c, BIG_R, ROLL, face))
        render(f / "8.png", NOTE, NOTE, roll_body(BIG_R))
        render(f / "9.png", NOTE, NOTE, roll_cap(BIG_R))
        render(f / "10.png", NOTE * 2, NOTE, balloon(face))
    render(d / "JudgementFrame.png", NOTE, NOTE,
           circle(c, c, SMALL_R - 2, "#ffffff10", "#ffffffa0", 4) + circle(c, c, BIG_R - 2, "none", "#ffffff50", 3))


# ---------- 軌道 ----------

LANE_W = 1426


def lane(root: Path):
    d = root / "Image/04.EnsoGame"
    # lane [494,276,1426,264]、lane_band y 288..483、se_row y 489..529 → 圖內 y 12..207、213..253
    render(d / "Lane/Background_1P.png", LANE_W, 264,
           rect(0, 0, LANE_W, 264, INK) + rect(0, 12, LANE_W, 207, LANE) + rect(0, 213, LANE_W, 253, SE_ROW)
           + rect(0, 12, LANE_W, 15, "#ffffff14") + rect(0, 204, LANE_W, 207, "#00000040"))
    render(d / "Bar.png", 3, 198, rect(0, 0, 3, 198, "#ffffffb0"))
    # 以下都是加算混色（lane.gd GOGO、lane_flash.gd）：黑＝不變，只畫軌道帶 y 12..207
    for name, color in (("GoGo", "#7a2058"), ("Red", "#8a2216"), ("Blue", "#0f4c80"), ("Yellow", "#6e5c12")):
        ops = ["(", "-size", f"{s(LANE_W)}x{s(195)}", f"gradient:{color}-#000000", "-rotate", "-90",
               "-resize", f"{s(LANE_W)}x{s(195)}!", ")", "-geometry", f"+0+{s(12)}", "-composite"]
        render(d / f"Lane/{name}.png", LANE_W, 219, rect(0, 0, LANE_W, 219, "#000000") + ops)


# ---------- 判定字、打擊光 ----------

def judge(root: Path):
    d = root / "Image/04.EnsoGame"
    ops = text(75, 75, 150, 450, "良", 92, CLEAR_YELLOW, sw=14)
    ops += text(75, 225, 150, 450, "可", 92, "#ffffff", sw=14)
    ops += text(75, 375, 150, 450, "不可", 64, "#8fd3ff", sw=12)
    render(d / "Judge.png", 150, 450, ops)
    ops = []
    for col, (color, r) in enumerate(((CLEAR_YELLOW, SMALL_R + 8), ("#ffffff", SMALL_R + 8),
                                      (CLEAR_YELLOW, BIG_R + 8), ("#ffffff", BIG_R + 8))):
        cx = col * NOTE + NOTE / 2
        ops += glow(NOTE * 4, NOTE, circle(cx, NOTE / 2, r, color + "c0"), 8)
        ops += circle(cx, NOTE / 2, r - 14, color + "60")
    render(d / "Effects/Hit_Effects.png", NOTE * 4, NOTE, ops)


# ---------- 鼓面 ----------

def taiko(root: Path):
    d = root / "Image/04.EnsoGame/MiniTaiko"
    # taiko_panel [0,276,499,264]、mini_taiko (310,308) → 鼓格左上在面板內 (310,32)、格 180×200
    render(d / "Background_1P.png", 499, 264,
           rect(0, 0, 499, 264, INK) + rect(0, 12, 499, 252, PANEL) + circle(400, 132, 94, PANEL_PLATE))
    cx, cy, r_out, r_head = 90, 100, 80, 62
    frames = []
    frames.append(circle(cx, cy, r_out - INK_W / 2, DON, INK, INK_W) + circle(cx, cy, r_head, CREAM, INK, 3)
                  + circle(cx, cy, r_head * 0.62, "none", "#e6d6b8", 3))
    for side_right in (True, False):  # 1 右面、2 左面
        p = half_disc(cx, cy, r_head - 2, side_right)
        frames.append(glow(180, 200, path(p, "#ff7a6e"), 6) + path(p, "#ff7a6ed0"))
    for side_right in (True, False):  # 3 右邊、4 左邊
        p = half_ring(cx, cy, r_out, r_head + 2, side_right)  # 外緣＋光暈要留在 180×200 格內
        frames.append(glow(180, 200, path(p, KA), 4) + path(p, KA + "e0"))
    ops = []
    for i, f in enumerate(frames):
        ops += ["(", "-size", f"{s(180)}x{s(200)}", "xc:none", *f, ")", "-geometry", f"+0+{s(i * 200)}", "-composite"]
    render(d / "MiniTaiko.png", 180, 1000, ops)


# ---------- 魂槽 ----------

GAUGE_W, ROW_H = 1195, 84
FILL_X0, FILL_X1, CELL = 13, 1063, 21
RED_Y0, CLEAR_Y0, FILL_Y1 = 45, 12, 78
CLEAR_CELLS = (39, 34, 29)  # norma 80／70／60 的第一格 クリア（gauge.gd gauge_clear_cell）
SOUL_CX = 1067 + 85 / 2  # Soul_Text 貼在 layout soul_text (1792,204) → 圖內 x 1067、85×85


def gauge(root: Path):
    d = root / "Image/04.EnsoGame/Gauge"
    ops = []
    for row in range(9):
        y = row * ROW_H
        cx = FILL_X0 + CLEAR_CELLS[row % 3] * CELL
        if row < 6:
            empty = GAUGE_RED_EMPTY if row < 3 else GAUGE_BLUE_EMPTY
            ops += circle(SOUL_CX, y + 42, 40, INK)
            ops += rect(FILL_X0 - 8, y + RED_Y0 - 8, FILL_X1 + 8, y + FILL_Y1 + 5, INK, rad=8)
            ops += rect(cx - 8, y + CLEAR_Y0 - 8, FILL_X1 + 8, y + FILL_Y1 + 5, INK, rad=10)
            ops += rect(FILL_X0, y + RED_Y0, cx, y + FILL_Y1, empty)
            ops += rect(cx, y + CLEAR_Y0, FILL_X1, y + FILL_Y1, CLEAR_EMPTY)
        else:  # 刻度層：格縫畫不透明，程式以 GAUGE_TICK_ALPHA 疊上去
            for i in range(1, 50):
                x = FILL_X0 + i * CELL
                y0 = CLEAR_Y0 if x > cx else RED_Y0
                ops += rect(x - 1.5, y + y0, x + 1.5, y + FILL_Y1, INK)
            ops += rect(FILL_X0, y + RED_Y0, cx, y + RED_Y0 + 6, "#ffffff")  # 上緣高光，疊上去只剩一點
            ops += rect(cx, y + CLEAR_Y0, FILL_X1, y + CLEAR_Y0 + 6, "#ffffff")
    render(d / "Gauge_Base.png", GAUGE_W, ROW_H * 9, ops)
    ops = rect(0, 33, 21, 66, GAUGE_RED) + rect(21, 33, 42, 66, KA) + rect(42, 33, 63, 66, CLEAR_YELLOW)
    for col in (3, 4, 5):
        ops += rect(col * 21, 0, col * 21 + 21, 66, CLEAR_YELLOW)
    render(d / "Gauge_Light.png", 126, 66, ops)
    ops = []
    for row, color in enumerate(("#8a8496", "#ffffff", CLEAR_YELLOW)):
        ops += text(42.5, row * 85 + 42.5, 85, 255, "魂", 58, color, sw=10)
    render(d / "Soul_Text.png", 85, 255, ops)
    render(d / "Gauge_Clear_Text.png", 90, 80,
           text(45, 20, 90, 80, "クリア", 24, "#a89c78", sw=6) + text(45, 60, 90, 80, "クリア", 24, "#ffffff", sw=6))


# ---------- 滿魂的彩虹 ----------

RB_W, RB_H, RB_FRAMES = 1056, 77, 8  # gauge.gd：24 格 1056×77（norma 80／70／60 各 8 格，順序同 gauge_row）
RB_BAND = 42  # 一條色帶寬（2 格）；6 色一輪 252，一格動畫往右平移 252／8


def rainbow(root: Path):
    """Gauge/Rainbow.png：貼在 layout gauge_rainbow (732,210)，填充區 gauge_fill [738,249,1050,33] → 格內 x 6..1056；
    紅段 y 39..72、クリア 段（第 gauge_clear_cell 格起）往上加高一倍 y 6..72（gauge.gd gauge_cell）。8 格是色帶往右平移一輪，第 8 格接回第 1 格。
    刻度由程式疊 Gauge_Base 的刻度列，這裡不畫。"""
    x0, x1, y_red, y_clear, y1 = 6, 1056, 39, 6, 72
    ops = []
    with scale(2):
        for g, clear_cell in enumerate(CLEAR_CELLS):
            cx = x0 + clear_cell * CELL
            for k in range(RB_FRAMES):
                top = (g * RB_FRAMES + k) * RB_H
                shape = rect(x0, top + y_red, cx, top + y1, "#ffffff") + rect(cx, top + y_clear, x1, top + y1, "#ffffff")
                bands = []
                period = RB_BAND * len(RAINBOW)
                shift = k * period / RB_FRAMES
                for j in range(-2, (x1 + period) // RB_BAND + 3):
                    bx = x0 + j * RB_BAND + shift - period
                    bands += poly([(bx, top + y1), (bx + RB_BAND, top + y1), (bx + RB_BAND + 20, top), (bx + 20, top)],
                                  RAINBOW[j % len(RAINBOW)])
                ops += clip_over(RB_W, RB_H * 24, shape, bands)
        render(root / "Image/04.EnsoGame/Gauge/Rainbow.png", RB_W, RB_H * 24, ops)

# ---------- 數字（連段、分數） ----------

def digits(w, h, cols_rows, size, sw):
    """10 欄 0–9 × 每列一種顏色；cols_rows＝[顏色, …]，每格 w×h。"""
    W, H = w * 10, h * len(cols_rows)
    ops = []
    for row, color in enumerate(cols_rows):
        for d in range(10):
            ops += text(d * w + w / 2, row * h + h / 2, W, H, str(d), size, color, sw=sw)
    return W, H, ops


def numbers(root: Path):
    d = root / "Image/04.EnsoGame/MiniTaiko"
    w, h, ops = digits(66, 78, ["#ffffff", "#c9d3e6", CLEAR_YELLOW], 76, 12)
    render(d / "Combo_Number.png", w, h, ops)
    w, h, ops = digits(39, 50, ["#ffffff", "#ffa040", KA], 46, 8)
    render(d / "Score.png", w, h, ops)
    render(d / "Combo_MiniText.png", 134, 47, text(67, 23.5, 134, 47, "コンボ", 28, "#ffffff", sw=7))
    render(d / "Background_Score.png", 499, 264, rect(-20, 8, 304, 64, "#00000070", rad=12))


# ====================================================================== 選曲與成績畫面
# 共用的小工具：色彩、星、王冠、段位章、數字表。座標都是 1×，s() 依目前的超取樣倍率放大。

def mix(a: str, b: str, t: float) -> str:
    """a 與 b 的線性混色（t＝0 是 a）。"""
    pa = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    pb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(pa, pb))


class scale:
    """大張、扁平的圖降成 2× 超取樣（記憶體：1920×1080 的 4× 是 7680×4320）。"""
    def __init__(self, ss):
        self.ss = ss

    def __enter__(self):
        global S
        self.old, S = S, self.ss

    def __exit__(self, *a):
        global S
        S = self.old


def clip_over(w, h, base, over):
    """over 只畫在 base 不透明的地方（SrcAtop），整組疊回畫布。"""
    return ["(", "-size", f"{s(w)}x{s(h)}", "xc:none", *base,
            "(", "-size", f"{s(w)}x{s(h)}", "xc:none", *over, ")", "-compose", "SrcAtop", "-composite",
            "-compose", "Over", ")", "-composite"]


def poly(pts, fill, stroke="none", sw=0):
    return ["-fill", fill, "-stroke", stroke, "-strokewidth", s(sw), "-draw",
            "polygon " + " ".join(f"{s(x)},{s(y)}" for x, y in pts)]


def star_pts(cx, cy, r, inner=0.46):
    return [(cx + (r if i % 2 == 0 else r * inner) * math.sin(math.pi * i / 5),
             cy - (r if i % 2 == 0 else r * inner) * math.cos(math.pi * i / 5)) for i in range(10)]


def star(cx, cy, r, fill, stroke=INK, sw=0):
    return poly(star_pts(cx, cy, r), fill, stroke, sw)


CROWN_FILL = ("#cfd6e0", "#ffd23a", "#7de0ff")  # クリア（銀）、フルコンボ（金）、全良（水晶）
CROWN_GEM = ("#8a93a3", "#ff5148", "#ffffff")


def crown(x, y, w, h, kind, sw):
    """王冠：kind 0 クリア／1 フルコンボ／2 全良。box (x, y, w, h) 內。"""
    p = lambda u, v: (x + u * w, y + v * h)
    body = [p(.12, .80), p(.06, .30), p(.32, .52), p(.5, .16), p(.68, .52), p(.94, .30), p(.88, .80)]
    ops = poly(body, CROWN_FILL[kind], INK, sw)
    ops += rect(x + .10 * w, y + .76 * h, x + .90 * w, y + .95 * h, CROWN_FILL[kind], rad=.04 * w, stroke=INK, sw=sw)
    for u, v in ((.06, .30), (.5, .16), (.94, .30)):
        ops += circle(x + u * w, y + v * h, .065 * w, CROWN_GEM[kind], INK, sw * .8)
    ops += circle(x + .5 * w, y + .855 * h, .055 * w, CROWN_GEM[kind], INK, sw * .6)
    return ops


# 段位 1–7：粋（白、銅、銀）、雅（金、桃、紫）、極
RANK_FILL = ("#f4f1ea", "#d08a4c", "#b9c4d2", "#ffcf33", "#ff8cc6", "#9b6be0", "#2b2740")
RANK_MARK = ("粋", "粋", "粋", "雅", "雅", "雅", "極")
RAINBOW = ("#ff5148", "#ff9f2a", "#ffd23a", "#4cc45a", "#2fb4e8", "#8b5fd6")


def medal(cx, cy, r, rank, W, H, sw, text_on=True):
    """段位章：圓章＋外圈＋字。rank 1–7；W、H＝畫布（text 置中用）。極的外圈是六色。"""
    i = rank - 1
    ops = circle(cx, cy, r - sw / 2, INK, INK, sw)
    if rank == 7:
        for k, col in enumerate(RAINBOW):
            a0, a1 = 2 * math.pi * k / 6 - math.pi / 2, 2 * math.pi * (k + 1) / 6 - math.pi / 2
            ro = r - sw
            ops += path(f"M {s(cx)},{s(cy)} L {s(cx + ro * math.cos(a0))},{s(cy + ro * math.sin(a0))} "
                        f"A {s(ro)},{s(ro)} 0 0,1 {s(cx + ro * math.cos(a1))},{s(cy + ro * math.sin(a1))} Z", col)
    else:
        ops += circle(cx, cy, r - sw, RANK_FILL[i])
    ops += circle(cx, cy, r * .70, RANK_FILL[i] if rank != 7 else RANK_FILL[6], INK, sw * .7)
    if text_on:
        ops += text(cx, cy - r * .04, W, H, RANK_MARK[i], r * .80, CLEAR_YELLOW if rank == 7 else "#ffffff", sw=max(r * .16, 2))
    return ops


def shine(x, y, w, h, t):
    """閃光列用：斜的白帶，t＝0..1 從左到右。"""
    cx = x + (t * 1.4 - .2) * w
    d = .16 * w
    return poly([(cx - d, y - 2), (cx + d * .6, y - 2), (cx + d * .6 - .5 * h, y + h + 2), (cx - d - .5 * h, y + h + 2)], "#ffffffa0")


def glyph_bbox(ch, size, sw):
    """大字（描邊 sw）在 600×600 置中畫布上的不透明範圍 WxH+X+Y。"""
    out = subprocess.run(["magick", "-size", "600x600", "xc:none", "-font", FONT, "-pointsize", str(size), "-gravity", "center",
                          "-fill", "black", "-stroke", "black", "-strokewidth", str(sw), "-annotate", "+0+0", ch,
                          "-format", "%@", "info:"], check=True, capture_output=True, text=True).stdout
    return out.strip()


def digit_sheet(out: Path, cw, ch, rows, box, big=300):
    """數字表：10 欄 × len(rows) 列、每格 cw×ch。每個數字先用大字畫、裁到字形（含最粗的描邊）、再縮進 box(d)＝(x, y, w, h)；
    rows＝每列的圖層 [(fill, stroke, sw_big), ...]。同一個數字各列用同一個裁切範圍 → 上下列（邊／字）對得齊。"""
    out.parent.mkdir(parents=True, exist_ok=True)
    W, H = cw * 10, ch * len(rows)
    cmd = ["magick", "-respect-parentheses", "-size", f"{W}x{H}", "xc:none"]
    for d in range(10):
        sw_max = max(l[2] for layers in rows for l in layers)
        bb = glyph_bbox(str(d), big, sw_max)
        x, y, w, h = box(d)
        for r, layers in enumerate(rows):
            grp = ["(", "-size", "600x600", "xc:none", "-font", FONT, "-pointsize", str(big), "-gravity", "center"]
            for fill, stroke, sw in layers:
                grp += ["-fill", fill, "-stroke", stroke, "-strokewidth", str(sw), "-annotate", "+0+0", str(d)]
            grp += ["+gravity", "-crop", bb, "+repage", "-resize", f"{w}x{h}!", ")"]
            cmd += grp + ["-geometry", f"+{d * cw + x}+{r * ch + y}", "-composite"]
    cmd += ["-depth", "8", *PNG_OUT, f"PNG32:{out}"]
    subprocess.run(cmd, check=True)


# 曲種色 0–8（SongLibrary.bar_index：0 未分類、1 J-POP、2 どうよう、3 アニメ、4 VOCALOID、5 ゲーム、6 ナムコ、7 クラシック、8 バラエティ）。
# 條上的字是程式畫的（SelectDraw._bar：奶油色字、描邊＝SelectDraw.BAR_COLORS 壓暗）→ 色相大致跟 BAR_COLORS 走、條身不要太淺
GENRE = ("#8a84a3", "#2fa9d6", "#e8a21a", "#ec5f9e", "#20b39a", "#8b5fd6", "#ef6a2e", "#a8a032", "#55b33a")
# 難度色：沿用 SelectDraw.COURSE_COLOR（plain 模式的色塊）
COURSE = ("#e2412b", "#86b91e", "#3d8fa8", "#d0338f", "#6a45d8")
COURSE_NAME = ("かんたん", "ふつう", "むずかしい", "おに", "おに（裏）")
COURSE_SHORT = ("か", "ふ", "む", "鬼", "裏")
BG_DARK = "#1c1929"
SEL = "Image/02.SongSelect/"
RES = "Image/05.Result/"


# ---------- 選曲：條 ----------

BAR_W, BAR_H = 938, 133  # SelectDraw.BAR_W／BAR_H


def bar_shape(fill):
    """條身（不透明範圍 x 1..937、y 3..130）。展開時程式把上 50、下 50 行原樣、中間 33 行拉高（SelectDraw._open_body）→
    中段只能是平的，裝飾都放在上下 50 行內。"""
    ops = rect(1, 3, 937, 130, fill, rad=22, stroke=INK, sw=INK_W)
    ops += rect(14, 10, 924, 15, "#ffffff40", rad=2.5)          # 上緣亮線（上段）
    ops += rect(4, 116, 934, 125, "#00000030", rad=4)           # 下緣暗帶（下段）
    return ops


def select_bars(root: Path):
    d = root / SEL / "Bar"
    for i, col in enumerate(GENRE):
        render(d / f"{i}.png", BAR_W, BAR_H, bar_shape(col))
    render(d / "Back.png", BAR_W, BAR_H, bar_shape("#cfa45a"))
    # 淡色內框：OVERLAY_SRC (70,23,794,84) 這塊在展開條上被拉成內面板（SelectDraw.OVERLAY_SRC）；閉合條整張疊上去＝曲名底下一塊淡板
    render(d / "Overlay.png", BAR_W, BAR_H, rect(70, 23, 864, 107, "#ffffff2a", rad=14))
    # Selected：3 格 1008×210 直排。0＝實心黃框（不透明範圍 SEL_FRAME_SRC (18,22,972,166)、圓角 SEL_CORNER 44）；
    # 1＝同一塊黃＋柔邊（左右 18、上下 22，SEL_GLOW_PAD）；2 程式沒用（留空）
    fx0, fy0, fx1, fy1 = 18, 22, 990, 188
    # 描邊以路徑為中心、外半會落在 SEL_FRAME_SRC 外（九宮格切掉）→ 路徑內縮半個描邊寬，整條描邊留在範圍內
    h = INK_W / 2
    ops = rect(fx0 + h, fy0 + h, fx1 - h, fy1 - h, CLEAR_YELLOW, rad=44 - h, stroke=INK, sw=INK_W)
    gy = 210
    ops += glow(1008, 630, rect(fx0 - 9, gy + fy0 - 11, fx1 + 9, gy + fy1 + 11, "#ffd23ae0", rad=52), 7)
    ops += rect(fx0, gy + fy0, fx1, gy + fy1, CLEAR_YELLOW, rad=44)
    render(d / "Selected.png", 1008, 630, ops)


def select_background(root: Path):
    """Background/N：960 寬 1:1 鋪、每秒往左捲（select_anim.gd BG_W 960）→ 斜紋的水平週期要整除 960，左右才接得起來。"""
    with scale(1):
        for i, col in enumerate(GENRE):
            base = mix(col, BG_DARK, .82)
            stripe = mix(col, BG_DARK, .70)
            ops = rect(0, 0, 960, 1080, base)
            for k in range(-10, 9):  # 週期 120、寬 48 的 45° 斜紋
                x = k * 120
                ops += poly([(x, 1080), (x + 48, 1080), (x + 48 + 1080, 0), (x + 1080, 0)], stripe)
            render(root / SEL / f"Background/{i}.png", 960, 1080, ops)


# ---------- 選曲：難度面板 ----------

CARD_X, CARD_DX, CARD_W, CARD_H = 265, 215, 196, 354  # SelectDraw.CARD_SRC_*；卡從 src y＝1 起


def course_panel(root: Path):
    d = root / SEL / "Difficulty_Select"
    # Background/N：整張拉到 layout select_panel [339,48,1242,779]；標題 (960,194)、副標 (960,254) → 面板內基線 146、206，上方色帶 26..212
    with scale(2):
        for i, col in enumerate(GENRE):
            ops = rect(4, 4, 1238, 775, mix(col, BG_DARK, .72), rad=36, stroke=INK, sw=6)
            ops += rect(30, 26, 1212, 212, col, rad=24, stroke=INK, sw=5)
            ops += rect(44, 36, 1198, 44, "#ffffff40", rad=4)
            ops += rect(30, 236, 1212, 241, "#ffffff18", rad=2.5)
            render(d / f"Background/{i}.png", 1242, 779, ops)
    W, H = CARD_X + CARD_DX * 4 + CARD_W + 9, 356
    # ↩ 鈕：src (0,0,116,114) → select_back
    ops = rect(4, 4, 112, 110, "#e89a3c", rad=18, stroke=INK, sw=INK_W)
    arrow = f"M {s(34)},{s(38)} L {s(74)},{s(38)} A {s(22)},{s(22)} 0 0,1 {s(74)},{s(82)} L {s(46)},{s(82)}"
    ops += path(arrow, "none", INK, 18) + path(arrow, "none", "#ffffff", 9)
    ops += poly([(18, 38), (40, 22), (40, 54)], "#ffffff", INK, 3)
    # 卡（SelectDraw._card）：王冠 (15,20) 50×40、段位 (52,20)、分岐 (卡寬−42,10) 32×32 → 上緣留空；
    # 等級數字以 x 113 置中、上緣 252（Difficulty_Level_Number）、星列 16×16 於 (22.5＋15i, 284) → 下方深色槽
    for i in range(5):
        x0, y0 = CARD_X + CARD_DX * i, 1
        c = COURSE[i]
        ops += rect(x0 + 2, y0 + 2, x0 + CARD_W - 2, y0 + CARD_H - 2, c, rad=18, stroke=INK, sw=INK_W)
        ops += rect(x0 + 12, y0 + 9, x0 + CARD_W - 12, y0 + 13, "#ffffff50", rad=2)
        ops += circle(x0 + 98, y0 + 120, 50, CREAM, INK, INK_W)                  # 鼓面樣的徽章（同音符的畫法）
        ops += circle(x0 + 98, y0 + 120, 34, c)
        if i == 4:
            ops += text(x0 + 98, y0 + 120, W, H, "裏", 40, "#ffffff", sw=8)
        ops += text(x0 + 98, y0 + 204, W, H, COURSE_NAME[i], 34 if i < 2 or i == 3 else 29, "#ffffff", sw=9)
        ops += rect(x0 + 12, y0 + 240, x0 + CARD_W - 12, y0 + 308, "#00000055", rad=12)
        ops += star(x0 + 70, y0 + 265, 11, CLEAR_YELLOW, INK, 2)
        for k in range(10):
            ops += star(x0 + 30.5 + 15 * k, y0 + 292, 7.5, "#00000060")
    render(d / "Difficulty_Panel.png", W, H, ops)
    # 選中卡的黃底：src (12,6,216,388) → 卡外擴 10（SelectDraw.course_items）
    render(d / "Cursor_Effect.png", 240, 400, rect(12, 6, 228, 394, CLEAR_YELLOW, rad=26, stroke=INK, sw=INK_W))
    # 1P 牌：src (0,0,136,130) → 卡中心 x−68、卡 y−93（只用第 0 列）
    ops = poly([(50, 82), (86, 82), (68, 104)], "#ff5148", INK, INK_W)
    ops += rect(26, 22, 110, 86, "#ff5148", rad=14, stroke=INK, sw=INK_W)
    ops += poly([(55, 80), (81, 80), (68, 96)], "#ff5148")
    ops += text(68, 54, 136, 390, "1P", 40, "#ffffff", sw=8)
    render(d / "Player_Cursor.png", 136, 390, ops)
    render(d / "Difficulty_Level_Star.png", 16, 16, star(8, 8.6, 7.6, CLEAR_YELLOW, INK, 1.4))
    # 大數字：格 23×28；字形左緣 LEVEL_GLYPH_X、寬 LEVEL_GLYPH_W、上緣第 1 列（SelectDraw；_level_number 靠它們置中）
    gx = (2, 3, 1, 2, 1, 1, 1, 0, 0, 0)
    gw = (20, 14, 21, 19, 22, 20, 20, 21, 21, 20)
    digit_sheet(d / "Difficulty_Level_Number.png", 23, 28, [[(INK, INK, 34), ("#ffffff", "none", 0)]],
                lambda n: (gx[n], 1, gw[n], 26))
    # 小王冠、小段位：格 50×40（_cell）；王冠第 0 格（沒有王冠）程式也會畫 → 透明
    ops = []
    for k in range(3):
        ops += crown(50 * (k + 1) + 6, 3, 38, 34, k, 2)
    render(d / "Crown.png", 200, 40, ops)
    ops = []
    for k in range(7):
        ops += medal(50 * k + 25, 20, 18, k + 1, 350, 40, 2.5)
    render(d / "ScoreRank.png", 350, 40, ops)


def chips(root: Path):
    """曲名展開條上的難度小牌 Difficulty_Panel.png：5 格 182×90（CHIP_SRC_W／H）；程式在 (+150, 基線 +62) 用字型畫等級數字 → 名字靠左。"""
    ops = []
    for i in range(5):
        x0 = 182 * i
        ops += rect(x0 + 4, 6, x0 + 178, 86, COURSE[i], rad=14, stroke=INK, sw=4)
        ops += rect(x0 + 14, 12, x0 + 168, 16, "#ffffff50", rad=2)
        ops += text(x0 + 62, 50, 910, 90, COURSE_NAME[i], 26 if i in (0, 3) else (24 if i == 1 else 19), "#ffffff", sw=7)
    render(root / SEL / "Difficulty_Panel.png", 910, 90, ops)
    render(root / SEL / "Branch_Icon.png", 34, 34, rect(1, 1, 33, 33, INK, rad=7, stroke="#ffffff", sw=2)
           + text(17, 17, 34, 34, "分", 22, CLEAR_YELLOW))


# ---------- 選曲：牌（統計、自己ベスト）與王冠段位圖示 ----------

def select_plates(root: Path):
    d = root / SEL
    # 統計牌：只用第 4 列 src (0,800,340,200) → (15,309)。10 個數字格（STAT_CELLS 減牌原點）：
    # 極 (275,28)、雅 (85|177|275, 67)、粋 (同, 104)、王冠 (同, 147)，數字 18×22 置中 → 每格左邊放圖示
    y = 800
    ops = rect(2, y + 2, 338, y + 198, PANEL, rad=18, stroke=INK, sw=INK_W)
    ops += rect(14, y + 10, 326, y + 14, "#ffffff30", rad=2)
    cols = (85, 177, 275)
    for row, (ty, ranks) in enumerate(((104, (1, 2, 3)), (67, (4, 5, 6)), (28, (7,)))):
        for k, rk in enumerate(ranks):
            cx = (cols[k] if rk != 7 else 275) - 16
            ops += medal(cx, y + ty + 11, 13, rk, 340, 1000, 2, text_on=False)
    for k in range(3):
        ops += crown(cols[k] - 32, y + 147 - 2, 27, 25, k, 1.6)
    ops += text(34, y + 39, 340, 1000, "段位", 19, "#ffffff", sw=5)
    ops += text(30, y + 158, 340, 1000, "王冠", 19, "#ffffff", sw=5)
    render(d / "ScorePanel.png", 340, 1000, ops)
    digit_sheet(d / "ScorePanel_Number.png", 18, 22, [[(INK, INK, 40), ("#ffffff", "none", 0)]], lambda n: (2, 2, 14, 19))
    # 自己ベスト：小牌整張 340×105；大牌＝上 46 行、中 12 行（46..58）拉成 97、下 47 行（SelectDraw._best_panel）
    b = d / "BestScorePanel"
    ops = rect(2, 2, 338, 103, "#fff3d6", rad=16, stroke=INK, sw=4)
    ops += rect(6, 6, 334, 32, INK, rad=11)
    ops += rect(6, 20, 334, 32, INK)
    ops += text(170, 19, 340, 105, "自己ベスト", 18, "#ffffff")
    render(b / "Panel.png", 340, 105, ops)
    # 數字：格 24×28；字形右緣 NUMBER_GLYPH_RIGHT（表格靠右對字形）、分數間距 20 → 字寬 ≤ 19
    gr = (23, 20, 24, 22, 24, 23, 23, 23, 23, 23)
    digit_sheet(b / "Number.png", 24, 28, [[(INK, "none", 0)]], lambda n: (gr[n] - (11 if n == 1 else 18), 2, 11 if n == 1 else 18, 25))
    # 四列表格的底（整張拉到牌內 (30,78) 130×84）：列上緣 1.5＋21i、數字右緣 123.75 → 標籤靠左
    ops = rect(0, 0, 130, 84, "#efdcb2", rad=8)
    for i, lab in enumerate(("良", "可", "不可", "連打数")):
        if i:
            ops += rect(4, 21 * i, 126, 21 * i + 1, "#00000020")
        ops += ["-font", FONT, "-pointsize", s(13), "-fill", INK, "-stroke", "none", "-annotate", f"+{s(6)}+{s(16 + 21 * i)}", lab]
    render(b / "Overlay.png", 130, 84, ops)
    ops = []
    for i in range(5):  # 難度小章：5 列 54×40
        ops += rect(2, 40 * i + 3, 52, 40 * i + 37, COURSE[i], rad=8, stroke=INK, sw=3)
        ops += text(27, 40 * i + 20, 54, 200, COURSE_SHORT[i], 24, "#ffffff", sw=5)
    render(b / "CourseSymbol.png", 54, 200, ops)
    # 曲名條左端：80×80 格，欄＝王冠−1／段位−1、列＝難度（同一個圖示，五列一樣）
    ops, ops2 = [], []
    for row in range(5):
        for k in range(3):
            ops += crown(80 * k + 6, 80 * row + 10, 68, 60, k, 3)
        for k in range(7):
            ops2 += medal(80 * k + 40, 80 * row + 40, 34, k + 1, 560, 400, 3.5)
    render(d / "ClearType_Symbol.png", 240, 400, ops)
    render(d / "ScoreRank_Symbol.png", 560, 400, ops2)
    # 難度面板大牌的段位徽章（演奏畫面素材夾；7 格 200×200 → 76×76）
    ops = []
    for k in range(7):
        ops += medal(200 * k + 100, 100, 92, k + 1, 1400, 200, 9)
    render(root / "Image/04.EnsoGame/ScoreRankSymbol.png", 1400, 200, ops)


# ---------- 成績 ----------

def result_screen(root: Path):
    d = root / RES
    with scale(2):
        # Panel：只畫左半 (0,0,960,1080)（ResultPanel.draw_list）。各區對 ResultPanel 常數：
        # 魂槽 (77,208) 836×59、分數最後一格 x 389 y 321.5 格 70×85、判定數最後一格 x 840 格 39×50 五列 y 286/348/410/472/534、
        # 段位章中心 (213,510)、王冠中心 (392,513)、最佳牌 (71,272) 437×54
        ops = rect(24, 186, 936, 664, PANEL, rad=28, stroke=INK, sw=6)
        ops += rect(40, 196, 920, 201, "#ffffff28", rad=2.5)
        ops += rect(44, 290, 492, 420, LANE_DARK, rad=18)
        ops += text(79, 370, 960, 1080, "スコア", 21, "#c9c2dc")
        ops += rect(510, 278, 912, 592, LANE_DARK, rad=18)
        labels = (("良", CLEAR_YELLOW), ("可", "#ffffff"), ("不可", "#8fd3ff"), ("連打数", ROLL), ("最大コンボ数", "#ffffff"))
        for i, (lab, col) in enumerate(labels):
            y = 286 + 62 * i
            if i:
                ops += rect(526, y - 7, 896, y - 5, "#ffffff18")
            ops += ["+gravity", "-font", FONT, "-pointsize", s(30), "-fill", INK, "-stroke", INK, "-strokewidth", s(7),
                    "-annotate", f"+{s(530)}+{s(y + 37)}", lab,
                    "-fill", col, "-stroke", "none", "-annotate", f"+{s(530)}+{s(y + 37)}", lab]
        render(d / "Panel.png", 960, 1080, ops)
        # 頁首：整張拉到 (0,0,1920,172)；曲名基線 122（ResultCast.TITLE_BASELINE）、難度牌 (31,153) 疊在下緣
        render(d / "Header.png", 1920, 172, rect(0, 0, 1920, 150, INK) + rect(0, 150, 1920, 158, CLEAR_YELLOW)
               + rect(0, 158, 1920, 162, INK))
        # 難度牌：5 欄 272×95（ResultPanel.COURSE_SIZE）
        ops = []
        for i in range(5):
            x0 = 272 * i
            ops += rect(x0 + 4, 8, x0 + 268, 88, COURSE[i], rad=40, stroke=INK, sw=INK_W)
            ops += text(x0 + 136, 47, 1360, 95, COURSE_NAME[i], 40 if i != 2 and i != 4 else 34, "#ffffff", sw=10)
        render(d / "CourseSymbol.png", 1360, 95, ops)
    # 背景：Background＝失敗與溶接前（上半 1920×1080 原樣）、Background_Clear＝過關類最終畫面（ResultBg）；頁尾「フリープレイ」基線 1071 → 底帶
    with scale(1):
        for name, base, accent in (("Background.png", "#1d2233", "#2a3147"), ("Background_Clear.png", "#2a1f3d", "#4a2f52")):
            ops = rect(0, 0, 1920, 1080, base)
            for k in range(-12, 30):
                x = k * 140
                ops += poly([(x, 1080), (x + 56, 1080), (x + 56 + 1080, 0), (x + 1080, 0)], accent)
            if name == "Background_Clear.png":  # 過關：散落的扁平星星（固定種子；避開左半的面板）
                rnd = random.Random(3)
                for k in range(46):
                    x, y = rnd.uniform(980, 1890), rnd.uniform(200, 990)
                    if k % 3 == 0:
                        x = rnd.uniform(40, 940)
                        y = rnd.uniform(700, 990)
                    ops += star(x, y, rnd.uniform(14, 40), RAINBOW[k % 6] + "70")
            ops += rect(0, 1020, 1920, 1080, INK) + rect(0, 1016, 1920, 1020, CLEAR_YELLOW if "Clear" in name else "#5a6480")
            render(d / name, 1920, 1080, ops)
    # 分數：格 70×85、上列＝邊、下列＝字（先全部的邊再全部的字）、間距 46 → 字形寬 44 置中
    digit_sheet(d / "Score_Number.png", 70, 85, [[(INK, INK, 44)], [("#ffffff", "none", 0)]], lambda n: (13, 8, 44, 70))
    # 判定數：格 39×50、間距 29.5 → 字形寬 28 置中
    digit_sheet(d / "Judge_Number.png", 39, 50, [[(INK, INK, 40), ("#ffffff", "none", 0)]], lambda n: (5, 6, 28, 38))
    # 差額：格 15×18、間距 13.75（最佳牌右側 x 449）
    digit_sheet(d / "BestScore_Number.png", 15, 18, [[(INK, INK, 40), ("#ffffff", "none", 0)]], lambda n: (1, 1, 13, 16))
    # 最佳牌 437×54：字「ベストスコア更新!」由程式畫在 (53,32)；差額數字在右側 x 378..393（相對牌）
    render(d / "BestScore_Plate.png", 437, 54, rect(3, 4, 434, 50, BALLOON, rad=23, stroke=INK, sw=4)
           + star(28, 27, 15, CLEAR_YELLOW, INK, 2.5))
    # 王冠：3 欄（clear／fc／perfect）× 4 列 170×160；第 1–3 列是閃光列（f 210 起每 180 幀輪一次）→ 同一個王冠加斜白帶
    ops = []
    for row in range(4):
        for k in range(3):
            x0, y0 = 170 * k, 160 * row
            base = crown(x0 + 15, y0 + 18, 140, 124, k, 6)
            ops += clip_over(510, 640, base, shine(x0 + 15, y0 + 18, 140, 124, row / 3) if row else [])
    render(d / "Crown.png", 510, 640, ops)
    # 段位章：7 欄 × 4 列 326×276（第 1–3 列閃光）；章畫在格的下半（格中心 (213,510) 但分數到 y 406.5 → 章頂 ≥ 427）
    with scale(2):
        ops = []
        for row in range(4):
            for k in range(7):
                x0, y0 = 326 * k, 276 * row
                base = medal(x0 + 163, y0 + 160, 105, k + 1, 2282, 1104, 10)
                ops += clip_over(2282, 1104, base, shine(x0 + 58, y0 + 55, 210, 210, row / 3) if row else [])
        render(d / "ScoreRank.png", 2282, 1104, ops)

# ---------- 打擊音 ----------

RATE = 44100


def write_wav(out: Path, samples):
    out.parent.mkdir(parents=True, exist_ok=True)
    peak = max(abs(v) for v in samples) or 1.0
    with wave.open(str(out), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v / peak * 0.9 * 32767)) for v in samples))


def sounds(root: Path):
    rnd = random.Random(7)  # 固定種子：每次產生的檔一樣
    d = root / "Sound/Taiko"

    def env(t, attack, decay):
        return min(1.0, t / attack) * math.exp(-t / decay)

    don, phase = [], 0.0
    for i in range(int(RATE * 0.35)):  # 咚：鼓面，音高從 220 往 75 Hz 掉，加一點敲擊的噪音
        t = i / RATE
        phase += 2 * math.pi * (75 + 145 * math.exp(-t / 0.035)) / RATE
        don.append(env(t, 0.001, 0.11) * math.sin(phase) + env(t, 0.0005, 0.006) * rnd.uniform(-0.5, 0.5))
    write_wav(d / "0.Taiko/don.ogg", don)
    ka = []
    for i in range(int(RATE * 0.12)):  # 咔：鼓邊，幾個高頻泛音＋短噪音
        t = i / RATE
        tone = sum(a * math.sin(2 * math.pi * f * t) for f, a in ((1650, 1.0), (2870, 0.6), (4120, 0.35)))
        ka.append(env(t, 0.0005, 0.025) * tone * 0.5 + env(t, 0.0003, 0.008) * rnd.uniform(-1, 1))
    write_wav(d / "0.Taiko/ka.ogg", ka)
    pop = []
    for i in range(int(RATE * 0.2)):  # 氣球破：噪音爆裂＋低頻悶響
        t = i / RATE
        pop.append(env(t, 0.0003, 0.03) * rnd.uniform(-1, 1) + env(t, 0.001, 0.05) * math.sin(2 * math.pi * 95 * t))
    write_wav(d / "Balloon.ogg", pop)


def make_zip(root: Path, out: Path) -> int:
    """root 底下全部檔案 → out（排序、固定時間戳與權限、stored、無目錄項）。回傳檔數。"""
    files = sorted(p for p in root.rglob("*") if p.is_file())
    out.parent.mkdir(parents=True, exist_ok=True)
    # 先寫同資料夾的暫存檔再換名：中途失敗不會留下半個 zip，也不會蓋掉原有的好檔
    tmp = out.with_name(out.name + ".tmp")
    try:
        with zipfile.ZipFile(tmp, "w", zipfile.ZIP_STORED) as z:
            for p in files:
                info = zipfile.ZipInfo(p.relative_to(root).as_posix(), (1980, 1, 1, 0, 0, 0))
                info.compress_type = zipfile.ZIP_STORED
                info.external_attr = 0o644 << 16
                info.create_system = 3
                z.writestr(info, p.read_bytes())
        os.replace(tmp, out)
    finally:
        tmp.unlink(missing_ok=True)
    return len(files)


def main():
    args = sys.argv[1:]
    zip_out = None
    if "--zip" in args:
        i = args.index("--zip")
        if i + 1 >= len(args):
            sys.exit("--zip 後面要接 zip 檔路徑")
        zip_out = Path(args[i + 1])
        del args[i:i + 2]
    sys.argv[1:] = args
    if len(sys.argv) < 2:
        sys.exit("用法：python3 -B tools/default_skin.py <輸出皮膚資料夾> [步驟名 ...] [--zip <zip 檔>]")
    if shutil.which("magick") is None:
        sys.exit("找不到 magick：需要 ImageMagick 7（Ubuntu：imagemagick 套件要 7 版；或從 imagemagick.org 裝）")
    fonts = subprocess.run(["magick", "-list", "font"], check=True, capture_output=True, text=True).stdout
    if f"Font: {FONT}\n" not in fonts:  # 找不到字型時 magick 只警告、照樣 exit 0，字會變豆腐
        sys.exit(f"找不到字型 {FONT}（magick -list font）：裝 Noto Sans CJK JP（Ubuntu：fonts-noto-cjk）")
    root = Path(sys.argv[1])
    steps = (notes, lane, judge, taiko, gauge, rainbow, numbers, sounds,
             select_bars, select_background, course_panel, chips, select_plates, result_screen)
    only = sys.argv[2:]
    unknown = set(only) - {f.__name__ for f in steps}
    if unknown:
        sys.exit(f"沒有這些步驟：{' '.join(sorted(unknown))}（可用：{' '.join(f.__name__ for f in steps)}）")
    if zip_out is not None:
        # --zip 只配完整產生：部分步驟的資料夾不完整；資料夾裡的舊檔或 zip 自己會被一起打進去
        if only:
            sys.exit("--zip 只能配完整產生：不要指定步驟名")
        if zip_out.resolve().is_relative_to(root.resolve()):
            sys.exit("--zip 的路徑不能在輸出資料夾裡面（會把自己打進去）")
        if root.exists() and any(root.iterdir()):
            sys.exit("--zip 要用空的（或不存在的）輸出資料夾：舊檔會被一起打進 zip")
    for step in steps:
        if not only or step.__name__ in only:
            step(root)
    print(f"default skin → {root}")
    if zip_out is not None:
        n = make_zip(root, zip_out)
        print(f"zip → {zip_out}（{n} 檔）")

if __name__ == "__main__":
    main()
