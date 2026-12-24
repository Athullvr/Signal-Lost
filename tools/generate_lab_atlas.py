#!/usr/bin/env python3
"""Generate original, deterministic 1024x1024 RGBA laboratory environment atlas.

Uses Python standard library only (zlib, struct, math, random).
Pitch: 56 px (48x48 visible tile + 4 px extruded gutter on all sides) to prevent
linear-filtering bleed across adjacent atlas regions.
"""
from __future__ import annotations

import json
import math
import random
import struct
import zlib
from pathlib import Path

ATLAS_SIZE = 1024
TILE = 48
GUTTER = 4
PITCH = TILE + GUTTER * 2  # 56

# Phase 05A palette (RGB)
VOID = (10, 14, 16)
WALL_CORE = (15, 20, 23)
WALL_FACE = (52, 60, 64)
WALL_STEEL = (67, 76, 79)
WALL_LIP = (115, 123, 120)
CONCRETE_BASE = (50, 56, 59)
CONCRETE_LIGHT = (64, 71, 73)
CONCRETE_DARK = (34, 39, 42)
METAL_BASE = (60, 68, 72)
METAL_DARK = (38, 44, 47)
METAL_HI = (94, 104, 106)
AMBER = (216, 164, 93)
AMBER_MUTED = (146, 112, 64)
RUST = (92, 62, 48)
PAPER = (158, 152, 134)
PAPER_DARK = (108, 104, 90)
OIL = (18, 22, 24)
CABLE = (24, 28, 30)


def clamp(v: float, lo: float = 0.0, hi: float = 255.0) -> int:
    return int(lo if v < lo else (hi if v > hi else v))


def hash2d(x: int, y: int, seed: int) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 16)) & 0xFFFFFFFF
    return n / 4294967295.0


def smooth_noise(x: float, y: float, scale: float, seed: int) -> float:
    sx = x / scale
    sy = y / scale
    ix = math.floor(sx)
    iy = math.floor(sy)
    fx = sx - ix
    fy = sy - iy
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    a = hash2d(ix, iy, seed)
    b = hash2d(ix + 1, iy, seed)
    c = hash2d(ix, iy + 1, seed)
    d = hash2d(ix + 1, iy + 1, seed)
    return a + (b - a) * ux + (c - a) * uy + (a - b - c + d) * ux * uy


def fbm(x: float, y: float, seed: int) -> float:
    return (
        0.55 * smooth_noise(x, y, 14.0, seed)
        + 0.30 * smooth_noise(x, y, 6.0, seed + 17)
        + 0.15 * smooth_noise(x, y, 2.5, seed + 41)
    )


def mix(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
    return (
        clamp(c1[0] + (c2[0] - c1[0]) * t),
        clamp(c1[1] + (c2[1] - c1[1]) * t),
        clamp(c1[2] + (c2[2] - c1[2]) * t),
    )


def make_tile(fill: tuple[int, int, int, int] = (0, 0, 0, 0)) -> list[list[list[int]]]:
    return [[[fill[0], fill[1], fill[2], fill[3]] for _ in range(TILE)] for _ in range(TILE)]


def blend_px(tile: list[list[list[int]]], x: int, y: int, rgb: tuple[int, int, int], a: float) -> None:
    if 0 <= x < TILE and 0 <= y < TILE:
        if a <= 0.0:
            return
        a = 1.0 if a > 1.0 else a
        dst = tile[y][x]
        da = dst[3] / 255.0
        out_a = a + da * (1.0 - a)
        if out_a <= 1e-6:
            return
        for i in range(3):
            dst[i] = clamp((rgb[i] * a + dst[i] * da * (1.0 - a)) / out_a)
        dst[3] = clamp(out_a * 255.0)


def set_px(tile: list[list[list[int]]], x: int, y: int, rgb: tuple[int, int, int], a: int = 255) -> None:
    if 0 <= x < TILE and 0 <= y < TILE:
        tile[y][x] = [clamp(rgb[0]), clamp(rgb[1]), clamp(rgb[2]), clamp(a)]


def draw_line(tile: list[list[list[int]]], x0: float, y0: float, x1: float, y1: float, rgb: tuple[int, int, int], a: float, width: float = 1.0) -> None:
    steps = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) * 2))
    r = width * 0.5
    for i in range(steps + 1):
        t = i / steps
        cx = x0 + (x1 - x0) * t
        cy = y0 + (y1 - y0) * t
        for dy in range(-int(r) - 1, int(r) + 2):
            for dx in range(-int(r) - 1, int(r) + 2):
                px = int(cx + dx)
                py = int(cy + dy)
                d = math.hypot(px - cx, py - cy)
                if d <= r + 0.5:
                    falloff = 1.0 if d <= r else max(0.0, 1.0 - (d - r) / 0.5)
                    blend_px(tile, px, py, rgb, a * falloff)


