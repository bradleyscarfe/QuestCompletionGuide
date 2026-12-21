"""Draws the addon's own arrow and waypoint marker as 32-bit TGA files (white, tinted in game).
Usage: python3 tools/media/make_icons.py <repo-dir>"""
import math
import os
import struct
import sys

OUT = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "Media")
SS = 4  # supersampling per axis


def write_tga(path, size, alpha_fn):
    px = bytearray()
    for row in range(size - 1, -1, -1):  # TGA rows go bottom-up
        for col in range(size):
            hits = 0
            for sy in range(SS):
                for sx in range(SS):
                    x = (col + (sx + 0.5) / SS) / size
                    y = (row + (sy + 0.5) / SS) / size
                    hits += alpha_fn(x, y)
            a = int(255 * hits / (SS * SS))
            px += bytes((255, 255, 255, a))  # BGRA
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 8)
    with open(path, "wb") as f:
        f.write(header + px)


def inside(poly, x, y):
    c = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            c = not c
    return c


# Arrow pointing up: a broad head with a notched tail. y = 0 is the top.
ARROW = [(0.5, 0.06), (0.88, 0.80), (0.5, 0.62), (0.12, 0.80)]


def arrow(x, y):
    return 1 if inside(ARROW, x, y) else 0


def marker(x, y):
    # A ring with a dot: the waypoint.
    d = math.hypot(x - 0.5, y - 0.5)
    return 1 if (0.30 <= d <= 0.44) or d <= 0.14 else 0


os.makedirs(OUT, exist_ok=True)
write_tga(os.path.join(OUT, "Arrow.tga"), 64, arrow)
write_tga(os.path.join(OUT, "Waypoint.tga"), 32, marker)
print("wrote", OUT)
