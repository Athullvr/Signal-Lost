#!/usr/bin/env python3
"""Generate original top-down production sprite sheets for Phase 05B.4:
- assets/lab/actors/survivor_sheet.png (192x240, 48x48 cells, 4 cols x 5 rows)
- assets/lab/actors/hunter_sheet.png   (256x256, 64x64 cells, 4 cols x 4 rows)
- assets/lab/landmarks/landmarks_sheet.png (288x144, 48x48 cells, 6 cols x 3 rows)

Python stdlib only (zlib, struct, math).
"""
from __future__ import annotations

import json
import math
import struct
import zlib
from pathlib import Path


def clamp(v: float, lo: float = 0.0, hi: float = 255.0) -> int:
    return int(lo if v < lo else (hi if v > hi else v))


def make_img(w: int, h: int) -> bytearray:
    return bytearray(w * h * 4)


def blend(buf: bytearray, w: int, h: int, x: int, y: int, rgb: tuple[int, int, int], a: float) -> None:
    if not (0 <= x < w and 0 <= y < h) or a <= 0.0:
        return
    a = 1.0 if a > 1.0 else a
    idx = (y * w + x) * 4
    da = buf[idx + 3] / 255.0
    out_a = a + da * (1.0 - a)
    if out_a <= 1e-6:
        return
    for i in range(3):
        buf[idx + i] = clamp((rgb[i] * a + buf[idx + i] * da * (1.0 - a)) / out_a)
    buf[idx + 3] = clamp(out_a * 255.0)


def ellipse(buf: bytearray, w: int, h: int, cx: float, cy: float, rx: float, ry: float,
            rgb: tuple[int, int, int], a: float = 1.0, angle: float = 0.0, edge: float = 0.8) -> None:
    ca, sa = math.cos(angle), math.sin(angle)
    rad = max(rx, ry) + 2.0
    for y in range(max(0, int(cy - rad)), min(h, int(cy + rad) + 1)):
        for x in range(max(0, int(cx - rad)), min(w, int(cx + rad) + 1)):
            dx, dy = x - cx, y - cy
            lx = (dx * ca + dy * sa) / rx
            ly = (-dx * sa + dy * ca) / ry
            d = math.hypot(lx, ly)
            if d <= 1.0:
                cov = 1.0 if d < 0.88 else max(0.0, (1.0 - d) / (0.12 * edge + 1e-5))
                blend(buf, w, h, x, y, rgb, a * cov)


def rect(buf: bytearray, w: int, h: int, x0: int, y0: int, x1: int, y1: int,
         rgb: tuple[int, int, int], a: float = 1.0) -> None:
    for y in range(max(0, y0), min(h, y1)):
        for x in range(max(0, x0), min(w, x1)):
            blend(buf, w, h, x, y, rgb, a)


def line(buf: bytearray, w: int, h: int, x0: float, y0: float, x1: float, y1: float,
         rgb: tuple[int, int, int], a: float = 1.0, width: float = 1.6) -> None:
    steps = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) * 2.5))
    r = width * 0.5
    for i in range(steps + 1):
        t = i / steps
        cx = x0 + (x1 - x0) * t
        cy = y0 + (y1 - y0) * t
        for dy in range(-int(r) - 1, int(r) + 2):
            for dx in range(-int(r) - 1, int(r) + 2):
                px, py = int(cx + dx), int(cy + dy)
                d = math.hypot(px - cx, py - cy)
                if d <= r + 0.5:
                    f = 1.0 if d <= r else max(0.0, 1.0 - (d - r) / 0.5)
                    blend(buf, w, h, px, py, rgb, a * f)


def rot_pt(px: float, py: float, angle: float) -> tuple[float, float]:
    ca, sa = math.cos(angle), math.sin(angle)
    return (px * ca - py * sa, px * sa + py * ca)


def write_png(path: Path, width: int, height: int, rgba: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        s = y * stride
        raw.extend(rgba[s : s + stride])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b""))


