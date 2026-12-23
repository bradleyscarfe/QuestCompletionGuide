"""Draws the icons as 32-bit TGA files (white, tinted in game) from the SVGs in tools/media/icons.
- Icons.tga: every icon, 8 to a row in cells of 64, each 48 square in the middle of its cell. The order is NAMES,
  the same as ICON_NAMES in Widgets/Widget.lua: a new icon goes at the end of both.
- Check, Close, Chevron, Pencil: one icon each, as big in its picture as the size it is shown at needs.
- GuideIcons.tga: the guide's icons, 8 x 4 cells of 32; Guide.lua's ICONS table gives each icon's cell.
- Badge.tga: the addon's mark in its own colours, for the title bar and the addon list.
Usage: python3 tools/media/make_icon_sheets.py <repo-dir> [folder ...]   (needs Pillow and rsvg-convert)
The first two go to Widgets/Media, and to each other folder named (an addon with the same widgets: its Media)."""
import io
import os
import re
import struct
import subprocess
import sys

from PIL import Image

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
SVG = os.path.join(ROOT, "tools", "media", "icons")
OUT, WIDGETS = os.path.join(ROOT, "Media"), os.path.join(ROOT, "Widgets", "Media")

# The names the addons use, 8 to a row; "name=file" where the SVG is called something else.
NAMES = """general=settings restock crafting auctioning=auction disenchant vendor bags bag
bagBar=bag-bar sort swap up=chevron-up down=chevron-down left=chevron-left right=chevron-right unlearn=ban
list grid category search columns more refresh close
check pencil mail gather itemOne=item-one questOne=quest-one talk accept
turnin=turn-in kill loot use explore fly boat zeppelin
tram goto=go-to buy destroy replan skip place rare
route complete dungeon level compass radar character group
guild helmet shield sword heal bow potion food
scroll book gem key lock unlock bank gold
repair mining herb cooking skull crown pet mount
cooldown history favourite achievement meter map target alert
info warning plus minus filter show hide import
export copy move undo""".split()
GUIDE = """talk accept turn-in kill loot use explore fly boat zeppelin tram go-to buy destroy check close
replan skip place rare route complete dungeon level""".split()


def alpha(name, size, box=(0, 0, 24, 24), layer=None):
    """How solid each spot of an icon is. box: the part of its 24 x 24 grid that fills the picture."""
    svg = open(os.path.join(SVG, name + ".svg"), encoding="utf-8").read()
    svg = svg.replace('viewBox="0 0 24 24" width="24" height="24"', 'viewBox="%s %s %s %s"' % (box[0], box[1], box[2] - box[0], box[3] - box[1]))
    if layer:  # only that part of the icon
        svg = re.sub(r'<g id="%s-(?!%s")[^"]*">.*?</g>' % (name, layer), "", svg, flags=re.S)
    png = subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size)], input=svg.encode(), stdout=subprocess.PIPE, check=True).stdout
    return Image.open(io.BytesIO(png)).convert("RGBA").getchannel("A")


def save(folder, name, image):
    """image: how solid each spot is (then it is white), or a picture in colour."""
    if image.mode == "L":
        white = Image.new("L", image.size, 255)
        image = Image.merge("RGBA", (white, white, white, image))
    r, g, b, a = image.transpose(Image.FLIP_TOP_BOTTOM).split()  # TGA rows go bottom-up, as BGRA
    with open(os.path.join(folder, name + ".tga"), "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, *image.size, 32, 8) + Image.merge("RGBA", (b, g, r, a)).tobytes())


def one(name, size, wide):
    """An icon by itself, `wide` pixels across in a picture `size` square."""
    left, top, right, bottom = alpha(name, 960).point(lambda v: 255 * (v > 127)).getbbox()
    x, y, half = (left + right) / 80, (top + bottom) / 80, (right - left) / 80 * size / wide
    return alpha(name, size, (x - half, y - half, x + half, y + half))


files = [name.split("=")[-1] for name in NAMES]
assert sorted(files) == sorted(f[:-4] for f in os.listdir(SVG)), "NAMES and the SVGs differ"
sheet = Image.new("L", (512, 1024), 0)
for i, name in enumerate(files):
    sheet.paste(alpha(name, 48), (i % 8 * 64 + 8, i // 8 * 64 + 8))
for folder in [WIDGETS] + sys.argv[2:]:
    save(folder, "Icons", sheet)
    save(folder, "Check", one("check", 64, 50))
    save(folder, "Close", one("close", 64, 34))
    save(folder, "Chevron", one("chevron-down", 32, 22))
    save(folder, "Pencil", one("pencil", 64, 42))

guide = Image.new("L", (256, 128), 0)
for i, name in enumerate(GUIDE):  # a pixel left empty round each keeps its neighbours out
    guide.paste(alpha(name, 30, (1, 1, 23, 23)), (i % 8 * 32 + 1, i // 8 * 32 + 1))
save(OUT, "GuideIcons", guide)

badge = Image.new("RGBA", (64, 64), (0xD6, 0xB3, 0x80, 0))
for layer, colour in (("ring", (0xE4, 0xE8, 0xED)), ("mark", (0xD6, 0xB3, 0x80))):
    solid = alpha("quest-one", 64, (1.4, 1.4, 22.6, 22.6), layer)
    badge.alpha_composite(Image.merge("RGBA", [Image.new("L", (64, 64), c) for c in colour] + [solid]))
save(WIDGETS, "Badge", badge)
print("wrote", len(files), "icons,", len(GUIDE), "guide icons and the badge")