def draw_rect(tile: list[list[list[int]]], x0: int, y0: int, x1: int, y1: int, rgb: tuple[int, int, int], a: float = 1.0) -> None:
    for y in range(max(0, y0), min(TILE, y1)):
        for x in range(max(0, x0), min(TILE, x1)):
            blend_px(tile, x, y, rgb, a)


def concrete_tile(variant: int) -> list[list[list[int]]]:
    tile = make_tile((*CONCRETE_BASE, 255))
    seed = 100 + variant * 73
    for y in range(TILE):
        for x in range(TILE):
            n = fbm(x, y, seed)
            grit = (hash2d(x, y, seed + 99) - 0.5) * 0.14
            t = 0.32 + n * 0.42 + grit * 0.8
            col = mix(CONCRETE_DARK, CONCRETE_LIGHT, t)
            # Subtle tile border expansion joint
            if x == 0 or y == 0:
                col = mix(col, (22, 26, 28), 0.26)
            elif x == TILE - 1 or y == TILE - 1:
                col = mix(col, CONCRETE_LIGHT, 0.04)
            set_px(tile, x, y, col, 255)
    # Variant details
    if variant == 1:
        draw_line(tile, 8, 6, 22, 19, (22, 26, 28), 0.28, 0.9)
        draw_line(tile, 22, 19, 34, 15, (22, 26, 28), 0.20, 0.7)
    elif variant == 2:
        for y in range(TILE):
            blend_px(tile, 24, y, (26, 30, 33), 0.24)
            blend_px(tile, 25, y, CONCRETE_LIGHT, 0.07)
    elif variant == 3:
        for y in range(TILE):
            for x in range(TILE):
                d = math.hypot(x - 36, y - 34)
                if d < 14:
                    blend_px(tile, x, y, (24, 28, 30), (1.0 - d / 14.0) * 0.34)
    return tile


