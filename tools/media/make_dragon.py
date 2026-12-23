"""Draws the silver dragon around a rare's portrait as a 32-bit TGA file, in its own colors.
Usage: python3 tools/media/make_dragon.py <repo-dir>   (needs Pillow)"""
import math
import os
import struct
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "Media")
SIZE, SS = 128, 8
N = SIZE * SS  # drawn this large, on a grid from -100 to 100 with the middle at 0, 0 and y down
HOLE = 58  # the portrait
SILVER_TOP, SILVER_LOW, SHADE, LINE = (240, 244, 250), (150, 161, 180), (104, 116, 139), (8, 15, 33)


def grid(points):
    return [((x + 100) * N / 200, (y + 100) * N / 200) for x, y in points]


def polar(degrees, r):
    """Clockwise from the top."""
    a = math.radians(degrees)
    return r * math.sin(a), -r * math.cos(a)


def shape(*polygons):
    img = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(img)
    for p in polygons:
        d.polygon(grid(p), fill=255)
    return img


def head(points, at=(-49, -60), turn=-14, size=0.93):
    """Points of the head, which looks left with its neck at 0, 0, where it is on the ring."""
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    return [(at[0] + size * (x * c - y * s), at[1] + size * (x * s + y * c)) for x, y in points]


# The body goes from the neck, top left, clockwise round the portrait to the tip of the tail.
START, END = -42, 262


def outer(a):
    t = (a - START) / (END - START)
    return HOLE + 1 + 17 * (1 - t) ** 0.55 + 1.5


steps = [START + (END - START) * i / 200 for i in range(201)]
body = [polar(a, outer(a)) for a in steps] + [polar(a, HOLE - 2) for a in reversed(steps)]
belly = [polar(a, HOLE + (outer(a) - HOLE) * 0.36) for a in steps] + [polar(a, HOLE - 2) for a in reversed(steps)]
spikes = []
for i in range(11):
    a = -8 + i * 21
    r, tall = outer(a), 13 * (1 - i / 14)
    spikes.append([polar(a - 6, r - 2), polar(a + 9, r + tall), polar(a + 7, r - 2)])
tail = [polar(END - 7, HOLE + 1), polar(END - 5, HOLE + 13), polar(END + 17, HOLE + 9), polar(END - 5, HOLE - 7)]

skull = head([(16, -14), (2, -17), (-12, -13), (-22, -7), (-37, -5), (-43, 1), (-41, 7), (-26, 8), (-38, 13), (-35, 18), (-18, 18), (-4, 20), (10, 22), (20, 12)])
horns = [head([(4, -15), (13, -26), (31, -30), (22, -20), (15, -11)]), head([(10, -8), (24, -14), (38, -14), (27, -5), (14, 2)])]
eye = head([(-17, -4), (-6, -7), (-8, -1)])
mouth = head([(-41, 7), (-26, 8), (-14, 6), (-26, 11), (-38, 13)])

solid = shape(body, *spikes, tail, skull, *horns)
hole = Image.new("L", (N, N), 255)
ImageDraw.Draw(hole).ellipse([v for p in grid([(-HOLE, -HOLE), (HOLE, HOLE)]) for v in p], fill=0)
solid = ImageChops.multiply(solid, ImageChops.lighter(hole, shape(skull)))
grow = round(4.2 * N / 200)
around = solid.filter(ImageFilter.GaussianBlur(grow / 2)).point(lambda v: min(255, max(0, (v - 12) * 12)))

silver = Image.new("RGB", (1, N))
for y in range(N):
    t = y / N
    silver.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(SILVER_TOP, SILVER_LOW)))
img = Image.new("RGB", (N, N), LINE)
img.paste(silver.resize((N, N)), (0, 0), solid)
dark = ImageChops.multiply(shape(belly), ImageChops.invert(shape(skull)))
img.paste(SHADE, (0, 0), ImageChops.multiply(dark, solid))
img.paste(LINE, (0, 0), shape(eye, mouth))
rgb = img.resize((SIZE, SIZE), Image.BOX)
alpha = ImageChops.lighter(solid, around).resize((SIZE, SIZE), Image.BOX)

px = bytearray()
for y in range(SIZE - 1, -1, -1):  # TGA rows go bottom-up
    for x in range(SIZE):
        r, g, b = rgb.getpixel((x, y))
        px += bytes((b, g, r, alpha.getpixel((x, y))))
with open(os.path.join(OUT, "RareDragon.tga"), "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8) + px)