# ---- Survivor Sheet (48x48 frames, 4 cols x 5 rows) ----
# Rows: 0=Down, 1=Right, 2=Up, 3=Left, 4=Captive (col 0)
def draw_survivor_frame(buf: bytearray, sheet_w: int, sheet_h: int, col: int, row: int,
                        angle: float, stride: float, captive: bool = False) -> None:
    ox, oy = col * 48 + 24.0, row * 48 + 24.0
    # Contact shadow
    ellipse(buf, sheet_w, sheet_h, ox, oy + 2.0, 11.5, 9.5, (4, 6, 8), 0.48)

    if captive:
        # Curled kneeling silhouette with restraint cuffs & muted collar beacon
        ellipse(buf, sheet_w, sheet_h, ox - 2, oy + 1, 9.5, 7.5, (52, 60, 64), 1.0, 0.3)
        ellipse(buf, sheet_w, sheet_h, ox + 1, oy + 2, 7.0, 5.5, (78, 86, 88), 1.0, 0.2)
        ellipse(buf, sheet_w, sheet_h, ox - 3, oy - 3, 5.2, 4.8, (150, 152, 144), 1.0)
        ellipse(buf, sheet_w, sheet_h, ox - 4, oy - 4, 2.6, 2.2, (192, 188, 174), 0.9)
        # Restraint bands
        line(buf, sheet_w, sheet_h, ox + 2, oy - 2, ox + 6, oy + 4, (186, 152, 210), 0.92, 2.0)
        line(buf, sheet_w, sheet_h, ox - 2, oy + 6, ox + 5, oy + 5, (186, 152, 210), 0.85, 1.8)
        return

    # Local coords: +X = forward, +Y = right side
    def tp(lx: float, ly: float) -> tuple[float, float]:
        rx, ry = rot_pt(lx, ly, angle)
        return (ox + rx, oy + ry)

    # Boots (animated stride)
    l_foot = tp(stride * 5.0, -4.6)
    r_foot = tp(-stride * 5.0, 4.6)
    ellipse(buf, sheet_w, sheet_h, l_foot[0], l_foot[1], 3.8, 2.6, (28, 32, 34), 1.0, angle)
    ellipse(buf, sheet_w, sheet_h, r_foot[0], r_foot[1], 3.8, 2.6, (28, 32, 34), 1.0, angle)

    # Instrument backpack behind torso
    bp = tp(-6.2, 0.0)
    ellipse(buf, sheet_w, sheet_h, bp[0], bp[1], 4.2, 6.2, (40, 46, 48), 1.0, angle)
    bp_hi = tp(-7.0, 0.0)
    ellipse(buf, sheet_w, sheet_h, bp_hi[0], bp_hi[1], 1.8, 4.2, (88, 96, 94), 0.9, angle)

    # Broad padded expedition shoulders & coat
    sh_c = tp(-0.5, 0.0)
    ellipse(buf, sheet_w, sheet_h, sh_c[0], sh_c[1], 6.4, 9.6, (66, 76, 80), 1.0, angle)
    sh_hi = tp(0.6, 0.0)
    ellipse(buf, sheet_w, sheet_h, sh_hi[0], sh_hi[1], 4.5, 7.6, (92, 104, 106), 0.85, angle)

    # Shoulder harness straps / subtle accent patch (re-tinted lightly per peer)
    s_l0, s_l1 = tp(-3.0, -4.5), tp(3.5, -4.0)
    s_r0, s_r1 = tp(-3.0, 4.5), tp(3.5, 4.0)
    line(buf, sheet_w, sheet_h, s_l0[0], s_l0[1], s_l1[0], s_l1[1], (34, 38, 40), 0.95, 1.8)
    line(buf, sheet_w, sheet_h, s_r0[0], s_r0[1], s_r1[0], s_r1[1], (34, 38, 40), 0.95, 1.8)

    # Left arm swinging opposite stride
    la0, la1 = tp(0.5, -8.5), tp(4.5 - stride * 2.5, -7.8)
    line(buf, sheet_w, sheet_h, la0[0], la0[1], la1[0], la1[1], (58, 66, 70), 1.0, 4.2)
    ellipse(buf, sheet_w, sheet_h, la1[0], la1[1], 2.1, 2.0, (42, 46, 46), 1.0)

    # Right arm extended holding aluminum flashlight
    ra0, ra1 = tp(1.0, 8.2), tp(7.8, 6.2)
    line(buf, sheet_w, sheet_h, ra0[0], ra0[1], ra1[0], ra1[1], (62, 70, 74), 1.0, 4.2)
    fl0, fl1 = tp(7.4, 6.2), tp(11.6, 5.6)
    line(buf, sheet_w, sheet_h, fl0[0], fl0[1], fl1[0], fl1[1], (122, 132, 134), 1.0, 2.6)
    tip = tp(12.2, 5.5)
    ellipse(buf, sheet_w, sheet_h, tip[0], tip[1], 1.6, 1.6, (245, 229, 201), 0.95)

    # Helmet / respirator head
    hd = tp(1.2, 0.0)
    ellipse(buf, sheet_w, sheet_h, hd[0], hd[1], 5.6, 5.4, (44, 50, 52), 1.0, angle)
    ellipse(buf, sheet_w, sheet_h, hd[0], hd[1], 4.6, 4.4, (164, 168, 160), 1.0, angle)
    hl = tp(0.6, -1.0)
    ellipse(buf, sheet_w, sheet_h, hl[0], hl[1], 2.6, 2.2, (206, 208, 198), 0.8, angle)
    # Dark visor & respirator snout
    vs = tp(4.4, 0.0)
    ellipse(buf, sheet_w, sheet_h, vs[0], vs[1], 2.0, 3.2, (26, 34, 38), 1.0, angle)


