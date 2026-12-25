#!/usr/bin/env python3
"""Original Hollow Woods art (stdlib only, deterministic, no external pixels).

  woods_atlas.png      56 px pitch tiles in the shared atlas slots, plus planks in row 6
  woods_regions.png    6x6 frames of 48 px; rows 0-4 regions, row 5 ground compositions
  woods_landmarks.png  48 px field station / signal mast / evacuation gate states
  woods_canopy.png     4x2 frames of 64 px: tree crowns, bushes, boulder
"""
import math
import random
from pathlib import Path

import generate_lab_atlas as lab

T = 48
OUT = Path(__file__).resolve().parent.parent / "assets/woods"
SOIL = (81, 70, 56)
SOIL_D = (58, 52, 42)
VEG = (41, 60, 43)
VEG_D = (22, 34, 25)
VEG_L = (68, 88, 58)
MOSS = (74, 86, 52)
WOOD = (108, 84, 58)
WOOD_D = (64, 49, 35)
STONE = (108, 112, 104)
LEAF = (128, 98, 56)
AMBER = (213, 170, 98)
CANVAS = (116, 112, 86)
METAL = (100, 108, 102)
BLACK = (10, 14, 11)
RED = (188, 76, 56)
GREEN = (134, 204, 128)
PALE = (176, 180, 164)
rng = random.Random(0x3005)


def shade(c, d):
    return tuple(max(0, min(255, v + d)) for v in c)


def px(t, x, y, c, a=1.0):
    lab.blend_px(t, int(x), int(y), c, a)


def line(t, x0, y0, x1, y1, c, a=1.0, w=1.0):
    lab.draw_line(t, x0, y0, x1, y1, c, a, w)


def disc(t, cx, cy, r, c, a=1.0, grain=5):
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            if math.hypot(x - cx, y - cy) <= r:
                px(t, x, y, shade(c, rng.randint(-grain, grain)), a)


def rect(t, x0, y0, x1, y1, c, a=1.0, grain=5):
    for y in range(y0, y1):
        for x in range(x0, x1):
            px(t, x, y, shade(c, rng.randint(-grain, grain)), a)


def slab(t, x, y, w, h, c):
    rect(t, x + 3, y + 4, x + w + 3, y + h + 4, BLACK, 0.35, 0)
    rect(t, x, y, x + w, y + h, BLACK, 1.0, 0)
    rect(t, x + 1, y + 1, x + w - 1, y + h - 1, c)
    rect(t, x + 1, y + 1, x + w - 1, y + 3, shade(c, 24))


def wrap_noise(x, y, cell, seed):
    """Value noise periodic over one tile, so neighbouring tiles join invisibly."""
    n = T // cell
    ix, iy = x // cell, y // cell
    fx, fy = x % cell / cell, y % cell / cell
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    v = lambda i, j: lab.hash2d(i % n, j % n, seed)
    top = v(ix, iy) * (1 - fx) + v(ix + 1, iy) * fx
    low = v(ix, iy + 1) * (1 - fx) + v(ix + 1, iy + 1) * fx
    return top * (1 - fy) + low * fy


def ground(variant, base_lo, base_hi):
    t = lab.make_tile()
    for y in range(T):
        for x in range(T):
            shared = 0.6 * wrap_noise(x, y, 16, 11) + 0.4 * wrap_noise(x, y, 6, 12)
            inner = math.sin(math.pi * x / (T - 1)) * math.sin(math.pi * y / (T - 1))
            own = wrap_noise(x, y, 8, 40 + variant) - 0.5
            grit = (lab.hash2d(x, y, 80 + variant) - 0.5) * 0.3
            lab.set_px(t, x, y, lab.mix(base_lo, base_hi, shared + own * inner * 0.8 + grit))
    return t


def soil(variant):
    t = ground(variant, SOIL_D, shade(SOIL, 6))
    for _ in range(9 + variant * 3):  # litter flecks, kept off the seam
        x, y = rng.randint(3, 44), rng.randint(3, 44)
        c = rng.choice((LEAF, MOSS, WOOD_D, shade(LEAF, -30)))
        line(t, x, y, x + rng.randint(-3, 3), y + rng.randint(-3, 3), c, 0.65, 1.6)
    return t


