#!/usr/bin/env python3
"""Original Forgotten Bunker art (stdlib only, deterministic, no external pixels).

Writes three sheets that follow the existing presentation contracts:
  bunker_atlas.png     56 px pitch / 4 px gutter tiles, same slots as the lab atlas
  bunker_regions.png   6x6 frames of 48 px; rows 0-4 sectors, row 5 shared fittings
  bunker_landmarks.png 48 px terminal / relay / blast-door states
"""
import math
import random
from pathlib import Path

import generate_lab_atlas as lab

T = 48
OUT = Path(__file__).resolve().parent.parent / "assets/bunker"
CONCRETE = (70, 71, 62)
CONCRETE_D = (50, 51, 45)
CONCRETE_L = (94, 93, 80)
OLIVE = (86, 91, 69)
OLIVE_L = (122, 126, 96)
RUST = (140, 100, 65)
STEEL = (92, 96, 92)
STEEL_L = (138, 140, 128)
BLACK = (14, 15, 13)
AMBER = (213, 163, 84)
CANVAS = (132, 124, 96)
RED = (156, 70, 52)
GREEN = (122, 164, 98)
rng = random.Random(0xB0)


def tile():
    return lab.make_tile()


def shade(c, d):
    return tuple(max(0, min(255, v + d)) for v in c)


def fill(t, x0, y0, x1, y1, c, a=1.0, grain=5):
    for y in range(max(0, y0), min(T, y1)):
        for x in range(max(0, x0), min(T, x1)):
            lab.blend_px(t, x, y, shade(c, rng.randint(-grain, grain)), a)


def line(t, x0, y0, x1, y1, c, a=1.0, w=1.0):
    lab.draw_line(t, x0, y0, x1, y1, c, a, w)


def disc(t, cx, cy, r, c, a=1.0, inner=0.0):
    for y in range(T):
        for x in range(T):
            if inner <= math.hypot(x - cx, y - cy) <= r:
                lab.blend_px(t, x, y, shade(c, rng.randint(-5, 5)), a)


def blot(t, cx, cy, r, c, a):
    for _ in range(14):
        ox, oy, rr = rng.randint(-r, r), rng.randint(-r, r), rng.randint(2, 6)
        disc(t, cx + ox, cy + oy, rr, c, a / 3)


def box(t, x, y, w, h, c):
    """Heavy slab: deep offset contact shadow, outline, lit top, dark foot."""
    for step, alpha in ((6, 0.16), (4, 0.22), (2, 0.3)):
        fill(t, x + step, y + step, x + w + step, y + h + step, (0, 0, 0), alpha, 0)
    fill(t, x, y, x + w, y + h, BLACK, 1.0, 0)
    fill(t, x + 1, y + 1, x + w - 1, y + h - 1, c)
    fill(t, x + 1, y + 1, x + w - 1, y + 3, shade(c, 30))
    fill(t, x + 1, y + h - 4, x + w - 1, y + h - 1, shade(c, -24))