# ---- Hunter Sheet (64x64 frames, 4 cols x 4 rows) ----
def draw_hunter_frame(buf: bytearray, sheet_w: int, sheet_h: int, col: int, row: int,
                      angle: float, stride: float, reach: float) -> None:
    ox, oy = col * 64 + 32.0, row * 64 + 32.0
    # Dark soft contact shadow (only rendered when hunter passes visibility gate!)
    ellipse(buf, sheet_w, sheet_h, ox, oy + 2.0, 17.0, 14.0, (4, 4, 6), 0.45)

    def tp(lx: float, ly: float) -> tuple[float, float]:
        rx, ry = rot_pt(lx, ly, angle)
        return (ox + rx, oy + ry)

    # Long gaunt hind legs
    for side_s, phase in ((-1.0, stride), (1.0, -stride)):
        hip = tp(-7.0, side_s * 6.5)
        knee = tp(-13.0 + phase * 4.0, side_s * 11.5)
        foot = tp(-17.0 + phase * 7.0, side_s * 8.0)
        line(buf, sheet_w, sheet_h, hip[0], hip[1], knee[0], knee[1], (52, 46, 46), 1.0, 3.4)
        line(buf, sheet_w, sheet_h, knee[0], knee[1], foot[0], foot[1], (38, 33, 34), 1.0, 2.2)

    # Asymmetric hooked forelimbs reaching forward
    for side_s, ext in ((-1.0, reach + stride * 0.3), (1.0, reach - stride * 0.3)):
        sh = tp(2.0, side_s * 8.5)
        elbow = tp(6.0 + ext * 3.0, side_s * 16.5)
        wrist = tp(17.5 + ext * 5.0, side_s * 11.5)
        claw = tp(23.5 + ext * 5.0, side_s * 7.0)
        line(buf, sheet_w, sheet_h, sh[0], sh[1], elbow[0], elbow[1], (62, 54, 52), 1.0, 4.0)
        line(buf, sheet_w, sheet_h, elbow[0], elbow[1], wrist[0], wrist[1], (116, 108, 102), 1.0, 2.8)
        line(buf, sheet_w, sheet_h, wrist[0], wrist[1], claw[0], claw[1], (164, 152, 142), 0.96, 1.5)

    # Hunched sinew torso & ribcage
    t0 = tp(-4.0, 0.0)
    ellipse(buf, sheet_w, sheet_h, t0[0], t0[1], 10.5, 7.6, (38, 33, 34), 1.0, angle)
    t1 = tp(0.0, 0.0)
    ellipse(buf, sheet_w, sheet_h, t1[0], t1[1], 7.8, 6.2, (74, 66, 63), 0.92, angle)
    # Pale bone spine ridge
    for sx in (-9, -5, -1, 3):
        vp = tp(float(sx), 0.0)
        ellipse(buf, sheet_w, sheet_h, vp[0], vp[1], 1.6, 2.6, (152, 142, 132), 0.9, angle)

    # Narrow elongated skull with sunken dark sockets
    sk = tp(8.2, 0.0)
    ellipse(buf, sheet_w, sheet_h, sk[0], sk[1], 6.4, 4.2, (148, 138, 130), 1.0, angle)
    sk_hi = tp(7.2, -0.6)
    ellipse(buf, sheet_w, sheet_h, sk_hi[0], sk_hi[1], 3.8, 2.4, (186, 176, 166), 0.85, angle)
    for ey in (-1.9, 1.9):
        ep = tp(11.0, ey)
        ellipse(buf, sheet_w, sheet_h, ep[0], ep[1], 1.4, 1.1, (16, 12, 12), 1.0, angle)


