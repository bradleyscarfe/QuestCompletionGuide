"""Draws the picture behind this addon's windows: a quest map, a compass and a scroll on the plank floor that
Quartermaster's window pictures stand on. The floor is what those pictures have in common.

Usage, from the repo's root: python3 tools/media/make_window_art.py <Quartermaster's folder>  (needs Pillow and numpy)"""
import glob
import math
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw

OUT = "Widgets/Media/ArtQuests.tga"
W, H, UP = 512, 384, 4  # drawn at 4 times the size it shows at; the file is 1024 by 512
arts = [Image.open(p).convert("RGBA") for p in sorted(glob.glob(os.path.join(sys.argv[1], "Media", "Art*.tga")))]
TAN = tuple(int(v) for v in np.median(np.concatenate([np.asarray(a)[np.asarray(a)[..., 3] > 90][:, :3] for a in arts]), axis=0))
floor = np.median(np.stack([np.asarray(a)[..., 3] for a in arts]), axis=0).astype(np.uint8)
ink = Image.fromarray(floor, "L").resize((W * UP, H * UP), Image.BILINEAR)
pen = ImageDraw.Draw(ink)
STRONG, SOFT, FAINT = 150, 105, 60  # how much each kind of line shows


def line(points, alpha=STRONG, width=1.1, over=0):
    """A line through the points; `over` runs its ends on a little, as a hand-drawn edge does."""
    p = [tuple(q) for q in points]
    if over:
        for a, b in ((0, 1), (-1, -2)):
            d = math.dist(p[a], p[b]) or 1
            p[a] = tuple(p[a][i] + (p[a][i] - p[b][i]) * over / d for i in (0, 1))
    pen.line([(x * UP, y * UP) for x, y in p], fill=alpha, width=round(width * UP), joint="curve")


def clear(points):
    pen.polygon([(x * UP, y * UP) for x, y in points], fill=0)


def oval(cx, cy, rx, ry, a=0, b=360, turn=0.0):
    c, s = math.cos(turn), math.sin(turn)
    out = []
    for i in range(61):
        t = math.radians(a + (b - a) * i / 60)
        x, y = rx * math.cos(t), ry * math.sin(t)
        out.append((cx + x * c - y * s, cy + x * s + y * c))
    return out


def curve(points, steps=10):
    """A smooth line through the points (Catmull-Rom)."""
    p = [points[0], *points, points[-1]]
    out = []
    for i in range(1, len(p) - 2):
        for k in range(steps):
            t = k / steps
            out.append(tuple(0.5 * (2 * p[i][j] + (p[i + 1][j] - p[i - 1][j]) * t
                                    + (2 * p[i - 1][j] - 5 * p[i][j] + 4 * p[i + 1][j] - p[i + 2][j]) * t * t
                                    + (3 * p[i][j] - p[i - 1][j] - 3 * p[i + 1][j] + p[i + 2][j]) * t ** 3) for j in (0, 1)))
    return out + [points[-1]]


def dashes(points, on=5, off=4, **kw):
    run, walked, drawing = [points[0]], 0, True
    for a, b in zip(points, points[1:]):
        run.append(b)
        walked += math.dist(a, b)
        if walked >= (on if drawing else off):
            if drawing:
                line(run, **kw)
            run, walked, drawing = [b], 0, not drawing


def shadow(cx, cy, rx, ry):
    for i in range(int(ry * 2 / 3.4)):
        y = cy - ry + i * 3.4
        half = rx * math.sqrt(max(0, 1 - ((y - cy) / ry) ** 2))
        line([(cx - half + (i * 7) % 9, y + half * 0.02), (cx + half - (i * 5) % 11, y - half * 0.05)], FAINT, 0.8)


# The map lies on the floor: a point `u` along it and `v` down it, both 0 to 1.
O, U, V = (178, 92), (236, -52), (58, 116)


