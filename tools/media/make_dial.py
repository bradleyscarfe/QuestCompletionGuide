"""Draws the compass and the radar as 32-bit TGA files in Media/, white and tinted in game: a picture for each colour, over
a plain disc. 256 across, for 120 in the game.
Usage: python3 tools/media/make_dial.py <repo-dir>   (needs Pillow and rsvg-convert, and fonttools for the letters)"""
import io
import math
import os
import struct
import subprocess
import sys

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont
from PIL import Image

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
SIZE, UP = 256, 4  # drawn larger, then brought down to size


def at(degrees, r):
    """A place so far from the middle, clockwise from the top."""
    a = math.radians(degrees)
    return math.sin(a) * r, -math.cos(a) * r


def line(points):
    return "M" + "L".join("%.2f %.2f" % p for p in points)


def write(name, body):
    svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-60 -60 120 120">%s</svg>' % body
    big = str(SIZE * UP)
    png = subprocess.run(["rsvg-convert", "-w", big, "-h", big], input=svg.encode(), stdout=subprocess.PIPE, check=True).stdout
    solid = Image.open(io.BytesIO(png)).convert("RGBA").getchannel("A").resize((SIZE, SIZE), Image.BOX)
    solid, white = solid.transpose(Image.FLIP_TOP_BOTTOM), Image.new("L", (SIZE, SIZE), 255)  # TGA rows go bottom-up
    with open(os.path.join(ROOT, "Media", name + ".tga"), "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8) + Image.merge("RGBA", (white, white, white, solid)).tobytes())


# Round both of them. It never turns.
write("CompassRing", '<circle r="57.9" fill="none" stroke="#fff" stroke-width="3"/>')

# What turns so that N is north: the marks, longer between two letters, and the letters.
marks = [line([at(d, 54), at(d, 48 if d % 45 == 0 else 51)]) for d in range(0, 360, 15) if d % 90]
write("CompassMarks", '<path d="%s" stroke="#fff" stroke-width="1"/>' % "".join(marks))

font = TTFont(os.path.join(os.getenv("THE_POD") or os.path.join(ROOT, "..", "the-pod"), "Media", "Fonts", "Roboto-Medium.ttf"))
glyphs, scale = font.getGlyphSet(), 12 / font["head"].unitsPerEm
letters = ""
for d, letter in ((0, "N"), (90, "E"), (180, "S"), (270, "W")):
    glyph = glyphs[font.getBestCmap()[ord(letter)]]
    pen, bounds = SVGPathPen(glyphs), BoundsPen(glyphs)
    glyph.draw(pen)
    glyph.draw(bounds)
    x1, y1, x2, y2 = bounds.bounds
    x, y = at(d, 46)
    letters += '<path transform="translate(%.2f %.2f) scale(%f %f) translate(%f %f)" d="%s"/>' % (
        x, y, scale, -scale, -(x1 + x2) / 2, -(y1 + y2) / 2, pen.getCommands())
write("CompassLetters", letters)

# The one hand, which points the way.
write("CompassHand", '<path d="M0 -34L-5.93 -1L5.93 -1Z"/><circle r="4"/>')

# The radar: circles round you, and the light that goes round.
write("RadarRings", '<g fill="none" stroke="#fff"><circle r="14"/><circle r="28"/><circle r="42"/><path d="M0 -56V56M-56 0H56"/></g>')
x, y = at(-50, 56)
write("RadarSweep", '<path d="M0 0L%.2f %.2fA56 56 0 0 1 0 -56Z"/>' % (x, y))
print("wrote the compass and the radar")
