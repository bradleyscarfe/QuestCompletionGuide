"""Draws the guide window's action icons as one 32-bit TGA sheet (white, tinted in game), and the addon's badge.
8 x 4 cells of 32 pixels; Guide.lua's ICONS table gives each icon's cell.
Usage: python3 tools/media/make_guide_icons.py <repo-dir>   (needs Pillow)"""
import math
import os
import struct
import sys

from PIL import Image, ImageDraw

OUT = os.path.join(sys.argv[1] if len(sys.argv) > 1 else ".", "Media")
CELL, SS, COLS, ROWS = 32, 8, 8, 4
N = CELL * SS  # icons are drawn on a 100 x 100 grid, scaled to this


class Pen:
    def __init__(self):
        self.img = Image.new("L", (N, N), 0)
        self.d = ImageDraw.Draw(self.img)

    @staticmethod
    def s(v):
        return v * N / 100

    def pts(self, points):
        return [(self.s(x), self.s(y)) for x, y in points]

    def poly(self, points, fill=255):
        self.d.polygon(self.pts(points), fill=fill)

    def box(self, x1, y1, x2, y2, r=0, fill=255):
        self.d.rounded_rectangle([self.s(x1), self.s(y1), self.s(x2), self.s(y2)], self.s(r), fill=fill)

    def dot(self, x, y, r, fill=255):
        self.d.ellipse([self.s(x - r), self.s(y - r), self.s(x + r), self.s(y + r)], fill=fill)

    def line(self, points, w, fill=255):
        self.d.line(self.pts(points), fill=fill, width=int(self.s(w)), joint="curve")
        for x, y in (points[0], points[-1]):
            self.dot(x, y, w / 2, fill)

    def arc(self, x, y, r, a1, a2, w, fill=255):
        n = 40
        self.line([(x + r * math.cos(math.radians(a1 + (a2 - a1) * i / n)),
                    y + r * math.sin(math.radians(a1 + (a2 - a1) * i / n))) for i in range(n + 1)], w, fill)


def talk(p):
    p.box(8, 16, 92, 70, 14)
    p.poly([(26, 62), (26, 92), (54, 66)])
    for x in (30, 50, 70):
        p.dot(x, 43, 6.5, 0)


def accept(p):
    p.poly([(37, 8), (63, 8), (57, 64), (43, 64)])
    p.dot(50, 82, 10.5)


def turnin(p):
    p.arc(50, 32, 19, 185, 395, 14)
    p.line([(65.5, 43), (52, 54), (50, 64)], 14)
    p.dot(50, 85, 9.5)


def kill(p):
    for m in (lambda x: x, lambda x: 100 - x):
        p.poly([(m(10), 8), (m(24), 10), (m(72), 60), (m(62), 70), (m(12), 22)])
        p.line([(m(54), 80), (m(82), 52)], 8)
        p.line([(m(72), 70), (m(88), 88)], 11)


def loot(p):
    p.poly([(32, 8), (68, 8), (60, 26), (40, 26)])
    p.box(34, 28, 66, 37, 4)
    p.poly([(38, 40), (62, 40), (84, 68), (16, 68)])
    p.d.ellipse([p.s(12), p.s(46), p.s(88), p.s(94)], fill=255)


def use(p):
    for i in range(8):
        a = math.radians(i * 45)
        p.line([(50 + 26 * math.cos(a), 50 + 26 * math.sin(a)), (50 + 37 * math.cos(a), 50 + 37 * math.sin(a))], 15)
    p.dot(50, 50, 31)
    p.dot(50, 50, 13, 0)


def explore(p):
    p.dot(42, 42, 33)
    p.dot(42, 42, 21, 0)
    p.line([(67, 67), (87, 87)], 15)


def fly(p):
    p.poly([(6, 48), (94, 10), (66, 90), (46, 60)])
    p.line([(47, 59), (88, 16)], 6, 0)
    p.poly([(34, 62), (44, 68), (34, 88)])


def boat(p):
    p.poly([(46, 8), (46, 58), (12, 58)])
    p.poly([(54, 18), (54, 58), (82, 58)])
    p.poly([(6, 66), (94, 66), (78, 90), (22, 90)])


def zeppelin(p):
    p.d.ellipse([p.s(6), p.s(14), p.s(88), p.s(62)], fill=255)
    p.poly([(76, 38), (96, 16), (96, 60)])
    p.box(32, 70, 62, 86, 5)
    p.line([(36, 58), (38, 72)], 4)
    p.line([(58, 58), (56, 72)], 4)


def tram(p):
    p.box(18, 10, 82, 74, 12)
    p.box(28, 22, 72, 46, 4, 0)
    p.dot(34, 60, 6, 0)
    p.dot(66, 60, 6, 0)
    p.line([(32, 78), (22, 92)], 8)
    p.line([(68, 78), (78, 92)], 8)


def goto(p):
    p.dot(50, 37, 29)
    p.poly([(24.5, 51), (75.5, 51), (50, 95)])
    p.dot(50, 37, 11, 0)


def buy(p):
    p.dot(50, 50, 41)
    p.dot(50, 50, 32, 0)
    p.dot(50, 50, 25)
    p.box(46, 36, 54, 64, 3, 0)


