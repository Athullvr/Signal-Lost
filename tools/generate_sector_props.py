#!/usr/bin/env python3
"""Original sector prop atlas for SIGNAL LOST (stdlib only, deterministic).

6 columns x 6 rows of 48 px frames. Rows 0-4 are sectors (research, containment,
electrical, medical, storage): columns 0-3 are shallow wall-side props (wall at
the top of the frame), columns 4-5 are flat floor details. Row 5 holds shared
flat floor markings.
"""
import math
import random
import struct
import zlib
from pathlib import Path

F, COLS, ROWS = 48, 6, 6
W, H = F * COLS, F * ROWS
OUT = Path(__file__).resolve().parent.parent / "assets/lab/environment/sector_props.png"
pix = bytearray(W * H * 4)
rng = random.Random(0x5D)
ox = oy = 0

STEEL = (112, 124, 128)
DARK = (38, 46, 50)
EDGE = (16, 20, 23)
PALE = (176, 182, 172)
AMBER = (190, 138, 62)
GREEN = (86, 140, 104)
GLASS = (130, 186, 178)
RED = (146, 62, 54)
RUST = (112, 80, 58)
SCREEN = (64, 120, 132)


def put(x, y, c, a=255):
    if not (1 <= x < F - 1 and 1 <= y < F - 1):
        return
    i = ((oy + y) * W + ox + x) * 4
    sa = a / 255
    da = pix[i + 3] / 255
    oa = sa + da * (1 - sa)
    if oa <= 0:
        return
    for k in range(3):
        pix[i + k] = int((c[k] * sa + pix[i + k] * da * (1 - sa)) / oa)
    pix[i + 3] = int(oa * 255)


def shade(c, d):
    return tuple(max(0, min(255, v + d)) for v in c)


def rect(x, y, w, h, c, a=255, grain=6):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            put(xx, yy, shade(c, rng.randint(-grain, grain)), a)


def box(x, y, w, h, c):
    """Lit-from-top slab with outline and soft contact shadow."""
    rect(x + 2, y + 3, w, h, (0, 0, 0), 80, 0)
    rect(x, y, w, h, EDGE, 255, 0)
    rect(x + 1, y + 1, w - 2, h - 2, c)
    rect(x + 1, y + 1, w - 2, 1, shade(c, 34))
    rect(x + 1, y + h - 2, w - 2, 1, shade(c, -26))


def disc(cx, cy, r, c, a=255, inner=0.0, squash=1.0):
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            d = math.hypot(x - cx, (y - cy) / squash)
            if inner <= d <= r:
                put(x, y, shade(c, rng.randint(-6, 6)), a)


def line(x0, y0, x1, y1, c, a=255, thick=1):
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for s in range(n + 1):
        x = round(x0 + (x1 - x0) * s / n)
        y = round(y0 + (y1 - y0) * s / n)
        rect(x, y, thick, thick, c, a, 4)


