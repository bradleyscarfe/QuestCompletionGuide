"""Draws the silver dragon around the outside of a rare's tan border as a 32-bit TGA file, in its own colors.
Usage: python3 tools/media/make_dragon.py <repo-dir>   (needs Pillow)"""
import math
import os
import struct
import sys

from PIL import Image, ImageChops, ImageDraw

OUT = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "Media")
# Everything below is in the game's pixels, with the middle of the portrait at 0, 0 and y down. The picture is ACROSS
# wide (DRAGON in Compass.lua) and the tan border's outside edge is at RING, half of PORTRAIT there.
ACROSS, RING = 56, 16
SIZE, SS = 256, 8
N = SIZE * SS  # drawn this large
LINE_WIDTH = 0.8  # the dark line around the dragon, also between it and the border
HOLE = RING + LINE_WIDTH
SILVER_TOP, SILVER_LOW, LINE = (240, 244, 250), (184, 193, 210), (8, 15, 33)


def grid(points):
    return [((x / ACROSS + 0.5) * N, (y / ACROSS + 0.5) * N) for x, y in points]


def polar(degrees, r):
    """Clockwise from the top."""
    a = math.radians(degrees)
    return r * math.sin(a), -r * math.cos(a)


def shape(*polygons, grow=0):
    img = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(img)
    w = grow * N / ACROSS
    for p in map(grid, polygons):
        d.polygon(p, fill=255)
        if grow:
            d.line(p + p[:1], fill=255, width=round(2 * w))
            for x, y in p:
                d.ellipse((x - w, y - w, x + w, y + w), fill=255)
    return img


def disc(r):
    img = Image.new("L", (N, N), 0)
    ImageDraw.Draw(img).ellipse([v for p in grid([(-r, -r), (r, r)]) for v in p], fill=255)
    return img


def head(points, at=(-14.3, -15.7), turn=-24, size=0.235):
    """Points of the head, which looks left with its neck at 0, 0, where it is on the ring."""
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    return [(at[0] + size * (x * c - y * s), at[1] + size * (x * s + y * c)) for x, y in points]


# The body goes from the neck, top left, clockwise round the border to the tip of the tail.
START, END = -40, 268
THICK, THIN = 3.8, 0.5


def outer(a):
    t = (a - START) / (END - START)
    return HOLE + THIN + (THICK - THIN) * (1 - t) ** 0.6


steps = [START + (END - START) * i / 200 for i in range(201)]
body = [polar(a, outer(a)) for a in steps] + [polar(a, HOLE - 1) for a in reversed(steps)]
spikes = []
for i in range(11):
    a = -4 + i * 21
    r, tall = outer(a), 2.6 * (1 - i / 14)
    spikes.append([polar(a - 6, r - 0.5), polar(a + 8, r + tall), polar(a + 7, r - 0.5)])
tail = [polar(END - 7, HOLE), polar(END - 5, HOLE + 3), polar(END + 15, HOLE + 2), polar(END - 5, HOLE - 1)]

skull = head([(16, -14), (2, -17), (-12, -13), (-22, -7), (-37, -5), (-43, 1), (-41, 7), (-26, 8), (-38, 13), (-35, 18), (-18, 18), (-4, 20), (10, 22), (20, 12)])
horns = [head([(4, -15), (13, -26), (31, -30), (22, -20), (15, -11)]), head([(10, -8), (24, -14), (38, -14), (27, -5), (14, 2)])]
eye = head([(-17, -4), (-6, -7), (-8, -1)])
mouth = head([(-41, 7), (-26, 8), (-14, 6), (-26, 11), (-38, 13)])

everything = [body, *spikes, tail, skull, *horns]
solid = ImageChops.subtract(shape(*everything), disc(HOLE))
around = ImageChops.subtract(shape(*everything, grow=LINE_WIDTH), disc(RING))

box = solid.getbbox()  # the silver goes from its top to its bottom
silver = Image.new("RGB", (1, N))
for y in range(N):
    t = min(1, max(0, (y - box[1]) / (box[3] - box[1])))
    silver.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(SILVER_TOP, SILVER_LOW)))
img = Image.new("RGB", (N, N), LINE)
img.paste(silver.resize((N, N)), (0, 0), solid)
img.paste(LINE, (0, 0), ImageChops.multiply(shape(eye, mouth), solid))
rgb = img.resize((SIZE, SIZE), Image.BOX)
alpha = ImageChops.lighter(solid, around).resize((SIZE, SIZE), Image.BOX)

px = bytearray()
for y in range(SIZE - 1, -1, -1):  # TGA rows go bottom-up
    for x in range(SIZE):
        r, g, b = rgb.getpixel((x, y))
        px += bytes((b, g, r, alpha.getpixel((x, y))))
with open(os.path.join(OUT, "RareDragon.tga"), "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8) + px)