def gravel(variant):
    t = ground(variant, SOIL_D, SOIL)
    for _ in range(34):
        x, y = rng.randint(3, 44), rng.randint(3, 44)
        disc(t, x, y + 1, rng.uniform(0.8, 2.0), BLACK, 0.25, 0)
        disc(t, x, y, rng.uniform(0.6, 1.6), shade(STONE, -20), 0.55)
    return t


def mud():
    t = soil(0)
    for _ in range(10):
        disc(t, rng.randint(16, 32), rng.randint(18, 30), rng.randint(4, 9), (30, 32, 28), 0.3)
    line(t, 18, 22, 28, 21, PALE, 0.2)
    return t


def planks(variant):
    t = lab.make_tile()
    for row in range(4):
        y0 = row * 12
        tone = shade(WOOD, rng.randint(-16, 6))
        rect(t, 0, y0, T, y0 + 12, tone, 1.0, 4)
        rect(t, 0, y0, T, y0 + 1, BLACK, 0.7, 0)
        joint = (row * 19 + variant * 23) % 44
        rect(t, joint, y0, joint + 1, y0 + 12, BLACK, 0.6, 0)
        for _ in range(3):
            x = rng.randint(2, 36)
            line(t, x, y0 + rng.randint(3, 9), x + 9, y0 + rng.randint(3, 9), WOOD_D, 0.6)
    for _ in range(3 + variant * 2):
        disc(t, rng.randint(6, 42), rng.randint(6, 42), rng.randint(2, 4), rng.choice((MOSS, BLACK)), 0.4)
    return t


def threshold():
    t = gravel(0)
    for y in (6, 36):
        slab(t, 2, y, 41, 6, WOOD_D)
    return t


def undergrowth(mask):
    """Blocked terrain: deep foliage with a ragged, partly open edge toward paths."""
    t = lab.make_tile()
    for y in range(T):
        for x in range(T):
            n = 0.6 * wrap_noise(x, y, 12, 201) + 0.4 * wrap_noise(x, y, 4, 202)
            lab.set_px(t, x, y, lab.mix(BLACK, VEG_D, n * 1.5 - 0.2))
    for _ in range(46):
        x, y = rng.randint(2, 45), rng.randint(2, 45)
        disc(t, x, y, rng.uniform(1.5, 3.5), rng.choice((VEG_D, VEG_D, VEG)), 0.75)
    for bit, side in ((1, "n"), (2, "e"), (4, "s"), (8, "w")):
        if not mask & bit:
            continue
        for k in range(T):
            depth = int(1 + 8 * lab.smooth_noise(k + bit * 31, mask * 7, 7.0, 203))
            for d in range(depth):
                x, y = {"n": (k, d), "s": (k, T - 1 - d), "w": (d, k), "e": (T - 1 - d, k)}[side]
                t[y][x][3] = 0
    return t


def barrier(is_open):
    t = lab.make_tile()
    if is_open:
        for x in (0, 40):
            slab(t, x, 2, 7, 40, WOOD)
            rect(t, x + 2, 6, x + 5, 12, AMBER)
    else:
        slab(t, 0, 2, 45, 40, WOOD_D)
        for x in range(3, 42, 8):
            slab(t, x, 4, 6, 34, WOOD)
        for y in (10, 30):
            rect(t, 0, y, 45, y + 4, METAL)
        line(t, 3, 36, 42, 8, METAL, 1.0, 4)
        disc(t, 23, 22, 4, RED)
    return t


def leaf(t, x, y, c, a=0.9):
    ang = rng.uniform(0, math.tau)
    dx, dy = math.cos(ang) * 2.5, math.sin(ang) * 2.5
    line(t, x - dx, y - dy, x + dx, y + dy, c, a, 2.0)


def roots(t, x, y, angle, length, depth=0):
    nx, ny = x + math.cos(angle) * length, y + math.sin(angle) * length
    line(t, x + 1, y + 2, nx + 1, ny + 2, BLACK, 0.45, 3 - depth)
    line(t, x, y, nx, ny, WOOD_D, 0.95, 3.2 - depth)
    if depth < 2:
        for spread in (-0.7, 0.5):
            roots(t, nx, ny, angle + spread + rng.uniform(-0.2, 0.2), length * 0.7, depth + 1)