def destroy(p):
    p.box(14, 18, 86, 29, 4)
    p.box(38, 8, 62, 22, 4)
    p.poly([(21, 35), (79, 35), (73, 93), (27, 93)])
    for x in (40, 50, 60):
        p.line([(x, 45), (x, 82)], 4.5, 0)


def tick(p):
    p.line([(14, 54), (39, 79), (87, 22)], 15)


def cross(p):
    p.line([(20, 20), (80, 80)], 13)
    p.line([(80, 20), (20, 80)], 13)


def replan(p):
    p.arc(50, 52, 32, -20, 270, 11)
    p.poly([(48, 2), (48, 38), (74, 20)])


def skip(p):
    p.poly([(18, 14), (18, 86), (70, 50)])
    p.box(70, 14, 83, 86, 3)


def place(p):  # a flag on a peak
    p.poly([(4, 92), (44, 40), (62, 63), (70, 54), (96, 92)])
    p.line([(44, 44), (44, 8)], 7)
    p.poly([(44, 5), (80, 17), (44, 30)])


def rare(p):  # a horned skull
    for m in (lambda x: x, lambda x: 100 - x):
        p.poly([(m(30), 34), (m(14), 26), (m(8), 4), (m(24), 14), (m(42), 20)])
    p.dot(50, 46, 31)
    p.box(33, 62, 67, 94, 6)
    for x in (38, 62):
        p.dot(x, 49, 9, 0)
    p.poly([(50, 58), (56, 69), (44, 69)], 0)
    for x in (44, 56):
        p.box(x - 2, 80, x + 2, 95, 0, 0)


def route(p):  # a way to a flag
    p.dot(22, 82, 12)
    p.dot(22, 82, 5, 0)
    p.line([(34, 82), (62, 82), (70, 76), (70, 66), (62, 60), (40, 60)], 7)
    p.line([(40, 60), (32, 54), (32, 46), (40, 40), (54, 40)], 7)
    p.line([(62, 46), (62, 8)], 7)
    p.poly([(62, 5), (94, 17), (62, 30)])


def complete(p):  # a list, all of it ticked
    for y in (22, 50, 78):
        p.line([(8, y), (17, y + 9), (32, y - 9)], 7)
        p.box(43, y - 4.5, 94, y + 4.5, 4.5)


def dungeon(p):  # a gate with its grating
    p.dot(50, 48, 42)
    p.box(8, 48, 92, 94)
    p.dot(50, 50, 30, 0)
    p.box(20, 50, 80, 100, 0, 0)
    for x in (35, 50, 65):
        p.box(x - 3, 22, x + 3, 88, 3)
    for y in (46, 68):
        p.box(20, y - 3, 80, y + 3)


def level(p):  # upwards
    for y in (12, 42):
        p.line([(18, y + 36), (50, y + 4), (82, y + 36)], 13)


ICONS = [talk, accept, turnin, kill, loot, use, explore, fly,
         boat, zeppelin, tram, goto, buy, destroy, tick, cross,
         replan, skip, place, rare, route, complete, dungeon, level]

sheet = Image.new("L", (CELL * COLS, CELL * ROWS), 0)
for i, draw in enumerate(ICONS):
    pen = Pen()
    draw(pen)
    # A one-pixel empty edge keeps neighbours from bleeding in.
    small = pen.img.resize((CELL - 2, CELL - 2), Image.BOX)
    sheet.paste(small, (i % COLS * CELL + 1, i // COLS * CELL + 1))

w, h = sheet.size
alpha = sheet.tobytes()
px = bytearray()
for row in range(h - 1, -1, -1):  # TGA rows go bottom-up
    for a in alpha[row * w:(row + 1) * w]:
        px += bytes((255, 255, 255, a))  # BGRA
os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT, "GuideIcons.tga"), "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8) + px)
print("wrote", os.path.join(OUT, "GuideIcons.tga"))

# The badge: the mark of a quest to take, in tan inside a ring, 64 pixels (drawn at 24 in a title bar).
N = 512  # the grid the pen draws on
ring, mark = Pen(), Pen()
ring.dot(50, 50, 47)
ring.dot(50, 50, 38, 0)
mark.poly([(43.5, 24), (56.5, 24), (53.5, 57), (46.5, 57)])
mark.dot(50, 69.5, 6.2)
badge = Image.new("RGBA", (64, 64), (0xD6, 0xB3, 0x80, 0))
for pen, colour in ((ring, (0xE4, 0xE8, 0xED)), (mark, (0xD6, 0xB3, 0x80))):
    badge.alpha_composite(Image.merge("RGBA", [Image.new("L", (64, 64), c) for c in colour] + [pen.img.resize((64, 64), Image.BOX)]))
px = bytearray()
for y in range(63, -1, -1):
    for x in range(64):
        r, g, b, a = badge.getpixel((x, y))
        px += bytes((b, g, r, a))
badge_path = os.path.join(OUT, "..", "Widgets", "Media", "Badge.tga")
with open(badge_path, "wb") as f:
    f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, 64, 64, 32, 8) + px)
print("wrote", badge_path)