def hazard(t, x0, y0, x1, y1, a=0.9):
    for y in range(y0, y1):
        for x in range(x0, x1):
            lab.blend_px(t, x, y, AMBER if ((x + y) // 5) % 2 else BLACK, a)


# ---------------------------------------------------------------- base atlas
def concrete(variant):
    t = tile()
    for y in range(T):
        for x in range(T):
            n = lab.fbm(x, y, 700 + variant * 31)
            grit = (lab.hash2d(x, y, 910 + variant) - 0.5) * 0.2
            lab.set_px(t, x, y, lab.mix(CONCRETE_D, CONCRETE_L, 0.3 + n * 0.4 + grit))
    for _ in range(26):  # aggregate pits
        x, y = rng.randint(1, 46), rng.randint(1, 46)
        lab.blend_px(t, x, y, BLACK, 0.45)
        lab.blend_px(t, x, y + 1, CONCRETE_L, 0.25)
    if variant == 1:  # one-sided pour joint so slabs read larger than a cell
        fill(t, 0, 0, T, 1, BLACK, 0.34, 0)
    elif variant == 2:  # patched repair: a paler poured square, no repeating motif
        fill(t, 9, 14, 33, 36, CONCRETE_L, 0.16, 2)
        fill(t, 9, 36, 33, 37, BLACK, 0.25, 0)
    elif variant == 3:
        blot(t, 30, 28, 9, BLACK, 0.3)
        blot(t, 14, 14, 5, RUST, 0.2)
    return t


def plate(variant):
    t = tile()
    fill(t, 0, 0, T, T, (66, 69, 66), 1.0, 4)
    fill(t, 0, 0, T, 1, BLACK, 0.5, 0)
    fill(t, 0, 0, 1, T, BLACK, 0.5, 0)
    for row in range(5):  # diamond tread
        for col in range(5):
            x, y = 6 + col * 9 + (row % 2) * 3, 6 + row * 9
            d = 2 if (row + col) % 2 else -2
            line(t, x - 2, y - d, x + 2, y + d, STEEL_L, 0.55, 1.2)
            line(t, x - 2, y - d + 1, x + 2, y + d + 1, BLACK, 0.45)
    blot(t, 34 if variant else 12, 30, 9, RUST, 0.55 if variant else 0.3)
    for x, y in ((3, 3), (44, 3), (3, 44), (44, 44)):
        disc(t, x, y, 1.6, STEEL_L, 0.8)
    return t


def drain():
    t = concrete(0)
    fill(t, 0, 16, T, 32, BLACK, 0.92, 2)
    fill(t, 0, 15, T, 16, CONCRETE_L, 0.7)
    fill(t, 0, 32, T, 33, CONCRETE_L, 0.4)
    for x in range(3, T, 6):
        fill(t, x, 17, x + 2, 31, STEEL, 0.8)
    blot(t, 24, 36, 5, RUST, 0.35)
    return t


def threshold():
    t = plate(0)
    hazard(t, 0, 6, T, 13, 0.75)
    hazard(t, 0, 35, T, 42, 0.75)
    return t


def wall(mask):
    """Thick poured wall: dark core, a deep lit face toward each open side."""
    t = tile()
    for y in range(T):
        for x in range(T):
            n = lab.fbm(x, y, 1200 + mask)
            lab.set_px(t, x, y, lab.mix((18, 19, 16), (32, 33, 28), n))
    face = 13
    for bit, side in ((1, "n"), (2, "e"), (4, "s"), (8, "w")):
        if not mask & bit:
            continue
        for d in range(face):
            tone = shade(CONCRETE_L if d < 3 else CONCRETE, -max(0, d - 3) * 4)
            for k in range(T):
                x, y = {"n": (k, d), "s": (k, T - 1 - d), "w": (d, k), "e": (T - 1 - d, k)}[side]
                c = shade(tone, rng.randint(-5, 5))
                if d == 0:
                    c = shade(CONCRETE_L, 24)
                if d == face - 1 or k in (0, 1):
                    c = BLACK if d == face - 1 else shade(c, -22)
                lab.set_px(t, x, y, c)
        for k in (9, 37):  # steel anchor bolts and rust weeping
            x, y = {"n": (k, 6), "s": (k, T - 7), "w": (6, k), "e": (T - 7, k)}[side]
            disc(t, x, y, 2.6, BLACK, 0.8)
            disc(t, x, y, 1.6, STEEL_L, 0.9)
            line(t, x, y + 2, x, y + 7, RUST, 0.5, 1.2)
    return t


def shutter(is_open):
    t = plate(0) if is_open else tile()
    if is_open:
        for x0 in (0, T - 8):
            box(t, x0, 0, 8, 46, OLIVE)
            hazard(t, x0 + 2, 4, x0 + 6, 42)
    else:
        fill(t, 0, 0, T, T, BLACK, 1.0, 0)
        for y in range(3, 45, 9):
            fill(t, 3, y, 45, y + 7, OLIVE)
            fill(t, 3, y, 45, y + 2, OLIVE_L)
        hazard(t, 3, 20, 45, 29)
        for x in (1, 45):
            fill(t, x, 0, x + 2, T, STEEL_L)
    return t


def decal(kind):
    t = tile()
    if kind == 0:
        for a, b in (((4, 40), (18, 28)), ((18, 28), (26, 30)), ((26, 30), (44, 12)), ((18, 28), (16, 10))):
            line(t, *a, *b, BLACK, 0.6)
    elif kind == 1:
        blot(t, 24, 24, 12, RUST, 0.6)
    elif kind == 2:
        blot(t, 22, 26, 11, BLACK, 0.7)
    elif kind == 3:
        for off, c in ((0, BLACK), (7, (70, 52, 38))):
            prev = (0, 14 + off)
            for x in range(6, 54, 6):
                cur = (x, 14 + off + int(math.sin(x * 0.17 + off) * 7) + x // 5)
                line(t, *prev, *cur, c, 0.9, 2.6)
                prev = cur
    elif kind == 4:
        for _ in range(12):
            x, y = rng.randint(6, 40), rng.randint(8, 40)
            fill(t, x, y + 2, x + 5, y + 5, BLACK, 0.4, 0)
            fill(t, x, y, x + rng.randint(2, 5), y + rng.randint(2, 4), CONCRETE_L, 0.8)
    else:
        for y in range(2, 46, 12):
            line(t, 8, y, 18, y + 6, BLACK, 0.3, 2)
    return t


def fitting(kind):
    """Shallow wall-side corridor fixtures (wall at the top)."""
    t = tile()
    if kind == 0:  # ventilation duct with torn louvre
        box(t, 6, 2, 34, 15, STEEL)
        for y in (5, 8, 11):
            fill(t, 10, y, 36, y + 2, BLACK, 0.9)
        line(t, 28, 4, 37, 15, STEEL_L, 0.9, 2)
    elif kind == 1:  # conduit run and junction box
        for y, c in ((4, STEEL), (8, RUST)):
            fill(t, 0, y, T, y + 3, c)
            fill(t, 0, y + 3, T, y + 4, BLACK, 0.7)
        box(t, 16, 2, 15, 14, OLIVE)
        disc(t, 23, 9, 2.4, AMBER)
    elif kind == 2:  # concrete buttress
        box(t, 13, 0, 22, 15, CONCRETE_L)
        hazard(t, 15, 9, 33, 13, 0.7)
    elif kind == 3:  # wall lamp cage
        box(t, 17, 2, 14, 9, STEEL)
        fill(t, 19, 4, 29, 9, AMBER)
        for x in (21, 24, 27):
            fill(t, x, 3, x + 1, 10, BLACK, 0.8, 0)
    elif kind == 4:  # fire-point bottles
        for x in (15, 29):
            box(t, x, 2, 9, 15, RED)
            fill(t, x + 2, 0, x + 7, 3, STEEL_L)
    else:  # stencilled locker pair
        box(t, 6, 1, 17, 17, OLIVE)
        box(t, 25, 1, 17, 17, OLIVE)
    return t


# ---------------------------------------------------------------- sector props
def communications(c, t):
    if c == 0:  # radio desk
        box(t, 3, 2, 42, 17, OLIVE)
        box(t, 7, 3, 17, 11, BLACK)
        for x in (10, 15, 20):
            disc(t, x, 8, 2, STEEL_L)
        fill(t, 10, 12, 21, 13, AMBER)
        box(t, 28, 5, 14, 9, STEEL)
        line(t, 30, 14, 26, 24, BLACK, 0.9, 1.5)
    elif c == 1:  # damaged monitor bank
        for x in (3, 18, 33):
            box(t, x, 2, 13, 14, STEEL)
            fill(t, x + 2, 4, x + 11, 12, (28, 44, 34))
        line(t, 20, 5, 27, 11, STEEL_L, 0.9)
        line(t, 24, 8, 28, 4, STEEL_L, 0.7)
        fill(t, 5, 7, 14, 8, GREEN, 0.8)
    elif c == 2:  # signal rack with antenna leads
        box(t, 8, 1, 32, 19, BLACK)
        for y in (3, 8, 13):
            fill(t, 11, y, 37, y + 4, OLIVE)
            for x in (14, 18, 22):
                disc(t, x, y + 2, 1.2, AMBER if (x + y) % 3 else GREEN)
        for x in (33, 36):
            line(t, x, 18, x - 6, 30, BLACK, 0.9, 1.5)
    elif c == 3:  # map table against the wall
        box(t, 4, 3, 40, 17, (86, 68, 46))
        fill(t, 8, 5, 34, 17, CANVAS)
        line(t, 10, 14, 20, 8, RED, 0.9)
        line(t, 20, 8, 31, 12, RED, 0.9)
        disc(t, 39, 9, 3, STEEL_L)
    elif c == 4:  # loose cables
        for off, col in ((8, BLACK), (20, (84, 62, 40))):
            prev = (2, off + 6)
            for x in range(8, 52, 6):
                cur = (x, off + 6 + int(math.sin(x * 0.2 + off) * 8))
                line(t, *prev, *cur, col, 0.95, 2.4)
                prev = cur
    else:  # dropped headset and papers
        for x, y in ((9, 12), (24, 26), (28, 10)):
            fill(t, x, y, x + 10, y + 7, CANVAS, 0.6)
        disc(t, 17, 32, 8, BLACK, 0.95, 5.5)
        box(t, 8, 30, 6, 8, STEEL)


def barracks(c, t):
    if c in (0, 1):  # iron cot along the wall
        box(t, 2, 2, 44, 19, STEEL)
        fill(t, 5, 5, 43, 18, CANVAS if c == 0 else shade(CANVAS, -34))
        box(t, 6, 6, 10, 10, shade(CANVAS, 30))
        fill(t, 22, 5, 43, 18, OLIVE, 0.95)
        if c == 1:
            blot(t, 30, 12, 5, RED, 0.4)
    elif c == 2:  # locker row, one door hanging
        for x in (3, 15, 27):
            box(t, x, 1, 12, 18, OLIVE)
            fill(t, x + 3, 4, x + 9, 5, BLACK)
            fill(t, x + 3, 7, x + 9, 8, BLACK)
        box(t, 39, 4, 7, 21, shade(OLIVE, -14))
    elif c == 3:  # bench with kit bags
        box(t, 3, 4, 42, 9, (92, 72, 48))
        disc(t, 13, 10, 6, CANVAS)
        disc(t, 33, 11, 7, OLIVE)
    elif c == 4:  # boots and blanket
        fill(t, 9, 20, 30, 38, OLIVE, 0.7)
        for x in (31, 38):
            box(t, x, 9, 5, 11, BLACK)
    else:  # overturned stool and tin cups
        box(t, 12, 17, 15, 12, (92, 72, 48))
        line(t, 27, 19, 38, 14, STEEL, 0.9, 2)
        line(t, 27, 27, 38, 32, STEEL, 0.9, 2)
        for x, y in ((12, 36), (34, 39)):
            disc(t, x, y, 3.5, STEEL_L, 0.9, 2)


def supply(c, t):
    if c == 0:  # stacked crates
        box(t, 2, 2, 22, 20, OLIVE)
        box(t, 6, 5, 14, 12, OLIVE_L)
        box(t, 27, 2, 18, 16, (104, 82, 54))
        fill(t, 30, 8, 42, 11, CANVAS)
    elif c == 1:  # fuel drums
        for x, col in ((11, OLIVE), (27, RUST), (40, OLIVE)):
            disc(t, x + 3, 15, 8.5, BLACK, 0.45)
            disc(t, x, 11, 8.5, BLACK)
            disc(t, x, 11, 7.4, col)
            disc(t, x, 11, 5, shade(col, -30), 1.0, 3.6)
            disc(t, x - 2, 9, 1.6, STEEL_L)
    elif c == 2:  # loaded rack
        box(t, 1, 1, 46, 17, BLACK)
        for x in range(4, 41, 9):
            box(t, x, 3, 8, rng.randint(9, 13), rng.choice((OLIVE, CANVAS, RUST, STEEL)))
    elif c == 3:  # ammunition tins
        for y in (2, 10):
            for x in (4, 18, 32):
                box(t, x, y, 12, 7, OLIVE)
                fill(t, x + 3, y + 3, x + 9, y + 4, AMBER)
    elif c == 4:  # painted inventory bay
        for x0, y0, x1, y1 in ((4, 6, 44, 8), (4, 38, 44, 40), (4, 6, 6, 40), (42, 6, 44, 40)):
            fill(t, x0, y0, x1, y1, AMBER, 0.55)
        for x in (12, 18, 26, 32):
            fill(t, x, 18, x + 4, 28, AMBER, 0.45)
    else:  # split sack and spill
        blot(t, 26, 30, 9, CANVAS, 0.6)
        box(t, 9, 14, 17, 14, CANVAS)


def power(c, t):
    if c == 0:  # generator
        box(t, 3, 1, 42, 20, OLIVE)
        disc(t, 14, 11, 8, BLACK)
        disc(t, 14, 11, 6.5, STEEL, 1.0, 2.5)
        for x in range(27, 42, 4):
            fill(t, x, 4, x + 2, 17, BLACK, 0.85)
        fill(t, 3, 18, 45, 20, RUST, 0.8)
    elif c == 1:  # ruptured switchgear
        box(t, 4, 1, 32, 19, STEEL)
        fill(t, 8, 4, 30, 17, BLACK)
        for col, y in ((RED, 6), (AMBER, 10), (STEEL_L, 14)):
            line(t, 9, y, 19, y + 3, col)
            line(t, 19, y + 3, 29, y - 1, col)
        box(t, 37, 6, 9, 19, OLIVE)
    elif c == 2:  # transformer
        box(t, 6, 2, 36, 19, RUST)
        for x in range(10, 40, 7):
            fill(t, x, 4, x + 3, 19, shade(RUST, -32))
            disc(t, x + 1, 4, 2.4, CANVAS)
    elif c == 3:  # vent housing
        box(t, 8, 1, 32, 20, STEEL)
        disc(t, 24, 11, 9, BLACK)
        for a in range(5):
            line(t, 24, 11, 24 + int(8 * math.cos(a * 1.257)), 11 + int(8 * math.sin(a * 1.257)), STEEL_L, 0.9, 2)
    elif c == 4:  # oil pool
        blot(t, 24, 26, 12, BLACK, 0.85)
        blot(t, 20, 22, 4, RUST, 0.3)
    else:  # cable bundle
        for off in (16, 22, 28):
            line(t, 2, off, 24, off + 6, BLACK, 0.95, 3)
            line(t, 24, off + 6, 46, off - 4, BLACK, 0.95, 3)


def security(c, t):
    if c == 0:  # reinforced partition
        box(t, 2, 1, 44, 13, CONCRETE_L)
        hazard(t, 4, 8, 44, 12)
    elif c == 1:  # surveillance console
        box(t, 4, 3, 40, 16, STEEL)
        for x in (8, 20, 32):
            box(t, x, 4, 10, 9, BLACK)
            fill(t, x + 2, 6, x + 8, 11, (32, 52, 42))
        disc(t, 40, 16, 2, RED)
    elif c == 2:  # warning board
        box(t, 9, 2, 30, 13, AMBER)
        for x in (15, 23, 31):
            fill(t, x, 5, x + 3, 10, BLACK, 1.0, 0)
            fill(t, x, 11, x + 3, 13, BLACK, 1.0, 0)
    elif c == 3:  # sandbag post
        for x, y in ((3, 2), (17, 2), (31, 2), (10, 10), (24, 10)):
            box(t, x, y, 14, 9, CANVAS)
    elif c == 4:  # spent casings
        for _ in range(22):
            x, y = rng.randint(5, 40), rng.randint(8, 40)
            line(t, x, y, x + rng.randint(-3, 3), y + rng.randint(-2, 2), AMBER, 0.85, 1.4)
    else:  # fallen barrier arm
        line(t, 6, 36, 42, 14, BLACK, 0.6, 6)
        for i in range(6):
            line(t, 5 + i * 6, 33 - i * 4, 11 + i * 6, 29 - i * 4, RED if i % 2 else CANVAS, 1.0, 4)


def shared(c, t):
    if c == 0:  # blast door frame: jambs on both sides, centre stays clear
        for x0 in (0, 41):
            box(t, x0, 0, 6, 46, OLIVE)
            hazard(t, x0 + 1, 3, x0 + 5, 43)
    elif c == 1:  # painted entrance threshold
        hazard(t, 6, 20, 42, 28, 0.55)
    elif c == 2:  # corridor support ribs hugging both walls
        for x in (20, 26):
            fill(t, x, 0, x + 3, T, STEEL, 0.2)
        for y0 in (0, 40):
            box(t, 16, y0, 16, 6, STEEL)
    elif c == 3:  # worn parking-bay corners; deliberately not an arrow or a box
        for x, dx in ((5, 1), (42, -1)):
            for y, dy in ((5, 1), (42, -1)):
                fill(t, min(x, x + 9 * dx), y, max(x, x + 9 * dx) + 1, y + 2, AMBER, 0.28, 12)
                fill(t, x, min(y, y + 9 * dy), x + 2, max(y, y + 9 * dy) + 1, AMBER, 0.28, 12)
        blot(t, 24, 24, 9, BLACK, 0.3)
    elif c == 4:  # floor access hatch
        box(t, 8, 8, 32, 32, STEEL)
        disc(t, 24, 24, 9, BLACK, 0.8, 7)
        fill(t, 16, 23, 32, 26, BLACK, 0.8)
    else:  # debris drift
        blot(t, 24, 30, 13, BLACK, 0.35)
        for _ in range(14):
            x, y = rng.randint(6, 40), rng.randint(16, 42)
            box(t, x, y, rng.randint(3, 6), rng.randint(2, 5), CONCRETE)


# ---------------------------------------------------------------- landmarks
def beacons(t, colour, strength):
    """Corner state lamps stay visible while a player stands on the pad."""
    for x, y in ((4, 4), (43, 4), (4, 43), (43, 43)):
        disc(t, x, y, 4.2, BLACK)
        disc(t, x, y, 2.8, colour, strength)


def console(state):  # terminal: ready, working, paused, complete
    t = tile()
    box(t, 6, 5, 36, 34, OLIVE)
    box(t, 10, 8, 28, 17, BLACK)
    colour = (STEEL_L, AMBER, RED, GREEN)[state]
    if state == 1:
        for i, h in enumerate((5, 11, 7, 13, 6, 10)):
            fill(t, 13 + i * 4, 23 - h, 16 + i * 4, 23, colour)
    elif state == 2:
        fill(t, 18, 12, 22, 22, colour)
        fill(t, 26, 12, 30, 22, colour)
    elif state == 3:
        line(t, 15, 17, 21, 22, colour, 1.0, 3)
        line(t, 21, 22, 33, 10, colour, 1.0, 3)
    else:
        fill(t, 13, 16, 35, 17, colour, 0.8)
    for x in (13, 20, 27, 34):
        disc(t, x, 31, 2.6, BLACK)
        disc(t, x, 31, 1.6, colour)
    hazard(t, 8, 35, 40, 38)
    beacons(t, colour, 1.0 if state else 0.55)
    return t


def station(state):  # relay: ready, working, fast, paused, complete
    t = tile()
    box(t, 7, 7, 34, 33, STEEL)
    disc(t, 24, 20, 11, BLACK)
    colour = (STEEL_L, AMBER, AMBER, RED, GREEN)[state]
    disc(t, 24, 20, 9, colour, 1.0 if state else 0.45, 6)
    spokes = (2, 4, 8, 2, 8)[state]
    for i in range(spokes):
        a = i * math.tau / spokes
        line(t, 24, 20, 24 + int(6 * math.cos(a)), 20 + int(6 * math.sin(a)), colour, 1.0, 1.6)
    for i in range((0, 2, 4, 1, 4)[state]):
        fill(t, 12 + i * 7, 33, 17 + i * 7, 37, colour)
    line(t, 24, 0, 24, 8, BLACK, 1.0, 3)
    beacons(t, colour, 1.0 if state else 0.55)
    return t


def blast_door(unlocked):
    t = tile()
    box(t, 1, 1, 44, 43, CONCRETE_L)
    fill(t, 6, 6, 40, 40, BLACK, 1.0, 0)
    if unlocked:
        for x0 in (6, 33):
            box(t, x0, 6, 7, 32, OLIVE)
        fill(t, 13, 6, 33, 40, (214, 224, 176), 0.38)
        for y in (16, 26):
            line(t, 16, y + 7, 23, y, GREEN, 1.0, 3)
            line(t, 23, y, 30, y + 7, GREEN, 1.0, 3)
    else:
        for x0 in (6, 23):
            box(t, x0, 6, 17, 32, OLIVE)
        hazard(t, 8, 18, 38, 27)
        disc(t, 23, 22, 6, BLACK)
        disc(t, 23, 22, 4, RED)
    disc(t, 23, 3, 2.5, GREEN if unlocked else RED)
    return t


def paste(canvas, width, col, row, t):
    for y in range(T):
        for x in range(T):
            i = ((row * T + y) * width + col * T + x) * 4
            canvas[i:i + 4] = bytes(t[y][x])


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    size = lab.ATLAS_SIZE
    atlas = bytearray(size * size * 4)
    put = lambda col, row, t: lab.blit_with_gutter(atlas, col, row, t)
    for i in range(4):
        put(i, 0, concrete(i))
    for i in range(2):
        put(4 + i, 0, plate(i))
    put(6, 0, drain())
    put(7, 0, threshold())
    for mask in range(16):
        put(mask % 8, 1 + mask // 8, wall(mask))
    put(0, 3, lab.pipe_tile(True))
    put(1, 3, lab.pipe_tile(False))
    put(2, 3, shutter(False))
    put(3, 3, shutter(True))
    for i, edge in enumerate("nesw"):
        put(4 + i, 3, lab.ao_tile(edge))
    for i in range(6):
        put(i, 4, decal(i))
        put(i, 5, fitting(i))
    lab.write_png(OUT / "bunker_atlas.png", size, size, atlas)

    sheet = bytearray(6 * T * 6 * T * 4)
    for row, painter in enumerate((communications, barracks, supply, power, security, shared)):
        for col in range(6):
            t = tile()
            painter(col, t)
            paste(sheet, 6 * T, col, row, t)
    lab.write_png(OUT / "bunker_regions.png", 6 * T, 6 * T, sheet)

    marks = bytearray(6 * T * 3 * T * 4)
    for state in range(4):
        paste(marks, 6 * T, state, 0, console(state))
    for state in range(5):
        paste(marks, 6 * T, state, 1, station(state))
    paste(marks, 6 * T, 0, 2, blast_door(False))
    paste(marks, 6 * T, 1, 2, blast_door(True))
    lab.write_png(OUT / "bunker_landmarks.png", 6 * T, 3 * T, marks)
    print("bunker sheets written to", OUT)


if __name__ == "__main__":
    main()