def tuft(t, cx, cy, size, c=VEG_L):
    for _ in range(16):
        a = rng.uniform(-math.pi * 0.95, -math.pi * 0.05)
        r = rng.uniform(size * 0.4, size)
        line(t, cx + rng.randint(-3, 3), cy, cx + math.cos(a) * r, cy + math.sin(a) * r, shade(c, rng.randint(-14, 10)), 0.85)


def rock(t, x, y, r):
    disc(t, x + 3, y + 4, r, BLACK, 0.4, 0)
    disc(t, x, y, r, shade(STONE, -62))
    disc(t, x - r * 0.15, y - r * 0.2, r * 0.75, shade(STONE, -44))
    disc(t, x - r * 0.3, y - r * 0.4, r * 0.35, shade(STONE, -26))
    disc(t, x + r * 0.3, y + r * 0.1, r * 0.3, MOSS, 0.7)


def decal(kind):
    t = lab.make_tile()
    if kind == 0:
        for _ in range(20):
            leaf(t, rng.randint(8, 40), rng.randint(8, 40), rng.choice((LEAF, shade(LEAF, -34), MOSS)))
    elif kind == 1:
        roots(t, 2, 34, -0.35, 15)
    elif kind == 2:
        tuft(t, 16, 30, 13)
        tuft(t, 33, 40, 10)
    elif kind == 3:
        for _ in range(7):
            rock(t, rng.randint(10, 36), rng.randint(10, 36), rng.uniform(1.5, 3.5))
    elif kind == 4:
        for _ in range(26):
            disc(t, 24 + rng.gauss(0, 8), 24 + rng.gauss(0, 7), rng.uniform(1.5, 4), MOSS, 0.4)
    else:
        line(t, 8, 36, 40, 14, BLACK, 0.4, 4)
        line(t, 7, 34, 39, 12, WOOD, 0.95, 2.6)
        line(t, 22, 24, 24, 10, WOOD, 0.9, 1.6)
        line(t, 29, 19, 40, 26, WOOD, 0.9, 1.4)
    return t


def bush(t, cx, cy, r, tone=VEG):
    disc(t, cx + 3, cy + 5, r, BLACK, 0.35, 0)
    for _ in range(int(r * 2.4)):
        a, d = rng.uniform(0, math.tau), r * math.sqrt(rng.random()) * 0.75
        x, y = cx + math.cos(a) * d, cy + math.sin(a) * d
        lift = int((cy - y) * 0.9)
        disc(t, x, y, rng.uniform(2, 4.5), shade(tone, lift + rng.randint(-10, 8)), 0.95, 7)


def fitting(kind):
    """Edge growth with blocked terrain at the top."""
    t = lab.make_tile()
    if kind == 0:
        bush(t, 16, 6, 11)
        bush(t, 32, 4, 8, VEG_D)
    elif kind == 1:  # stump
        disc(t, 25, 11, 9, BLACK, 0.4)
        disc(t, 23, 8, 9, WOOD_D)
        disc(t, 23, 7, 6, WOOD)
        disc(t, 23, 7, 3, WOOD_D, 0.7)
        roots(t, 29, 10, 0.5, 8, 1)
    elif kind == 2:
        for cx in (14, 26, 37):
            tuft(t, cx, 17, 15, (62, 92, 56))
    elif kind == 3:
        rock(t, 19, 7, 8)
        rock(t, 33, 10, 5)
    elif kind == 4:  # broken fence
        for x in (6, 22, 40):
            slab(t, x, 2, 4, 9 if x != 22 else 14, WOOD)
        line(t, 8, 5, 22, 7, WOOD, 1.0, 2.5)
        line(t, 24, 12, 38, 17, WOOD_D, 1.0, 2.5)
    else:  # fallen branch
        line(t, 4, 10, 44, 5, BLACK, 0.4, 6)
        line(t, 3, 8, 43, 3, WOOD_D, 1.0, 5)
        disc(t, 43, 3, 3, WOOD)
        line(t, 18, 7, 26, 16, WOOD_D, 1.0, 2)
    return t


