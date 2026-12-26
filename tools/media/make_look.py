"""Draws the widgets' pictures as 32-bit TGA files, white and tinted in game: Widgets/Media.
- Icons.tga and IconsLight.tga: every icon, for the dark and the light colours (light on dark looks thicker, so those are
  thinned a little). Cells of 64, 8 to a row, each icon 60 square in the middle: 3 pixels to a unit at 20. The big ones,
  shown at 40, take four cells each. Which icons, and in what order, is read from Widgets/Widget.lua (ICON_NAMES and
  LARGE_NAMES); where each comes from is SOURCES below.
- Corners.tga: the top left corner of a round shape, filled and as a 1 px outline, for every radius, 3 pixels to a unit.
- Disc.tga, a filled circle, and White.tga.
The icons are Google's Material Symbols (Sharp, outlined; icons/MaterialSymbolsSharp-icons.woff2 has only the ones the
design uses) and a few of our own (icons/*.svg).
Usage: python3 tools/media/make_look.py <repo-dir>   (needs Pillow, fonttools with brotli, and rsvg-convert)"""
import io
import os
import re
import struct
import subprocess
import sys

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from PIL import Image, ImageDraw

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
ICONS = os.path.join(ROOT, "tools", "media", "icons")
OUT = os.path.join(ROOT, "Widgets", "Media")

# Our name -> the symbol's character, or the name of an SVG.
SOURCES = {
    "general": 0xE8B8, "close": 0xE5CD, "plus": 0xE145, "skip": 0xE044, "replan": 0xE627, "search": 0xEF7A,
    "columns": 0xE265, "check": 0xE668, "up": 0xE316, "down": 0xE313, "left": 0xE5CB, "right": 0xE5CC,
    "list": 0xE896, "route": 0xEACD, "types": 0xF05B, "automation": 0xEA0B, "explore": 0xE87A, "map": 0xE55B,
    "level": 0xEACF, "dungeon": "portcullis", "talk": 0xE625, "accept": 0xF22F, "turnin": 0xEB8B, "kill": 0xF889,
    "loot": 0xF3EE, "use": 0xEBB9, "flag": 0xF5E2, "fly": 0xE539, "boat": 0xE502, "zeppelin": "zeppelin", "tram": 0xE570,
    "goto": 0xF1DB, "buy": 0xF041, "destroy": 0xE92E, "rare": 0xF89A,
}
CELL, EDGE = 64, 2  # a cell of the icon sheets, and what stays clear round an icon


def names(block):
    lua = open(os.path.join(ROOT, "Widgets", "Widget.lua"), encoding="utf-8").read()
    return re.search(r"local %s = \[\[(.*?)\]\]" % block, lua, re.S).group(1).split()


def save(name, image):
    """image: how solid each spot is. It is white."""
    solid, white = image.transpose(Image.FLIP_TOP_BOTTOM), Image.new("L", image.size, 255)  # TGA rows go bottom-up
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, *image.size, 32, 8) + Image.merge("RGBA", (white, white, white, solid)).tobytes())


def render(svg, size):
    png = subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size)], input=svg.encode(), stdout=subprocess.PIPE, check=True).stdout
    return Image.open(io.BytesIO(png)).convert("RGBA").getchannel("A")


def symbols(grade, optical):
    font = TTFont(os.path.join(ICONS, "MaterialSymbolsSharp-icons.woff2"))
    return instancer.instantiateVariableFont(font, {"FILL": 0, "GRAD": grade, "opsz": optical, "wght": 400})


def icon(font, name, size):
    source = SOURCES[name]
    if isinstance(source, str):
        svg = open(os.path.join(ICONS, source + ".svg"), encoding="utf-8").read()
        return render(svg.replace('stroke-width="1.6"', 'stroke-width="1.7"') if size > 60 else svg, size)
    glyphs = font.getGlyphSet()
    pen = SVGPathPen(glyphs)
    glyphs[font.getBestCmap()[source]].draw(pen)
    return render('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960"><path transform="scale(1 -1)" d="%s"/></svg>' % pen.getCommands(), size)


small, large = names("ICON_NAMES"), names("LARGE_NAMES")
ROWS = -(-len(small) // 8)
assert ROWS + 2 * -(-len(large) // 4) <= 8, "the icons need a bigger sheet: here and ICONS_SIZE in Widget.lua"
for picture, grade in (("Icons", -25), ("IconsLight", 0)):
    sheet = Image.new("L", (8 * CELL, 8 * CELL), 0)
    font = symbols(grade, 20)
    for i, name in enumerate(small):
        sheet.paste(icon(font, name, CELL - 2 * EDGE), (i % 8 * CELL + EDGE, i // 8 * CELL + EDGE))
    font = symbols(grade, 40)
    for i, name in enumerate(large):  # from the bottom up, so that new small ones have room
        sheet.paste(icon(font, name, 2 * CELL - 4 * EDGE), (i % 4 * 2 * CELL + 2 * EDGE, (6 - i // 4 * 2) * CELL + 2 * EDGE))
    save(picture, sheet)

# The corners: a cell of 64 for each radius, filled ones above, outlines under them. The shape runs on past the corner, so
# its cut edges stay sharp.
RADII, SCALE, SS = (2, 3, 4, 6, 8, 14, 16), 3, 8
corners = Image.new("L", (8 * CELL, 2 * CELL), 0)
for i, radius in enumerate(RADII):
    for row, line in enumerate((0, 1)):
        big = Image.new("L", (CELL * SS, CELL * SS), 0)
        draw, at, r = ImageDraw.Draw(big), EDGE * SS, radius * SCALE * SS
        far = 3 * CELL * SS
        draw.rounded_rectangle([at, at, far, far], r, fill=255)
        if line:
            w = line * SCALE * SS
            draw.rounded_rectangle([at + w, at + w, far, far], r - w, fill=0)
        corners.paste(big.resize((CELL, CELL), Image.BOX), (i * CELL, row * CELL))
save("Corners", corners)

disc = Image.new("L", (128 * SS, 128 * SS), 0)
ImageDraw.Draw(disc).ellipse([SS, SS, 127 * SS - 1, 127 * SS - 1], fill=255)
save("Disc", disc.resize((128, 128), Image.BOX))
save("White", Image.new("L", (8, 8), 255))

print("wrote", len(small), "icons,", len(large), "big ones and", len(RADII), "corners")