def stain(c, a, cx=24, cy=26, r=12):
    for _ in range(16):
        disc(cx + rng.randint(-r, r), cy + rng.randint(-r // 2, r // 2), rng.randint(2, 6), c, a // 3)


def shards(c, n):
    for _ in range(n):
        x, y = rng.randint(6, 40), rng.randint(10, 40)
        line(x, y, x + rng.randint(-5, 5), y + rng.randint(-4, 4), c, rng.randint(150, 230))


def cable(c, y0):
    px, py = 4, y0
    for x in range(8, 46, 4):
        ny = y0 + int(math.sin(x * 0.23 + y0) * 8)
        line(px, py, x, ny, EDGE, 230, 3)
        line(px, py, x, ny, c, 220)
        px, py = x, ny


def research(col):
    if col in (0, 1, 2):
        box(3, 3, 42, 17, STEEL)
    if col == 0:  # bench with monitor and keyboard
        box(9, 4, 16, 11, DARK)
        rect(11, 6, 12, 7, SCREEN)
        rect(28, 10, 12, 5, DARK)
        rect(29, 5, 9, 3, PALE)
    elif col == 1:  # glassware
        for x, c in ((10, GLASS), (19, GREEN), (27, GLASS)):
            disc(x, 10, 4, c, 230)
            disc(x - 1, 9, 1.4, PALE)
        box(34, 5, 8, 12, DARK)
        disc(38, 9, 2.5, STEEL)
    elif col == 2:  # cracked monitors
        for x in (7, 25):
            box(x, 4, 15, 12, DARK)
            rect(x + 2, 6, 11, 8, (30, 48, 54))
        line(9, 7, 19, 13, PALE, 190)
        line(14, 10, 17, 6, PALE, 160)
    elif col == 3:  # filing cabinets
        for x in (5, 18, 31):
            box(x, 3, 12, 16, shade(STEEL, -20))
            rect(x + 3, 11, 6, 2, EDGE)
    elif col == 4:  # scattered papers
        for _ in range(8):
            x, y = rng.randint(5, 33), rng.randint(9, 34)
            rect(x, y, rng.randint(6, 9), rng.randint(4, 7), shade(PALE, -56), rng.randint(80, 135))
            rect(x + 2, y + 2, 4, 1, DARK, 150)
    else:  # toppled monitor and its cable
        box(11, 19, 19, 13, DARK)
        rect(14, 22, 11, 7, (26, 40, 44))
        line(15, 23, 23, 28, STEEL, 150)
        line(30, 26, 37, 31, EDGE, 230, 2)
        line(37, 31, 42, 24, EDGE, 230, 2)


def containment(col):
    if col in (0, 1):
        box(8, 2, 32, 8, DARK)
        disc(24, 14, 11, EDGE, squash=0.82)
        disc(24, 14, 9.5, STEEL, inner=7, squash=0.82)
        disc(24, 14, 7, GREEN if col == 0 else (24, 34, 32), 235, squash=0.82)
    if col == 0:
        disc(21, 11, 2.5, GLASS, 220)
        disc(27, 17, 1.2, PALE)
    elif col == 1:  # breached tank
        line(18, 9, 25, 15, GLASS, 230)
        line(25, 15, 31, 11, GLASS, 200)
        for _ in range(14):
            x, y = rng.randint(10, 37), rng.randint(20, 30)
            line(x, y, x + rng.randint(-3, 3), y + rng.randint(-2, 2), GLASS, 210)
    elif col == 2:  # canister rack
        box(3, 3, 42, 6, DARK)
        for x in (10, 20, 30, 39):
            disc(x, 13, 5, EDGE)
            disc(x, 13, 4, STEEL)
            disc(x, 13, 2, GREEN if x != 30 else RED)
    elif col == 3:  # hazard barrier plate
        box(5, 3, 38, 11, AMBER)
        for x in range(7, 40, 8):
            line(x, 12, x + 7, 4, EDGE, 255, 3)
    elif col == 4:
        shards(GLASS, 22)
    else:
        stain((46, 86, 58), 165)
        stain((76, 116, 74), 60, 22, 25, 6)


def electrical(col):
    if col == 0:  # closed cabinet
        box(5, 2, 38, 18, shade(STEEL, -14))
        line(24, 3, 24, 18, EDGE)
        for x in (10, 29):
            for y in (6, 9, 12):
                rect(x, y, 9, 1, EDGE)
        rect(20, 10, 2, 3, AMBER)
    elif col == 1:  # breached cabinet with exposed wiring
        box(5, 2, 30, 18, shade(STEEL, -22))
        rect(9, 5, 22, 12, EDGE)
        for c, y in ((RED, 7), (AMBER, 11), (GLASS, 14)):
            line(10, y, 20, y + 3, c)
            line(20, y + 3, 30, y - 1, c)
        box(34, 8, 11, 16, STEEL)
        stain((10, 10, 10), 180, 22, 24, 8)
    elif col == 2:  # transformer
        box(6, 3, 36, 17, RUST)
        for x in range(11, 40, 7):
            rect(x, 4, 3, 15, shade(RUST, -28))
            disc(x + 1, 6, 2, PALE)
    elif col == 3:  # junction boxes and conduit
        rect(2, 6, 44, 3, DARK)
        for x in (7, 29):
            box(x, 3, 13, 13, STEEL)
            rect(x + 4, 7, 5, 5, AMBER)
        line(14, 16, 18, 26, EDGE, 255, 2)
        line(36, 16, 33, 23, EDGE, 255, 2)
    elif col == 4:
        cable((92, 50, 44), 20)
        cable((104, 84, 52), 31)
    else:  # scorch
        stain((6, 7, 8), 230, 24, 25, 11)
        for _ in range(12):
            x, y = rng.randint(10, 38), rng.randint(16, 36)
            rect(x, y, 2, 1, AMBER, 130)


def medical(col):
    if col == 0:  # examination table along the wall
        box(4, 4, 40, 16, STEEL)
        box(7, 6, 34, 12, PALE)
        box(9, 8, 9, 8, shade(PALE, 24))
        rect(24, 6, 3, 12, DARK)
        stain((112, 38, 34), 150, 32, 12, 4)
    elif col == 1:  # patient monitor
        box(12, 3, 23, 15, DARK)
        rect(14, 5, 19, 10, (20, 40, 34))
        for a, b in (((15, 11), (19, 11)), ((19, 11), (21, 6)), ((21, 6), (23, 13)), ((23, 13), (25, 11)), ((25, 11), (31, 11))):
            line(*a, *b, (110, 190, 130))
        line(23, 18, 23, 23, STEEL, 255, 2)
    elif col == 2:  # drip stands
        for x in (14, 33):
            line(x, 4, x, 19, STEEL, 255, 2)
            box(x - 5, 5, 10, 8, GLASS)
            line(x, 13, x + 6, 22, PALE, 150)
    elif col == 3:  # sink counter
        box(3, 3, 42, 16, shade(PALE, -30))
        disc(15, 11, 6, DARK, squash=0.8)
        disc(15, 11, 4, (24, 32, 36), squash=0.8)
        rect(14, 4, 3, 4, STEEL)
        rect(27, 6, 13, 9, PALE)
        rect(32, 7, 3, 7, RED)
        rect(30, 9, 7, 3, RED)
    elif col == 4:  # dropped tray and instruments
        box(10, 18, 20, 13, STEEL)
        for _ in range(9):
            x, y = rng.randint(8, 38), rng.randint(14, 38)
            line(x, y, x + rng.randint(-6, 6), y + rng.randint(-3, 3), PALE, 210)
    else:
        stain((104, 34, 30), 200)


def storage(col):
    if col == 0:  # crates
        box(3, 3, 20, 18, RUST)
        line(5, 5, 20, 18, shade(RUST, 30))
        box(25, 3, 18, 15, shade(RUST, -12))
        rect(29, 8, 10, 3, PALE, 190)
    elif col == 1:  # drums
        for x, c in ((11, GREEN), (25, STEEL), (38, RED)):
            disc(x, 11, 8.5, EDGE)
            disc(x, 11, 7.5, c)
            disc(x, 11, 5, shade(c, -28), inner=3.6)
            disc(x - 2, 9, 1.5, PALE)
    elif col == 2:  # shelving
        box(2, 2, 44, 15, DARK)
        for x in range(5, 41, 9):
            box(x, 4, 7, rng.randint(7, 11), rng.choice((STEEL, RUST, PALE)))
    elif col == 3:  # open crate with packing
        box(6, 3, 26, 19, RUST)
        rect(9, 6, 20, 13, EDGE)
        for _ in range(16):
            line(rng.randint(10, 26), rng.randint(7, 17), rng.randint(10, 27), rng.randint(7, 17), AMBER, 160)
        box(34, 4, 10, 22, shade(RUST, 10))
    elif col == 4:  # loose parts
        for _ in range(12):
            x, y = rng.randint(7, 37), rng.randint(12, 36)
            if rng.random() < 0.5:
                disc(x, y, rng.randint(2, 4), STEEL, 220, inner=1)
            else:
                box(x, y, rng.randint(4, 7), rng.randint(3, 5), RUST)
    else:  # toppled chair
        box(10, 20, 15, 14, DARK)
        box(27, 22, 6, 17, STEEL)
        line(14, 20, 8, 11, STEEL, 255, 2)
        line(23, 20, 29, 12, STEEL, 255, 2)


def shared(col):
    if col == 0:  # containment ring marking
        disc(24, 24, 22, AMBER, 66, inner=20.5)
        disc(24, 24, 13, AMBER, 40, inner=12)
        for x, y in ((24, 3), (24, 41), (3, 24), (41, 24)):
            rect(x - 1, y, 3, 5, AMBER, 84)
    elif col == 1:  # hazard stripe strip
        for x in range(1, 47):
            for y in range(19, 29):
                put(x, y, AMBER if ((x + y) // 6) % 2 else EDGE, 130)
    elif col == 2:  # floor drain
        disc(24, 24, 12, EDGE, 235)
        disc(24, 24, 12, STEEL, 180, inner=10)
        for y in range(17, 33, 4):
            rect(15, y, 19, 2, STEEL, 150)
    elif col == 3:  # worn anti-static work mat
        rect(5, 11, 38, 27, (24, 40, 46), 190)
        for x in range(9, 40, 5):
            rect(x, 14, 1, 21, (70, 92, 98), 90)
        stain((12, 16, 18), 120, 32, 30, 6)
    elif col == 4:  # floor cable hatch
        box(8, 12, 32, 24, shade(DARK, 8))
        for x, y in ((11, 15), (36, 15), (11, 32), (36, 32)):
            disc(x, y, 1.6, STEEL)
        rect(18, 23, 12, 2, EDGE)
    else:  # dragged debris
        for dy in (-5, 4):
            line(5, 30 + dy, 42, 18 + dy, (8, 10, 11), 90, 3)
        shards(STEEL, 8)


def contact_shadow():
    """Bake a soft drop shadow (away from the wall) under the current frame."""
    alpha = [[pix[((oy + y) * W + ox + x) * 4 + 3] for x in range(F)] for y in range(F)]
    for y in range(1, F - 1):
        for x in range(1, F - 1):
            total = 0
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    sx, sy = x + dx - 2, y + dy - 4
                    if 0 <= sx < F and 0 <= sy < F:
                        total += alpha[sy][sx]
            shade_a = int(total / 25 * 0.6)
            own = alpha[y][x] / 255
            out = own + shade_a / 255 * (1 - own)
            if shade_a and out > 0:
                i = ((oy + y) * W + ox + x) * 4
                for k in range(3):
                    pix[i + k] = int(pix[i + k] * own / out)
                pix[i + 3] = int(out * 255)


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


for row, painter in enumerate((research, containment, electrical, medical, storage, shared)):
    for column in range(COLS):
        ox, oy = column * F, row * F
        painter(column)
        if row < 5 and column < 4:
            contact_shadow()
raw = b"".join(b"\0" + bytes(pix[y * W * 4:(y + 1) * W * 4]) for y in range(H))
OUT.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
print(OUT, W, H)