# ------------------------------------------------------------ region dressing
def woodland(c, t):
    if c == 0:
        bush(t, 24, 9, 13)
    elif c == 1:
        roots(t, 8, 1, 1.2, 12)
        roots(t, 34, 1, 1.9, 10)
    elif c == 2:
        fitting_into(t, 2)
    elif c == 3:
        line(t, 3, 14, 45, 9, BLACK, 0.45, 10)
        line(t, 2, 10, 44, 5, WOOD_D, 1.0, 9)
        line(t, 3, 8, 43, 3, WOOD, 0.8, 2)
        for x in (12, 24, 36):
            disc(t, x, 8, 3, MOSS, 0.85)
    elif c == 4:
        for _ in range(18):
            leaf(t, rng.randint(6, 42), rng.randint(6, 42), rng.choice((LEAF, MOSS)))
    else:  # fungi
        for x, y in ((14, 24), (19, 29), (30, 20)):
            disc(t, x + 1, y + 2, 3, BLACK, 0.4)
            disc(t, x, y, 3, PALE, 0.9)


def fitting_into(t, kind):
    for y, row in enumerate(fitting(kind)):
        for x, p in enumerate(row):
            if p[3]:
                px(t, x, y, tuple(p[:3]), p[3] / 255)


def cabin(c, t):
    if c == 0:  # collapsed cot
        slab(t, 4, 2, 40, 18, WOOD_D)
        rect(t, 7, 5, 41, 17, CANVAS)
        rect(t, 26, 4, 41, 18, (92, 58, 46))
        slab(t, 8, 6, 9, 10, PALE)
    elif c == 1:  # stove with lantern
        slab(t, 6, 2, 22, 17, (52, 54, 50))
        disc(t, 17, 10, 5, BLACK)
        slab(t, 31, 4, 9, 9, METAL)
        disc(t, 35, 8, 3, AMBER)
    elif c == 2:  # storage boxes
        slab(t, 4, 2, 18, 16, WOOD)
        slab(t, 25, 3, 16, 13, WOOD_D)
        line(t, 6, 4, 20, 16, WOOD_D, 1.0, 2)
        slab(t, 14, 17, 12, 9, CANVAS)
    elif c == 3:  # shelf
        slab(t, 3, 1, 42, 11, WOOD_D)
        for x in range(6, 40, 8):
            slab(t, x, 3, 5, 6, rng.choice((METAL, CANVAS, (120, 70, 50))))
    elif c == 4:  # papers and a photograph
        for x, y in ((8, 12), (22, 24), (29, 10)):
            slab(t, x, y, 10, 8, PALE)
        line(t, 10, 15, 16, 15, WOOD_D)
    else:  # overturned chair and boot
        slab(t, 14, 16, 13, 12, WOOD)
        line(t, 27, 18, 39, 12, WOOD_D, 1.0, 3)
        line(t, 27, 27, 39, 33, WOOD_D, 1.0, 3)
        slab(t, 8, 34, 7, 9, (48, 38, 30))


def station(c, t):
    if c == 0:  # portable generator
        slab(t, 7, 3, 34, 18, (140, 112, 56))
        slab(t, 11, 7, 12, 10, BLACK)
        for x in range(27, 38, 4):
            rect(t, x, 6, x + 2, 18, BLACK, 0.8)
        line(t, 40, 14, 47, 28, BLACK, 1.0, 2)
    elif c == 1:  # radio table
        slab(t, 4, 3, 40, 15, METAL)
        slab(t, 8, 5, 16, 10, (60, 70, 52))
        disc(t, 13, 10, 3, PALE)
        disc(t, 20, 10, 2, GREEN)
        line(t, 34, 6, 46, 0, PALE, 1.0)
    elif c == 2:  # rolled tent
        slab(t, 3, 3, 42, 14, CANVAS)
        for x in (12, 24, 36):
            rect(t, x, 3, x + 2, 17, WOOD_D)
    elif c == 3:  # sample cases
        for x in (4, 19, 33):
            slab(t, x, 3, 12, 11, (74, 92, 98))
            rect(t, x + 3, 7, x + 9, 9, PALE)
    elif c == 4:  # cable run
        prev = (0, 20)
        for x in range(6, 54, 6):
            cur = (x, 24 + int(math.sin(x * 0.19) * 9))
            line(t, *prev, *cur, BLACK, 0.55, 1.4)
            prev = cur
    else:  # tripod instrument
        for x, y in ((12, 38), (36, 38), (24, 8)):
            line(t, 24, 26, x, y, METAL, 1.0, 2)
        disc(t, 24, 25, 6, (60, 66, 62))
        disc(t, 24, 24, 3, PALE)