# ---- Landmarks Sheet (48x48 frames, 6 cols x 3 rows) ----
def draw_terminal(buf: bytearray, w: int, h: int, col: int, state: int) -> None:
    ox, oy = col * 48, 0
    # Shadow + base pedestal
    rect(buf, w, h, ox + 9, oy + 10, ox + 40, oy + 40, (6, 8, 10), 0.52)
    rect(buf, w, h, ox + 8, oy + 8, ox + 40, oy + 38, (40, 48, 52), 1.0)
    rect(buf, w, h, ox + 10, oy + 10, ox + 38, oy + 36, (76, 86, 90), 1.0)
    rect(buf, w, h, ox + 10, oy + 10, ox + 38, oy + 12, (132, 142, 140), 0.9)
    # Angled CRT display
    screen_col = (26, 46, 54)
    if state == 1:
        screen_col = (64, 118, 142)
    elif state == 2:
        screen_col = (94, 78, 48)
    elif state == 3:
        screen_col = (56, 116, 88)
    rect(buf, w, h, ox + 13, oy + 13, ox + 35, oy + 25, (20, 26, 28), 1.0)
    rect(buf, w, h, ox + 15, oy + 15, ox + 33, oy + 23, screen_col, 1.0)
    # Keyboard deck
    rect(buf, w, h, ox + 13, oy + 27, ox + 35, oy + 34, (36, 42, 46), 1.0)
    for kx in range(15, 34, 3):
        rect(buf, w, h, ox + kx, oy + 29, ox + kx + 2, oy + 32, (108, 116, 116), 0.7)
    # Status LEDs
    led = (92, 169, 230) if state == 0 else ((216, 164, 93) if state in (1, 2) else (139, 200, 168))
    rect(buf, w, h, ox + 13, oy + 35, ox + 17, oy + 37, led, 1.0)
    rect(buf, w, h, ox + 31, oy + 35, ox + 35, oy + 37, led, 1.0)


def draw_relay(buf: bytearray, w: int, h: int, col: int, state: int) -> None:
    ox, oy = col * 48, 48
    rect(buf, w, h, ox + 7, oy + 8, ox + 42, oy + 42, (6, 8, 10), 0.52)
    rect(buf, w, h, ox + 6, oy + 6, ox + 42, oy + 40, (44, 48, 50), 1.0)
    rect(buf, w, h, ox + 8, oy + 8, ox + 40, oy + 38, (68, 76, 78), 1.0)
    # Twin breaker doors with hazard border
    rect(buf, w, h, ox + 10, oy + 11, ox + 23, oy + 35, (48, 54, 56), 1.0)
    rect(buf, w, h, ox + 25, oy + 11, ox + 38, oy + 35, (48, 54, 56), 1.0)
    rect(buf, w, h, ox + 10, oy + 11, ox + 38, oy + 13, (164, 124, 68), 0.85)
    # Dual LED indicators: state 0=ready, 1=solo, 2=coop, 3=paused, 4=complete
    l_col = (216, 164, 93) if state in (1, 2, 3) else ((139, 200, 168) if state == 4 else (92, 102, 104))
    r_col = (216, 164, 93) if state == 2 else ((139, 200, 168) if state == 4 else (92, 102, 104))
    rect(buf, w, h, ox + 14, oy + 18, ox + 19, oy + 23, l_col, 1.0)
    rect(buf, w, h, ox + 29, oy + 18, ox + 34, oy + 23, r_col, 1.0)
    # Conduit link bar at bottom
    rect(buf, w, h, ox + 12, oy + 29, ox + 36, oy + 32, (28, 32, 34), 1.0)
    if state in (2, 4):
        rect(buf, w, h, ox + 14, oy + 30, ox + 34, oy + 31, l_col, 1.0)


