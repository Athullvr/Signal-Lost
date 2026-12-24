"""Reference encoding and reachability checks for synthetic integer grids."""
from collections import deque
import hashlib
import struct


def canonical(seed, theme, rows, spawns, objectives, holding, extraction):
    width, height = len(rows[0]), len(rows)
    if any(len(row) != width or set(row) - {"#", "."} for row in rows):
        raise ValueError("expected rectangular floor/wall grid")
    tiles = bytes(cell == "." for row in rows for cell in row)
    groups = (spawns, objectives, holding, [extraction])
    placements = bytearray()
    for group in groups:
        placements.extend(struct.pack("<H", len(group)))
        for x, y in sorted(group, key=lambda p: (p[1], p[0])):
            if not (0 <= x < width and 0 <= y < height and rows[y][x] == "."):
                raise ValueError("placement must be on floor")
            placements.extend(struct.pack("<HH", x, y))
    if len(set(spawns)) != len(spawns):
        raise ValueError("spawn cells must be distinct")
    return b"SLMAP" + struct.pack("<BIBHH", 1, seed, theme, width, height) + tiles + placements


def digest(*args):
    return hashlib.sha256(canonical(*args)).hexdigest()


def reachable(rows, start):
    def floor(cell):
        x, y = cell
        return 0 <= y < len(rows) and 0 <= x < len(rows[y]) and rows[y][x] == "."

    if not floor(start):
        return set()
    seen = {start}
    queue = deque([start])
    while queue:
        x, y = queue.popleft()
        for cell in ((x, y - 1), (x + 1, y), (x, y + 1), (x - 1, y)):
            if cell not in seen and floor(cell):
                seen.add(cell)
                queue.append(cell)
    return seen


def safe_layout(rows, active, required, occupied=()):
    for x, y in (*active, *occupied):
        if not (0 <= y < len(rows) and 0 <= x < len(rows[y]) and rows[y][x] == "."):
            return False
    targets = set(required)
    return all(targets <= reachable(rows, cell) for cell in active)