def rocky(c, t):
    if c == 0:
        rock(t, 17, 11, 12)
        rock(t, 35, 8, 8)
    elif c == 1:
        rock(t, 24, 9, 11)
        tuft(t, 41, 16, 10)
    elif c == 2:
        for x in (8, 21, 36):
            rock(t, x, 7, rng.uniform(5, 8))
    elif c == 3:
        rock(t, 31, 12, 12)
        rock(t, 14, 6, 6)
    elif c == 4:
        for _ in range(9):
            rock(t, rng.randint(8, 40), rng.randint(8, 40), rng.uniform(1.5, 4))
    else:
        for x, y in ((14, 30), (31, 20), (34, 38)):
            tuft(t, x, y, 9, (110, 108, 72))


def checkpoint(c, t):
    if c == 0:  # standing fence
        for x in (3, 14, 25, 36):
            slab(t, x, 1, 5, 13, WOOD)
        rect(t, 1, 5, 47, 8, METAL)
    elif c == 1:  # warning sign
        slab(t, 11, 3, 26, 15, AMBER)
        for x in (18, 23, 28):
            rect(t, x, 6, x + 3, 12, BLACK)
            rect(t, x, 13, x + 3, 15, BLACK)
    elif c == 2:  # floodlight
        slab(t, 20, 1, 6, 6, METAL)
        for x in (10, 27):
            slab(t, x, 7, 11, 9, METAL)
            rect(t, x + 2, 9, x + 9, 14, PALE)
    elif c == 3:  # concrete barrier
        slab(t, 5, 3, 38, 12, STONE)
        for x in range(9, 40, 10):
            line(t, x, 13, x + 6, 5, AMBER, 0.9, 3)
    elif c == 4:  # abandoned luggage
        slab(t, 9, 14, 15, 11, (92, 58, 46))
        slab(t, 27, 24, 12, 14, (58, 70, 84))
        line(t, 13, 14, 19, 14, PALE)
    else:  # torn tape
        line(t, 3, 30, 20, 24, shade(AMBER, -70), 0.6, 1.6)
        line(t, 27, 22, 45, 28, shade(AMBER, -70), 0.6, 1.6)


def composition(c, t):
    """Soft, borderless ground dressing under each clearing's heart."""
    if c == 0:  # great root spread
        for a in (0.2, 1.7, 3.3, 4.8):
            roots(t, 24, 24, a, 9)
        disc(t, 24, 24, 5, WOOD_D)
    elif c == 1:  # worn rug
        rect(t, 9, 14, 39, 35, (96, 52, 44), 0.85)
        rect(t, 13, 18, 35, 31, (122, 96, 66), 0.6)
    elif c == 2:  # groundsheet and ash
        for x, y in ((9, 9), (38, 11), (8, 37), (37, 38)):
            disc(t, x, y, 1.6, PALE)
            line(t, x, y, 24, 24, CANVAS, 0.3)
        rect(t, 13, 13, 35, 34, CANVAS, 0.55)
        line(t, 13, 24, 35, 22, WOOD_D, 0.8)
    elif c == 3:  # stone ring
        for i in range(8):
            rock(t, 24 + 14 * math.cos(i * 0.785), 24 + 13 * math.sin(i * 0.785), rng.uniform(3, 5))
        disc(t, 24, 24, 8, BLACK, 0.5)
    elif c == 4:  # trampled earth with old tyre ruts
        for _ in range(16):
            disc(t, 24 + rng.gauss(0, 7), 24 + rng.gauss(0, 7), rng.uniform(3, 6), SOIL_D, 0.3)
        for y in (17, 31):
            for x in range(5, 43, 3):
                line(t, x, y + math.sin(x * 0.2) * 2, x + 1, y + 3 + math.sin(x * 0.2) * 2, BLACK, 0.3, 1.4)


# ---------------------------------------------------------------- landmarks
STATE = (PALE, AMBER, RED, GREEN)


def ring(t, colour, strength):
    """State beacons at the tile corners stay visible while someone stands here."""
    for x, y in ((5, 5), (42, 5), (5, 42), (42, 42)):
        disc(t, x, y, 5, BLACK)
        disc(t, x, y, 3.4, colour, strength, 2)
    for i in range(72):
        a = i * math.tau / 72
        if i % 18 not in (0, 1, 17):
            px(t, 23.5 + 22 * math.cos(a), 23.5 + 22 * math.sin(a), colour, strength * 0.8)


