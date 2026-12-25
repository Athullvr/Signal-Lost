#!/usr/bin/env python3
"""Generate original 256x256 application icon for SIGNAL LOST using Python stdlib."""
import math
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets/ui/app_icon.png"
SIZE = 256


def clamp(v):
    return max(0, min(255, int(v)))


def blend(bg, fg, a):
    return (
        bg[0] * (1 - a) + fg[0] * a,
        bg[1] * (1 - a) + fg[1] * a,
        bg[2] * (1 - a) + fg[2] * a,
    )


def build_icon():
    bg = (9, 12, 13)       # Industrial.INK #090c0d
    panel = (16, 21, 23)   # Industrial.SLATE #101517
    edge = (54, 70, 77)    # Industrial.EDGE #36464d
    amber = (216, 157, 71) # Industrial.AMBER #d89d47
    green = (111, 162, 140)# Industrial.GREEN #6fa28c
    crimson = (223, 83, 105)# Hunter crimson #df5369
    ivory = (230, 232, 225)

    cx = cy = SIZE / 2.0
    raw = bytearray()
    for y in range(SIZE):
        raw.append(0)
        for x in range(SIZE):
            dx, dy = x - cx, y - cy
            r = math.hypot(dx, dy)
            ang = math.atan2(dy, dx)

            # Rounded dark industrial badge
            ax, ay = abs(dx), abs(dy)
            corner = max(ax - 92, 0) ** 2 + max(ay - 92, 0) ** 2
            inside_card = ax <= 116 and ay <= 116 and (ax <= 92 or ay <= 92 or corner <= 24 * 24)
            border = inside_card and (ax > 111 or ay > 111 or (ax > 92 and ay > 92 and corner > 19 * 19))

            col = bg if not inside_card else panel
            if border:
                col = edge

            # Subtle grid ticks
            if inside_card and (x % 32 == 0 or y % 32 == 0):
                col = blend(col, edge, 0.25)

            # Concentric signal rings (broken wave on top-right)
            gap = -0.75 < ang < -0.15
            for ring_r, w, c, alpha in [
                (82, 3.0, amber, 0.85),
                (58, 2.5, amber, 0.65),
                (34, 2.5, green, 0.90),
            ]:
                if abs(r - ring_r) <= w and not (ring_r == 82 and gap):
                    col = blend(col, c, alpha)

            # Diagonal scan beam & hunter/signal blips
            if r <= 82 and -0.85 < ang < -0.05:
                sweep_a = 0.28 * (1.0 - r / 90.0)
                col = blend(col, amber, sweep_a)

            # Center beacon core
            if r <= 12:
                col = blend(col, green, 0.95)
            if r <= 5:
                col = ivory

            # Broken arc gap blip (signal lost pulse)
            bx, by = cx + 52, cy - 42
            bd = math.hypot(x - bx, y - by)
            if bd <= 11:
                col = blend(col, crimson, 0.45)
            if bd <= 5.5:
                col = crimson

            a = 255 if inside_card else 0
            raw.extend((clamp(col[0]), clamp(col[1]), clamp(col[2]), a))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(png)
    print(f"Wrote {OUT} ({len(png)} bytes)")


if __name__ == "__main__":
    build_icon()
