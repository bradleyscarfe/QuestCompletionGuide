"""Draws the compass, the radar and the waypoint marker as 32-bit TGA files: white and grey, tinted in game.
Usage: python3 tools/media/make_icons.py <repo-dir>   (needs Pillow)"""
import math
import os
import struct
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = os.path.join(ROOT, "Media")
SIZE, SS = 256, 4
N = SIZE * SS  # drawn this large, on a grid from -100 to 100 with the middle at 0, 0 and y down


def s(v):
    return (v + 100) * N / 200


class Pen:
    """A picture of how light each spot is, and one of how solid."""

    def __init__(self):
        self.light, self.alpha = Image.new("L", (N, N), 255), Image.new("L", (N, N), 0)
        self.a, self.l = ImageDraw.Draw(self.alpha), ImageDraw.Draw(self.light)

    def dot(self, x, y, r, alpha=255, light=None):
        box = [s(x - r), s(y - r), s(x + r), s(y + r)]
        self.a.ellipse(box, fill=alpha)
        if light is not None:
            self.l.ellipse(box, fill=light)

    def ring(self, r, width, alpha=255):
        self.a.ellipse([s(-r - width / 2), s(-r - width / 2), s(r + width / 2), s(r + width / 2)], outline=alpha, width=round(width * N / 200))

    def poly(self, points, alpha=255, light=None):
        points = [(s(x), s(y)) for x, y in points]
        self.a.polygon(points, fill=alpha)
        if light is not None:
            self.l.polygon(points, fill=light)

    def ray(self, degrees, r1, r2, width, alpha=255):
        """A straight mark from the middle outwards, clockwise from the top."""
        x, y = math.sin(math.radians(degrees)), -math.cos(math.radians(degrees))
        w = width / 2
        self.poly([(x * r1 - y * w, y * r1 + x * w), (x * r2 - y * w, y * r2 + x * w), (x * r2 + y * w, y * r2 - x * w), (x * r1 + y * w, y * r1 - x * w)], alpha)

    def save(self, name, size=SIZE):
        light, alpha = (i.resize((size, size), Image.BOX) for i in (self.light, self.alpha))
        px = bytearray()
        for y in range(size - 1, -1, -1):  # TGA rows go bottom-up
            for x in range(size):
                v = light.getpixel((x, y))
                px += bytes((v, v, v, alpha.getpixel((x, y))))
        with open(os.path.join(OUT, name + ".tga"), "wb") as f:
            f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 8) + px)


os.makedirs(OUT, exist_ok=True)

# The rim round both, with the mark for straight ahead at its top. It never turns.
rim = Pen()
rim.dot(0, 0, 97)
rim.dot(0, 0, 90, 0)
rim.ring(87, 1.2, 120)
rim.l.ellipse([s(-97), s(-97), s(97), s(97)], fill=175)
rim.l.ellipse([s(-95), s(-95), s(95), s(95)], fill=255)
rim.l.ellipse([s(-91.6), s(-91.6), s(91.6), s(91.6)], fill=150)
rim.l.ellipse([s(-89), s(-89), s(89), s(89)], fill=255)
rim.poly([(-7, -91), (7, -91), (0, -79)], light=255)
rim.save("CompassRim")

# The compass card, which turns so that its N is north.
card = Pen()
for d in range(0, 360, 15):
    if d % 90:
        card.ray(d, 74 if d % 45 else 68, 82, 1.8 if d % 45 else 2.6, 130 if d % 45 else 210)
font = ImageFont.truetype(os.path.join(ROOT, "Widgets/Media/Fonts/FiraSans-SemiBold.ttf"), round(25 * N / 200))
for d, letter in ((0, "N"), (90, "E"), (180, "S"), (270, "W")):
    one = Image.new("L", (N, N), 0)
    ImageDraw.Draw(one).text((N / 2, s(-68)), letter, font=font, fill=255 if letter == "N" else 165, anchor="mm")
    card.alpha = ImageChops.lighter(card.alpha, one.rotate(-d, Image.BICUBIC))
    card.a = ImageDraw.Draw(card.alpha)
card.save("CompassCard")

# The needle: a light half that points the way and a dark one behind it.
needle = Pen()
for sign, light in ((1, 95), (-1, 255)):
    side = [(9.5 * math.sin(math.pi * t / 40) ** 0.8, sign * 55 * t / 40) for t in range(0, 41)]
    needle.poly(side + [(-x, y) for x, y in reversed(side)], light=light)
half = [(9.5 * math.sin(math.pi * t / 40) ** 0.8, -55 * t / 40) for t in range(0, 41)]
needle.poly(half + [(0, -55), (0, 0)], light=205)  # the side away from the light
needle.dot(0, 0, 11, 255, 215)
needle.dot(0, 0, 7.5, 255, 60)
needle.dot(0, 0, 4, 255, 255)
needle.save("CompassNeedle")

# The radar: circles round you, and the light that goes round.
rings = Pen()
for r in (21, 43, 65):
    rings.ring(r, 1.7, 130)
for d in (0, 90, 180, 270):
    rings.ray(d, 0, 87, 1.2, 80)
for d in range(0, 360, 15):
    if d % 90:
        rings.ray(d, 78 if d % 45 else 74, 84, 1.8 if d % 45 else 2.6, 130 if d % 45 else 210)
rings.dot(0, 0, 4)
rings.save("RadarRings")

sweep = Pen()
WIDE = 100  # degrees, behind its leading edge at the top
for i in range(WIDE * 2):
    a1 = -90 - (i + 1) / 2
    sweep.a.pieslice([s(-87), s(-87), s(87), s(87)], a1, a1 + 0.8, fill=round(150 * (1 - i / WIDE / 2) ** 1.7))
sweep.ray(0, 0, 87, 2.4)
sweep.save("RadarSweep")

# The waypoint on the world map: a ring with a dot.
marker = Pen()
marker.dot(0, 0, 88)
marker.dot(0, 0, 60, 0)
marker.dot(0, 0, 28)
marker.save("Waypoint", 32)
print("wrote", OUT)