def radio_station(state):  # ready, working, paused, complete
    t = lab.make_tile()
    colour = STATE[state]
    disc(t, 24, 26, 17, BLACK, 0.35, 0)
    slab(t, 11, 15, 25, 19, (84, 96, 70))
    slab(t, 14, 18, 19, 9, BLACK)
    if state == 1:
        for i, h in enumerate((3, 6, 4, 7, 5)):
            rect(t, 16 + i * 3, 26 - h, 18 + i * 3, 26, colour)
    elif state == 2:
        rect(t, 20, 19, 23, 26, colour)
        rect(t, 26, 19, 29, 26, colour)
    elif state == 3:
        line(t, 18, 22, 22, 25, colour, 1.0, 2.5)
        line(t, 22, 25, 30, 19, colour, 1.0, 2.5)
    else:
        rect(t, 17, 22, 30, 23, colour)
    line(t, 30, 15, 38, 3, PALE, 1.0, 1.5)
    for x in (15, 22, 29):
        disc(t, x, 31, 1.6, colour)
    ring(t, colour, 1.0 if state else 0.55)
    return t


def signal_mast(state):  # ready, working, fast, paused, complete
    t = lab.make_tile()
    colour = (PALE, AMBER, AMBER, RED, GREEN)[state]
    for a in (0.5, 2.6, 4.7):
        x, y = 24 + 17 * math.cos(a), 24 + 17 * math.sin(a)
        line(t, 24, 24, x, y, METAL, 1.0, 2.5)
        disc(t, x, y, 2.4, WOOD)
    disc(t, 24, 24, 10, BLACK)
    disc(t, 24, 24, 8, METAL)
    disc(t, 24, 24, 4.5, colour, 1.0 if state else 0.5)
    for i in range((0, 1, 3, 0, 2)[state]):
        r = 12 + i * 3
        for k in range(-7, 8):
            for side in (-math.pi / 2, math.pi / 2):
                px(t, 24 + r * math.cos(side + k * 0.09), 24 + r * math.sin(side + k * 0.09), colour)
    if state == 3:
        rect(t, 20, 20, 23, 28, BLACK)
        rect(t, 25, 20, 28, 28, BLACK)
    ring(t, colour, 1.0 if state else 0.55)
    return t


def gate(unlocked):
    t = lab.make_tile()
    colour = GREEN if unlocked else RED
    for x in (1, 39):
        slab(t, x, 4, 7, 36, STONE)
    if unlocked:
        rect(t, 9, 6, 38, 42, (168, 196, 150), 0.28)
        line(t, 9, 8, 14, 38, WOOD, 1.0, 4)
        line(t, 38, 8, 33, 38, WOOD, 1.0, 4)
        for y in (14, 24):
            line(t, 17, y + 7, 23, y, colour, 1.0, 3)
            line(t, 23, y, 29, y + 7, colour, 1.0, 3)
    else:
        for y in (10, 19, 28):
            slab(t, 8, y, 30, 5, WOOD)
        line(t, 10, 34, 37, 10, METAL, 1.0, 3)
        disc(t, 23, 22, 6, BLACK)
        disc(t, 23, 22, 4, colour)
    for x in (4, 42):
        disc(t, x, 6, 3.5, colour, 1.0, 2)
    return t