def metal_tile(variant: int) -> list[list[list[int]]]:
    tile = make_tile((*METAL_BASE, 255))
    seed = 500 + variant * 59
    for y in range(TILE):
        for x in range(TILE):
            brush = (hash2d(x // 3, y, seed) - 0.5) * 0.12
            n = fbm(x, y, seed + 7)
            col = mix(METAL_DARK, METAL_HI, 0.32 + n * 0.36 + brush)
            if x in (0, TILE - 1) or y in (0, TILE - 1):
                col = mix(col, (18, 22, 24), 0.38)
            elif x == 1 or y == 1:
                col = mix(col, METAL_HI, 0.12)
            set_px(tile, x, y, col, 255)
    # Corner rivets
    for rx, ry in ((5, 5), (TILE - 6, 5), (5, TILE - 6), (TILE - 6, TILE - 6)):
        draw_rect(tile, rx - 1, ry - 1, rx + 2, ry + 2, METAL_DARK, 0.75)
        set_px(tile, rx, ry, METAL_HI, 255)
    if variant == 0:
        for oy in range(10, TILE - 8, 8):
            for ox in range(10, TILE - 8, 8):
                draw_line(tile, ox, oy, ox + 3, oy + 3, METAL_HI, 0.25, 0.8)
    else:
        for x in range(8, TILE - 8):
            blend_px(tile, x, 24, METAL_DARK, 0.65)
            blend_px(tile, x, 25, METAL_HI, 0.25)
    return tile


def grate_tile() -> list[list[list[int]]]:
    tile = concrete_tile(0)
    draw_rect(tile, 6, 6, TILE - 6, TILE - 6, (18, 22, 24), 0.92)
    draw_rect(tile, 8, 8, TILE - 8, TILE - 8, (10, 13, 15), 0.96)
    for x in range(10, TILE - 9, 4):
        draw_rect(tile, x, 8, x + 2, TILE - 8, METAL_BASE, 0.85)
    for y in range(14, TILE - 9, 10):
        draw_rect(tile, 8, y, TILE - 8, y + 2, METAL_HI, 0.65)
    # Subtle bevel rim
    for i in range(6, TILE - 6):
        blend_px(tile, i, 6, METAL_HI, 0.5)
        blend_px(tile, i, TILE - 7, METAL_DARK, 0.8)
    return tile


def threshold_tile() -> list[list[list[int]]]:
    tile = metal_tile(1)
    for y in range(18, 30):
        for x in range(2, TILE - 2):
            stripe = ((x + y) // 6) % 2 == 0
            if stripe:
                blend_px(tile, x, y, AMBER_MUTED, 0.58)
            else:
                blend_px(tile, x, y, (20, 22, 23), 0.65)
    draw_line(tile, 2, 18, TILE - 2, 18, METAL_HI, 0.5, 1.0)
    draw_line(tile, 2, 30, TILE - 2, 30, METAL_HI, 0.5, 1.0)
    return tile


def wall_tile(mask: int) -> list[list[list[int]]]:
    # mask bits: N=1, E=2, S=4, W=8 (1 => adjacent cell is floor)
    n_f = (mask & 1) != 0
    e_f = (mask & 2) != 0
    s_f = (mask & 4) != 0
    w_f = (mask & 8) != 0
    tile = make_tile((*WALL_CORE, 255))
    seed = 900 + mask * 31
    for y in range(TILE):
        for x in range(TILE):
            n = fbm(x, y, seed)
            base = mix(VOID, (20, 26, 30), 0.3 + 0.5 * n)
            set_px(tile, x, y, base, 255)
    depth = 7
    lip = 2
    for y in range(TILE):
        for x in range(TILE):
            dist_n = y if n_f else 999
            dist_s = (TILE - 1 - y) if s_f else 999
            dist_w = x if w_f else 999
            dist_e = (TILE - 1 - x) if e_f else 999
            d = min(dist_n, dist_s, dist_w, dist_e)
            if d < depth:
                noise = (hash2d(x, y, seed + 13) - 0.5) * 0.14
                if d < lip:
                    col = mix(WALL_FACE, WALL_LIP, 0.72 + noise)
                else:
                    t = (d - lip) / max(1.0, depth - lip)
                    col = mix(WALL_STEEL, WALL_CORE, t * 0.65 - noise * 0.4)
                # Structural vertical seam / bolt ticks
                if (n_f or s_f) and (x % 16 == 0) and d >= lip:
                    col = mix(col, VOID, 0.45)
                if (e_f or w_f) and (y % 16 == 0) and d >= lip:
                    col = mix(col, VOID, 0.45)
                set_px(tile, x, y, col, 255)
    # Corner highlight brackets when two edges meet
    for cy in ((0, 1) if n_f else (TILE - 2, TILE - 1) if s_f else ()):
        for cx in ((0, 1) if w_f else (TILE - 2, TILE - 1) if e_f else ()):
            set_px(tile, cx, cy, WALL_LIP, 255)
    return tile


def pipe_tile(horizontal: bool) -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    if horizontal:
        draw_rect(tile, 0, 16, TILE, 22, METAL_DARK, 0.95)
        draw_rect(tile, 0, 17, TILE, 20, METAL_HI, 0.90)
        draw_rect(tile, 0, 25, TILE, 30, METAL_DARK, 0.95)
        draw_rect(tile, 0, 26, TILE, 28, (96, 86, 70), 0.90)
        for cx in (12, 36):
            draw_rect(tile, cx - 2, 15, cx + 2, 23, WALL_LIP, 0.9)
            draw_rect(tile, cx - 2, 24, cx + 2, 31, AMBER_MUTED, 0.9)
    else:
        draw_rect(tile, 16, 0, 22, TILE, METAL_DARK, 0.95)
        draw_rect(tile, 17, 0, 20, TILE, METAL_HI, 0.90)
        draw_rect(tile, 25, 0, 30, TILE, METAL_DARK, 0.95)
        draw_rect(tile, 26, 0, 28, TILE, (96, 86, 70), 0.90)
        for cy in (12, 36):
            draw_rect(tile, 15, cy - 2, 23, cy + 2, WALL_LIP, 0.9)
            draw_rect(tile, 24, cy - 2, 31, cy + 2, AMBER_MUTED, 0.9)
    return tile


def door_tile(is_open: bool) -> list[list[list[int]]]:
    if is_open:
        tile = threshold_tile()
        # Side rails clear the walkable doorway
        draw_rect(tile, 0, 0, 5, TILE, METAL_DARK, 0.95)
        draw_rect(tile, TILE - 5, 0, TILE, TILE, METAL_DARK, 0.95)
        draw_rect(tile, 1, 0, 4, TILE, (139, 200, 168), 0.35)
        draw_rect(tile, TILE - 4, 0, TILE - 1, TILE, (139, 200, 168), 0.35)
        return tile
    tile = make_tile((*WALL_CORE, 255))
    draw_rect(tile, 2, 2, TILE - 2, TILE - 2, METAL_DARK, 1.0)
    for y in range(6, TILE - 6, 6):
        draw_rect(tile, 4, y, TILE - 4, y + 4, METAL_BASE, 1.0)
        draw_line(tile, 4, y, TILE - 4, y, METAL_HI, 0.65, 1.0)
    # Muted amber warning stripe along shutter bottom/top
    draw_rect(tile, 4, 4, TILE - 4, 7, AMBER_MUTED, 0.85)
    draw_rect(tile, 4, TILE - 7, TILE - 4, TILE - 4, AMBER_MUTED, 0.85)
    # Frame
    for i in range(TILE):
        set_px(tile, i, 1, WALL_LIP, 255)
        set_px(tile, i, TILE - 2, WALL_LIP, 255)
    return tile


def ao_tile(edge: str) -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    span = 11
    for y in range(TILE):
        for x in range(TILE):
            if edge == "n":
                d = y
            elif edge == "s":
                d = TILE - 1 - y
            elif edge == "w":
                d = x
            else:
                d = TILE - 1 - x
            if d < span:
                a = ((1.0 - d / span) ** 1.6) * 0.48
                blend_px(tile, x, y, (4, 6, 8), a)
    return tile


def decal_crack() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    draw_line(tile, 9, 12, 22, 24, (14, 17, 19), 0.78, 1.2)
    draw_line(tile, 22, 24, 38, 29, (14, 17, 19), 0.68, 1.0)
    draw_line(tile, 22, 24, 19, 39, (14, 17, 19), 0.55, 0.9)
    draw_line(tile, 31, 27, 36, 17, (14, 17, 19), 0.45, 0.7)
    return tile


def decal_stain() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    for y in range(TILE):
        for x in range(TILE):
            d = math.hypot((x - 24) * 1.0, (y - 25) * 1.2) + (fbm(x, y, 711) - 0.5) * 10.0
            if d < 15.0:
                a = (1.0 - d / 15.0) * 0.48
                blend_px(tile, x, y, OIL, a)
    return tile


def decal_papers() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    rng = random.Random(2026)
    for cx, cy, ang in ((18, 20, 0.25), (30, 27, -0.32), (22, 33, 0.1)):
        ca, sa = math.cos(ang), math.sin(ang)
        for ly in range(-4, 5):
            for lx in range(-3, 4):
                rx = int(cx + lx * ca - ly * sa)
                ry = int(cy + lx * sa + ly * ca)
                col = PAPER if rng.random() > 0.2 else PAPER_DARK
                if ly in (-2, 0, 2) and -2 <= lx <= 1:
                    col = mix(col, (50, 52, 48), 0.45)
                blend_px(tile, rx, ry, col, 0.78)
    return tile


def decal_cable() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    prev = (4.0, 20.0)
    for i in range(1, 20):
        t = i / 19.0
        nx = 4.0 + t * 40.0
        ny = 20.0 + math.sin(t * math.pi * 1.8) * 10.0
        draw_line(tile, prev[0], prev[1], nx, ny, CABLE, 0.90, 2.2)
        draw_line(tile, prev[0], prev[1] - 0.6, nx, ny - 0.6, METAL_BASE, 0.45, 0.8)
        prev = (nx, ny)
    return tile


def decal_debris() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    rng = random.Random(420)
    for _ in range(16):
        x = rng.randint(8, 39)
        y = rng.randint(8, 39)
        sz = rng.randint(1, 2)
        col = RUST if rng.random() < 0.22 else (CONCRETE_LIGHT if rng.random() < 0.6 else METAL_BASE)
        draw_rect(tile, x, y, x + sz, y + sz, col, 0.78)
    return tile


def decal_scuff() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    draw_line(tile, 10, 18, 32, 23, (20, 24, 26), 0.36, 2.4)
    draw_line(tile, 15, 29, 37, 32, (20, 24, 26), 0.30, 1.8)
    return tile


def prop_cabinet() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    # Shadow footprint
    draw_rect(tile, 9, 8, 39, 26, (6, 8, 10), 0.45)
    # Main steel cabinet hugging top edge
    draw_rect(tile, 8, 3, 40, 22, METAL_DARK, 0.98)
    draw_rect(tile, 10, 5, 38, 20, METAL_STEEL if False else WALL_STEEL, 0.98)
    draw_line(tile, 10, 5, 38, 5, WALL_LIP, 0.85, 1.0)
    draw_line(tile, 24, 5, 24, 20, METAL_DARK, 0.85, 1.0)
    # Vents & amber dial
    for vy in (9, 12, 15):
        draw_rect(tile, 13, vy, 21, vy + 1, (20, 24, 26), 0.9)
    draw_rect(tile, 29, 9, 33, 12, AMBER_MUTED, 0.9)
    # Trailing floor cable
    draw_line(tile, 16, 22, 14, 30, CABLE, 0.85, 1.8)
    draw_line(tile, 14, 30, 26, 36, CABLE, 0.8, 1.8)
    return tile


def prop_console() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    draw_rect(tile, 7, 7, 41, 25, (6, 8, 10), 0.45)
    draw_rect(tile, 8, 4, 40, 21, METAL_DARK, 0.98)
    draw_rect(tile, 10, 6, 38, 19, CONCRETE_BASE, 0.98)
    draw_rect(tile, 14, 8, 26, 15, (28, 42, 46), 0.95)
    draw_rect(tile, 15, 9, 25, 14, (62, 96, 98), 0.45)
    draw_rect(tile, 29, 9, 35, 16, METAL_HI, 0.65)
    draw_line(tile, 32, 21, 35, 31, CABLE, 0.82, 1.6)
    return tile


def prop_crates() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    draw_rect(tile, 8, 8, 25, 24, (6, 8, 10), 0.42)
    draw_rect(tile, 7, 5, 23, 21, RUST, 0.95)
    draw_rect(tile, 9, 7, 21, 19, (112, 82, 62), 0.92)
    draw_line(tile, 9, 13, 21, 13, METAL_DARK, 0.75, 1.0)
    draw_rect(tile, 24, 13, 39, 28, (6, 8, 10), 0.42)
    draw_rect(tile, 23, 11, 37, 25, METAL_DARK, 0.96)
    draw_rect(tile, 25, 13, 35, 23, WALL_STEEL, 0.95)
    draw_rect(tile, 29, 13, 31, 23, AMBER_MUTED, 0.7)
    return tile


def prop_drain_cluster() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    for y in range(TILE):
        for x in range(TILE):
            d = math.hypot(x - 24, y - 24)
            if d < 18:
                blend_px(tile, x, y, OIL, (1.0 - d / 18.0) * 0.42)
    draw_rect(tile, 15, 15, 33, 33, METAL_DARK, 0.95)
    for x in range(17, 32, 3):
        draw_rect(tile, x, 17, x + 2, 31, METAL_BASE, 0.9)
    draw_line(tile, 15, 15, 33, 15, METAL_HI, 0.65, 1.0)
    draw_line(tile, 0, 24, 15, 24, METAL_BASE, 0.78, 3.0)
    return tile


def prop_vent() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    draw_rect(tile, 10, 12, 38, 36, METAL_DARK, 0.95)
    for y in range(15, 34, 4):
        draw_rect(tile, 13, y, 35, y + 2, WALL_STEEL, 0.9)
        draw_line(tile, 13, y, 35, y, WALL_LIP, 0.55, 1.0)
    return tile


def prop_cables_cluster() -> list[list[list[int]]]:
    tile = make_tile((0, 0, 0, 0))
    for radius, col in ((10.0, CABLE), (7.5, METAL_DARK), (5.0, CABLE)):
        for i in range(48):
            a = (i / 48.0) * math.tau
            px = 24.0 + math.cos(a) * radius
            py = 24.0 + math.sin(a) * radius
            draw_rect(tile, int(px) - 1, int(py) - 1, int(px) + 1, int(py) + 1, col, 0.92)
    draw_line(tile, 24, 14, 46, 18, CABLE, 0.9, 2.0)
    draw_line(tile, 16, 30, 3, 35, CABLE, 0.85, 1.8)
    return tile


def blit_with_gutter(canvas: bytearray, col: int, row: int, tile: list[list[list[int]]]) -> dict[str, int]:
    ox = col * PITCH + GUTTER
    oy = row * PITCH + GUTTER
    for y in range(-GUTTER, TILE + GUTTER):
        sy = 0 if y < 0 else (TILE - 1 if y >= TILE else y)
        for x in range(-GUTTER, TILE + GUTTER):
            sx = 0 if x < 0 else (TILE - 1 if x >= TILE else x)
            px = tile[sy][sx]
            idx = ((oy + y) * ATLAS_SIZE + (ox + x)) * 4
            canvas[idx] = px[0]
            canvas[idx + 1] = px[1]
            canvas[idx + 2] = px[2]
            canvas[idx + 3] = px[3]
    return {"x": ox, "y": oy, "w": TILE, "h": TILE}


def write_png(path: Path, width: int, height: int, rgba: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(rgba[start : start + stride])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.write_bytes(png)


def main() -> None:
    out_dir = Path("assets/lab/environment")
    out_dir.mkdir(parents=True, exist_ok=True)
    canvas = bytearray(ATLAS_SIZE * ATLAS_SIZE * 4)
    regions: dict[str, dict[str, int]] = {}

    for i in range(4):
        regions[f"concrete_{i}"] = blit_with_gutter(canvas, i, 0, concrete_tile(i))
    for i in range(2):
        regions[f"metal_{i}"] = blit_with_gutter(canvas, 4 + i, 0, metal_tile(i))
    regions["grate_0"] = blit_with_gutter(canvas, 6, 0, grate_tile())
    regions["threshold_0"] = blit_with_gutter(canvas, 7, 0, threshold_tile())

    for mask in range(16):
        regions[f"wall_{mask}"] = blit_with_gutter(canvas, mask % 8, 1 + mask // 8, wall_tile(mask))

    regions["pipe_h"] = blit_with_gutter(canvas, 0, 3, pipe_tile(True))
    regions["pipe_v"] = blit_with_gutter(canvas, 1, 3, pipe_tile(False))
    regions["door_closed"] = blit_with_gutter(canvas, 2, 3, door_tile(False))
    regions["door_open"] = blit_with_gutter(canvas, 3, 3, door_tile(True))
    for idx, edge in enumerate(("n", "e", "s", "w")):
        regions[f"ao_{edge}"] = blit_with_gutter(canvas, 4 + idx, 3, ao_tile(edge))

    decals = [
        ("decal_crack", decal_crack()),
        ("decal_stain", decal_stain()),
        ("decal_papers", decal_papers()),
        ("decal_cable", decal_cable()),
        ("decal_debris", decal_debris()),
        ("decal_scuff", decal_scuff()),
    ]
    for idx, (name, tile) in enumerate(decals):
        regions[name] = blit_with_gutter(canvas, idx, 4, tile)

    props = [
        ("prop_cabinet", prop_cabinet()),
        ("prop_console", prop_console()),
        ("prop_crates", prop_crates()),
        ("prop_drain_cluster", prop_drain_cluster()),
        ("prop_vent", prop_vent()),
        ("prop_cables_cluster", prop_cables_cluster()),
    ]
    for idx, (name, tile) in enumerate(props):
        regions[name] = blit_with_gutter(canvas, idx, 5, tile)

    atlas_path = out_dir / "lab_atlas.png"
    write_png(atlas_path, ATLAS_SIZE, ATLAS_SIZE, canvas)
    manifest = {
        "atlas": "res://assets/lab/environment/lab_atlas.png",
        "size": [ATLAS_SIZE, ATLAS_SIZE],
        "tile_size": TILE,
        "gutter": GUTTER,
        "pitch": PITCH,
        "wall_mask_bits": {"N": 1, "E": 2, "S": 4, "W": 8},
        "regions": regions,
    }
    (out_dir / "atlas_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"Wrote {atlas_path} ({atlas_path.stat().st_size} bytes) with {len(regions)} regions.")


if __name__ == "__main__":
    main()