def at(u, v):
    return O[0] + u * U[0] + v * V[0], O[1] + u * U[1] + v * V[1]


def flat(points):
    return [at(u, v) for u, v in points]


shadow(215, 208, 66, 15)
clear(flat([(0, 0), (1, 0), (1, 1), (0, 1)]))
wave = [at(u / 20, 1 + 0.012 * math.sin(u * 1.3)) for u in range(21)]
line(flat([(0, 0), (1, 0)]), over=2)
line(wave)
line(flat([(0.045, 0.06), (0.955, 0.06), (0.955, 0.94), (0.045, 0.94), (0.045, 0.06)]), SOFT, 0.8)
for u in (1 / 3, 2 / 3):  # the folds
    dashes([at(u, v / 60) for v in range(61)], 3, 3, alpha=FAINT, width=0.8)
# its rolled sides
for u, way in ((0, -1), (1, 1)):
    r = 7
    top, end = at(u, -0.03), at(u, 1.03)
    side = (way * r * 2, -way * r * 0.45)
    clear([top, end, (end[0] + side[0], end[1] + side[1]), (top[0] + side[0], top[1] + side[1])])
    line([top, end])
    line([(top[0] + side[0], top[1] + side[1]), (end[0] + side[0], end[1] + side[1])])
    c = (end[0] + side[0] / 2, end[1] + side[1] / 2)
    clear(oval(*c, r, r * 0.62, turn=-0.22))
    line(oval(*c, r, r * 0.62, turn=-0.22))
    line(oval(*c, r * 0.5, r * 0.3, 0, 300, turn=-0.22), SOFT, 0.8)
    line(oval(top[0] + side[0] / 2, top[1] + side[1] / 2, r, r * 0.62, 180, 360, turn=-0.22))
# land and sea
coast = curve(flat([(0.10, 0.62), (0.17, 0.42), (0.13, 0.25), (0.27, 0.14), (0.42, 0.20), (0.55, 0.13), (0.73, 0.18), (0.87, 0.14),
                    (0.90, 0.36), (0.84, 0.52), (0.90, 0.72), (0.76, 0.86), (0.58, 0.80), (0.44, 0.88), (0.28, 0.80), (0.20, 0.84), (0.10, 0.62)]))
line(coast, SOFT, 1.0)
for u, v in ((0.30, 0.34), (0.36, 0.28), (0.41, 0.37), (0.64, 0.33), (0.70, 0.27)):  # mountains
    line(flat([(u - 0.035, v + 0.06), (u, v - 0.06), (u + 0.035, v + 0.06)]), SOFT, 0.9)
    line(flat([(u, v - 0.06), (u + 0.008, v + 0.02)]), FAINT, 0.8)
for u, v in ((0.30, 0.66), (0.345, 0.70), (0.33, 0.61), (0.80, 0.70)):  # trees
    x, y = at(u, v)
    line(oval(x, y - 4, 3.2, 3.6), SOFT, 0.8)
    line([(x, y - 0.4), (x, y + 2.4)], SOFT, 0.8)
line(curve(flat([(0.41, 0.42), (0.47, 0.55), (0.44, 0.68), (0.47, 0.87)])), FAINT, 0.9)  # a river
# the way round it, from the quest to where it ends
route = curve(flat([(0.22, 0.52), (0.30, 0.48), (0.40, 0.53), (0.52, 0.50), (0.58, 0.60), (0.68, 0.58), (0.75, 0.46)]), 14)
dashes(route, 4.5, 3.5, alpha=STRONG, width=1.4)
for a, b in (((0.725, 0.36), (0.785, 0.50)), ((0.785, 0.36), (0.725, 0.50))):
    line(flat([a, b]), STRONG, 1.7)
# the quest: a pin with its mark
x, y = at(0.22, 0.52)
head = oval(x, y - 27, 11, 11, 145, 395)
clear(head + [(x, y)])
line([(x, y), *head, (x, y)], STRONG, 1.2)
line([(x, y - 33), (x, y - 26)], STRONG, 2.4)
line([(x, y - 22.4), (x, y - 21.2)], STRONG, 2.4)