# ------------------------------------------------------------------- canopy
def crown(seed, frame):
    """64 px crown; opaque radius stays near 27 so it barely overhangs a path."""
    r = random.Random(seed)
    img = [[[0, 0, 0, 0] for _ in range(64)] for _ in range(64)]

    def dot(cx, cy, rad, c, a):
        for y in range(max(0, int(cy - rad)), min(64, int(cy + rad) + 1)):
            for x in range(max(0, int(cx - rad)), min(64, int(cx + rad) + 1)):
                if math.hypot(x - cx, y - cy) <= rad:
                    d = img[y][x]
                    da = d[3] / 255
                    out = a + da * (1 - a)
                    j = r.randint(-6, 6)
                    for i in range(3):
                        d[i] = max(0, min(255, int((shade(c, j)[i] * a + d[i] * da * (1 - a)) / out)))
                    d[3] = int(out * 255)

    if frame == 7:  # boulder
        dot(34, 36, 23, BLACK, 0.45)
        for rad, off, c in ((21, 0, shade(STONE, -66)), (15, -3, shade(STONE, -52)), (7, -7, shade(STONE, -34))):
            for _ in range(5):
                dot(32 + off + r.randint(-4, 4), 32 + off + r.randint(-4, 4), rad * 0.75, c, 0.9)
        for _ in range(70):
            dot(32 + r.gauss(1, 9), 32 + r.gauss(2, 9), r.uniform(1, 3.5), r.choice((MOSS, VEG, BLACK)), 0.6)
        return img
    tone = [VEG, shade(VEG, -10), (36, 58, 48), (52, 62, 38), VEG, shade(VEG, -8), (60, 66, 40)][frame]
    spread = 27 if frame < 4 else 22
    dot(34, 36, spread - 2, BLACK, 0.45)
    for layer, (count, reach, size, lift) in enumerate(((34, 1.0, 6.5, -16), (30, 0.78, 6, -2), (18, 0.5, 4.5, 14))):
        for _ in range(count):
            a, d = r.uniform(0, math.tau), math.sqrt(r.random()) * reach * (spread - size * 0.6)
            off = -layer * 2
            dot(32 + off + d * math.cos(a), 32 + off + d * math.sin(a), r.uniform(size * 0.55, size),
                shade(tone, lift + r.randint(-7, 7)), 0.96)
    for _ in range(40):  # individual leaves break the silhouette
        a, d = r.uniform(0, math.tau), r.uniform(spread * 0.75, spread + 1)
        dot(32 + d * math.cos(a), 32 + d * math.sin(a), r.uniform(1, 2.2), shade(tone, r.randint(-8, 16)), 0.9)
    return img


def paste(canvas, width, col, row, img):
    size = len(img)
    for y in range(size):
        for x in range(size):
            i = ((row * size + y) * width + col * size + x) * 4
            canvas[i:i + 4] = bytes(img[y][x])


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    size = lab.ATLAS_SIZE
    atlas = bytearray(size * size * 4)
    put = lambda col, row, t: lab.blit_with_gutter(atlas, col, row, t)
    for i in range(4):
        put(i, 0, soil(i))
    for i in range(2):
        put(4 + i, 0, gravel(i))
        put(i, 6, planks(i))
    put(6, 0, mud())
    put(7, 0, threshold())
    for mask in range(16):
        put(mask % 8, 1 + mask // 8, undergrowth(mask))
    for col, angle in ((0, 0.0), (1, math.pi / 2)):
        t = lab.make_tile()
        for k in range(3):
            x, y = (2, 14 + k * 9) if col == 0 else (14 + k * 9, 2)
            roots(t, x, y, angle + rng.uniform(-0.15, 0.15), 17, 1)
        put(col, 3, t)
    put(2, 3, barrier(False))
    put(3, 3, barrier(True))
    for i, edge in enumerate("nesw"):
        put(4 + i, 3, lab.ao_tile(edge))
    for i in range(6):
        put(i, 4, decal(i))
        put(i, 5, fitting(i))
    lab.write_png(OUT / "woods_atlas.png", size, size, atlas)

    sheet = bytearray(6 * T * 6 * T * 4)
    for row, painter in enumerate((woodland, cabin, station, rocky, checkpoint, composition)):
        for col in range(6):
            t = lab.make_tile()
            painter(col, t)
            paste(sheet, 6 * T, col, row, t)
    lab.write_png(OUT / "woods_regions.png", 6 * T, 6 * T, sheet)

    marks = bytearray(6 * T * 3 * T * 4)
    for state in range(4):
        paste(marks, 6 * T, state, 0, radio_station(state))
    for state in range(5):
        paste(marks, 6 * T, state, 1, signal_mast(state))
    paste(marks, 6 * T, 0, 2, gate(False))
    paste(marks, 6 * T, 1, 2, gate(True))
    lab.write_png(OUT / "woods_landmarks.png", 6 * T, 3 * T, marks)

    canopy = bytearray(256 * 128 * 4)
    for frame in range(8):
        paste(canopy, 256, frame % 4, frame // 4, crown(500 + frame, frame))
    lab.write_png(OUT / "woods_canopy.png", 256, 128, canopy)
    print("woods sheets written to", OUT)


if __name__ == "__main__":
    main()