def draw_exit(buf: bytearray, w: int, h: int, col: int, unlocked: bool) -> None:
    ox, oy = col * 48, 96
    rect(buf, w, h, ox + 2, oy + 2, ox + 46, oy + 46, (32, 38, 40), 1.0)
    rect(buf, w, h, ox + 4, oy + 4, ox + 44, oy + 44, (58, 66, 70), 1.0)
    if unlocked:
        rect(buf, w, h, ox + 8, oy + 8, ox + 40, oy + 40, (24, 52, 40), 1.0)
        # Green chevron beacon
        line(buf, w, h, ox + 16, oy + 28, ox + 24, oy + 18, (139, 200, 168), 1.0, 3.0)
        line(buf, w, h, ox + 32, oy + 28, ox + 24, oy + 18, (139, 200, 168), 1.0, 3.0)
        rect(buf, w, h, ox + 6, oy + 38, ox + 42, oy + 42, (139, 200, 168), 0.9)
    else:
        # Locked pressure bulkhead with red lock bar
        for y in range(10, 38, 7):
            rect(buf, w, h, ox + 8, oy + y, ox + 40, oy + y + 4, (40, 46, 48), 1.0)
        rect(buf, w, h, ox + 6, oy + 21, ox + 42, oy + 27, (163, 59, 55), 0.95)
        rect(buf, w, h, ox + 6, oy + 38, ox + 42, oy + 42, (146, 112, 64), 0.85)


def main() -> None:
    actors_dir = Path("assets/lab/actors")
    land_dir = Path("assets/lab/landmarks")
    actors_dir.mkdir(parents=True, exist_ok=True)
    land_dir.mkdir(parents=True, exist_ok=True)

    # Survivor sheet: 4 cols x 5 rows of 48x48 = 192x240
    sw, sh = 192, 240
    surv = make_img(sw, sh)
    angles = (math.pi * 0.5, 0.0, -math.pi * 0.5, math.pi)  # Down, Right, Up, Left
    strides = (0.0, 0.85, 0.0, -0.85)
    for r, ang in enumerate(angles):
        for c, st in enumerate(strides):
            draw_survivor_frame(surv, sw, sh, c, r, ang, st)
    draw_survivor_frame(surv, sw, sh, 0, 4, 0.0, 0.0, captive=True)
    write_png(actors_dir / "survivor_sheet.png", sw, sh, surv)

    # Hunter sheet: 4 cols x 4 rows of 64x64 = 256x256
    hw, hh = 256, 256
    hunt = make_img(hw, hh)
    h_strides = (0.0, 0.9, 0.25, -0.9)
    h_reaches = (0.0, 0.35, 0.95, 0.35)
    for r, ang in enumerate(angles):
        for c in range(4):
            draw_hunter_frame(hunt, hw, hh, c, r, ang, h_strides[c], h_reaches[c])
    write_png(actors_dir / "hunter_sheet.png", hw, hh, hunt)

    # Landmarks sheet: 6 cols x 3 rows of 48x48 = 288x144
    lw, lh = 288, 144
    land = make_img(lw, lh)
    for st in range(4):
        draw_terminal(land, lw, lh, st, st)
    for st in range(5):
        draw_relay(land, lw, lh, st, st)
    draw_exit(land, lw, lh, 0, False)
    draw_exit(land, lw, lh, 1, True)
    write_png(land_dir / "landmarks_sheet.png", lw, lh, land)

    print("Wrote survivor_sheet.png, hunter_sheet.png, landmarks_sheet.png")


if __name__ == "__main__":
    main()