# the compass
cx, cy, rx, ry = 318, 234, 37, 21
shadow(cx - 16, cy + 9, 48, 17)
body = oval(cx, cy + 8, rx, ry, 0, 180, turn=-0.1) + oval(cx, cy, rx, ry, 180, 360, turn=-0.1)
clear(body)
line(oval(cx, cy + 8, rx, ry, 2, 178, turn=-0.1))
line(oval(cx, cy, rx, ry, turn=-0.1))
line(oval(cx, cy, rx * 0.86, ry * 0.84, turn=-0.1), SOFT, 0.8)
line([(cx - rx, cy + 4), (cx - rx, cy + 11)]); line([(cx + rx, cy - 3), (cx + rx, cy + 4)])
for k in range(16):
    t = math.radians(k * 22.5)
    a, b = (0.70 if k % 4 == 0 else 0.77), 0.84
    line([(cx + rx * a * math.cos(t), cy + ry * a * math.sin(t) - 0.1 * rx * a * math.cos(t)),
          (cx + rx * b * math.cos(t), cy + ry * b * math.sin(t) - 0.1 * rx * b * math.cos(t))], SOFT, 0.8)
tip, tail, left, right = (cx + 17, cy - 11), (cx - 17, cy + 10), (cx - 4, cy - 3), (cx + 4, cy + 3)
line([tip, left, tail, right, tip], STRONG, 1.0)
line([left, right], STRONG, 0.9)
for i in range(1, 6):
    line([(left[0] + (tip[0] - left[0]) * i / 6, left[1] + (tip[1] - left[1]) * i / 6),
          (right[0] + (tip[0] - right[0]) * i / 6, right[1] + (tip[1] - right[1]) * i / 6)], SOFT, 0.7)
line(oval(cx + rx + 5, cy - 6, 6, 5, turn=-0.1), STRONG, 1.0)

# a scroll, tied and sealed
A, B, r = (404, 238), (484, 220), 8.5
shadow(430, 247, 46, 9)
n = (0.22 * r, r)
clear([(A[0] - n[0], A[1] - n[1]), (B[0] - n[0], B[1] - n[1]), (B[0] + n[0], B[1] + n[1]), (A[0] + n[0], A[1] + n[1])])
clear(oval(*B, r * 0.55, r, turn=-0.22))
line([(A[0] - n[0], A[1] - n[1]), (B[0] - n[0], B[1] - n[1])])
line([(A[0] + n[0], A[1] + n[1]), (B[0] + n[0], B[1] + n[1])])
clear(oval(*A, r * 0.55, r, turn=-0.22))
line(oval(*A, r * 0.55, r, turn=-0.22))
line(oval(*A, r * 0.28, r * 0.55, 0, 300, turn=-0.22), SOFT, 0.8)
line(oval(*B, r * 0.55, r, -90, 90, turn=-0.22))
m = (A[0] * 0.48 + B[0] * 0.52, A[1] * 0.48 + B[1] * 0.52)
for d in (-3, 3):
    line(oval(m[0] + d, m[1] - d * 0.22, r * 0.5, r, -90, 90, turn=-0.22), SOFT, 0.9)
clear(oval(m[0] + 4, m[1] + 1, 5.4, 5.4))
line(oval(m[0] + 4, m[1] + 1, 5.4, 5.4))
line(oval(m[0] + 4, m[1] + 1, 3, 3), SOFT, 0.8)

alpha = np.asarray(ink.resize((1024, 512), Image.BOX))[::-1]
px = np.empty((512, 1024, 4), np.uint8)
px[..., :3] = TAN[::-1]
px[..., 3] = alpha
with open(OUT, "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, 1024, 512, 32, 8) + px.tobytes())
print("wrote", OUT, TAN)
