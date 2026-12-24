"""Draws The Quest One's logo: a quest log with its mark, a rolled map and a compass in front of a tan ring, in the
manner of The Item One's (bag, hammer and coins): the same ring, the same colours, faces with cut edges.

Writes the pictures the game reads, Media/Logo.tga (the addon list) and Media/Wordmark.tga (the settings window), and
docs/logo/*.png, the same ones large. The name is in Manrope Bold, as The Item One's is.

Usage, from the repo's root: python3 tools/media/make_logo.py <Manrope[wght].ttf>  (needs Pillow, and Playwright for node;
the font: https://github.com/google/fonts/tree/main/ofl/manrope)"""
import math
import os
import struct
import subprocess
import sys
import tempfile

from PIL import Image

C = 439  # the middle of the drawing: 878 square, the size The Item One's is drawn at
LIGHT = (-0.45, -0.89)  # where the light comes from
SKY = dict(top="#6A83C6", low="#4B62A6", light="#A9BCEF", dark="#26376F")
COVER = dict(top="#3A4E8A", low="#25356B", light="#7F97D4", dark="#4C62A6")
DEEP = dict(top="#2B3B76", low="#1E2C5F", light="#5D74B6", dark="#0F183F")
TAN = dict(top="#D9B682", low="#BC965E", light="#F3DBB2", dark="#7F6136")
PAGE = dict(top="#EAD9BC", low="#CDB48A", light="#FBF1DD", dark="#94794F")

OUTLINE = "#0D1426"  # round every thing: what is behind is parted from it

out, defs, seen = [], [], {}


def rgb(h):
    return [int(h[i:i + 2], 16) for i in (1, 3, 5)]


def mix(a, b, t):
    return "#%02X%02X%02X" % tuple(round(x + (y - x) * t) for x, y in zip(rgb(a), rgb(b)))


def fmt(points):
    return " ".join("%.1f,%.1f" % (x, y) for x, y in points)


def gradient(a, b, box):
    """A top to bottom gradient over the shape's own height."""
    key = (a, b, round(box[0]), round(box[1]))
    if key not in seen:
        seen[key] = "g%d" % len(seen)
        defs.append('<linearGradient id="%s" gradientUnits="userSpaceOnUse" x1="0" y1="%.0f" x2="0" y2="%.0f">'
                    '<stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
                    % (seen[key], box[0], box[1], a, b))
    return "url(#%s)" % seen[key]


def inset(points, by):
    """The polygon with every side moved in by `by` (points clockwise on the screen)."""
    n, sides = len(points), []
    for i in range(n):
        (x1, y1), (x2, y2) = points[i], points[(i + 1) % n]
        d = math.hypot(x2 - x1, y2 - y1)
        nx, ny = -(y2 - y1) / d, (x2 - x1) / d  # inwards
        w = by[i] if isinstance(by, (list, tuple)) else by
        sides.append(((x1 + nx * w, y1 + ny * w), (x2 - x1, y2 - y1), (nx, ny)))
    new = []
    for i in range(n):
        (px, py), (dx, dy), _ = sides[i - 1]
        (qx, qy), (ex, ey), _ = sides[i]
        cross = dx * ey - dy * ex
        t = ((qx - px) * ey - (qy - py) * ex) / cross
        new.append((px + dx * t, py + dy * t))
    return new, [s[2] for s in sides]


def shade(colours, normal):
    """The colour of an edge face that looks away from `normal` (which points inwards)."""
    lit = -(normal[0] * LIGHT[0] + normal[1] * LIGHT[1])
    return mix(colours["top"], colours["light"], lit * 0.9) if lit > 0 else mix(colours["low"], colours["dark"], -lit * 0.85)


def solid(points, colours, bevel=12, turn=0, about=None):
    """A flat face with cut edges."""
    if turn:
        points = spin(points, turn, about)
    face, normals = inset(points, bevel)
    ys = [p[1] for p in points]
    for i, normal in enumerate(normals):
        j = (i + 1) % len(points)
        colour = shade(colours, normal)
        out.append('<polygon points="%s" fill="%s" stroke="%s" stroke-width="0.8"/>'
                   % (fmt([points[i], points[j], face[j], face[i]]), colour, colour))
    out.append('<polygon points="%s" fill="%s"/>' % (fmt(face), gradient(colours["top"], colours["low"], (min(ys), max(ys)))))
    return points


def spin(points, degrees, about):
    a, (cx, cy) = math.radians(degrees), about
    return [(cx + (x - cx) * math.cos(a) - (y - cy) * math.sin(a), cy + (x - cx) * math.sin(a) + (y - cy) * math.cos(a))
            for x, y in points]


def cut(x1, y1, x2, y2, c):
    """A box with cut corners; c is one size or four (top left, top right, bottom right, bottom left)."""
    a, b, d, e = c if isinstance(c, (list, tuple)) else (c,) * 4
    pts = [(x1 + a, y1), (x2 - b, y1), (x2, y1 + b), (x2, y2 - d), (x2 - d, y2), (x1 + e, y2), (x1, y2 - e), (x1, y1 + a)]
    clean = []
    for p in pts:
        if not clean or math.dist(p, clean[-1]) > 0.01:
            clean.append(p)
    return clean if math.dist(clean[0], clean[-1]) > 0.01 else clean[:-1]


def circle(cx, cy, r, n=48, start=0.0):
    return [(cx + r * math.cos(math.radians(start + 360 * i / n)), cy + r * math.sin(math.radians(start + 360 * i / n))) for i in range(n)]


def dark(points, width, colour=OUTLINE):
    """The dark line round a thing, which parts it from what is behind."""
    out.append('<polygon points="%s" fill="%s" stroke="%s" stroke-width="%s" stroke-linejoin="round"/>' % (fmt(points), colour, colour, width))


def soft(points, blur, width=0):
    """A soft shadow; the drawing for Figma leaves it out."""
    out.append('<polygon class="soft" points="%s" fill="#070C22" stroke="#070C22" stroke-width="%s" stroke-linejoin="round" opacity="0.6" filter="url(#b%d)"/>'
               % (fmt(points), width, blur))
    if blur not in seen:
        seen[blur] = True
        defs.append('<filter id="b%d" x="-30%%" y="-30%%" width="160%%" height="160%%"><feGaussianBlur stdDeviation="%s"/></filter>' % (blur, blur / 2))


def poly(points, fill, extra=""):
    out.append('<polygon points="%s" fill="%s"%s/>' % (fmt(points), fill, extra))


# ---- the ring, with the soft light inside it: The Item One's
def ring():
    defs.append('<radialGradient id="glow" gradientUnits="userSpaceOnUse" cx="439" cy="330" r="380"><stop offset="0" stop-color="#2C3F75"/>'
                '<stop offset="0.55" stop-color="#1B284C"/><stop offset="1" stop-color="#0D1526"/></radialGradient>')
    defs.append('<linearGradient id="ring" x1="0.15" y1="0" x2="0.85" y2="1"><stop offset="0" stop-color="#DDBB88"/>'
                '<stop offset="1" stop-color="#AF8B57"/></linearGradient>')
    out.append('<circle cx="439" cy="439" r="350" fill="url(#glow)"/>')
    out.append('<circle cx="439" cy="439" r="341" fill="none" stroke="#8F7047" stroke-width="12"/>')
    out.append('<circle cx="439" cy="439" r="358" fill="none" stroke="url(#ring)" stroke-width="29"/>')


# ---- the rolled map, behind the log and out over the ring
MAP_AT, MAP_TURN = (596, 210), 33


def rolled_map():
    x, y = MAP_AT
    half, up, down = 62, -150, 200
    body = [(x - half, y + up), (x + half, y + up), (x + half, y + down), (x - half, y + down)]
    end = [(px, y + up + (py - y - up)) for px, py in [(x + half * math.cos(t), y + up + 21 * math.sin(t))
           for t in [math.radians(360 * i / 40) for i in range(40)]]]
    dark(spin(body, MAP_TURN, MAP_AT), 24)
    dark(spin(end, MAP_TURN, MAP_AT), 24)
    # its round side, in flat strips
    strips = [(-1, -0.72, "#7C95D6"), (-0.72, -0.30, "#A3B7EC"), (-0.30, 0.22, "#7890D2"), (0.22, 0.66, "#5A72B8"), (0.66, 1, "#3C5192")]
    for a, b, colour in strips:
        poly(spin([(x + half * a, y + up), (x + half * b, y + up), (x + half * b, y + down), (x + half * a, y + down)], MAP_TURN, MAP_AT),
             colour, ' stroke="%s" stroke-width="0.8"' % colour)
    # the end, with the roll in it
    poly(spin(end, MAP_TURN, MAP_AT), "#C3D1F6")
    curl = []
    for i in range(70):
        t = i / 69
        a = math.radians(-20 + 640 * t)
        r = 0.86 - 0.66 * t
        curl.append((x + half * r * math.cos(a), y + up + 21 * r * math.sin(a)))
    out.append('<polyline points="%s" fill="none" stroke="#33478A" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
               % fmt(spin(curl, MAP_TURN, MAP_AT)))
    # the tan band round it
    top, low = -74, -14
    poly(spin([(x - half - 9, y + top - 9), (x + half + 9, y + top - 9), (x + half + 9, y + low + 9), (x - half - 9, y + low + 9)], MAP_TURN, MAP_AT), "#1A2756")
    band = [(-1, -0.72, "#D2AD78"), (-0.72, -0.30, "#EFD4A6"), (-0.30, 0.22, "#D6B27C"), (0.22, 0.66, "#B8925B"), (0.66, 1, "#8C6C40")]
    for a, b, colour in band:
        poly(spin([(x + (half + 6) * a, y + top), (x + (half + 6) * b, y + top), (x + (half + 6) * b, y + low), (x + (half + 6) * a, y + low)],
                  MAP_TURN, MAP_AT), colour, ' stroke="%s" stroke-width="0.8"' % colour)
    for a, b, w in ((top, top + 7, 0.45), (low - 8, low, -0.45)):  # its cut edges
        poly(spin([(x - half - 6, y + a), (x + half + 6, y + a), (x + half + 6, y + b), (x - half - 6, y + b)], MAP_TURN, MAP_AT),
             "#FFF0D2" if w > 0 else "#6E5330", ' opacity="0.45"')


# ---- the quest log
def log():
    left, right, top, low = 158, 632, 222, 742
    outline = cut(left, top, right, low, (30, 40, 40, 30))
    dark(outline, 26)
    # the back cover and the pages, seen under the front cover
    solid(cut(left, top + 40, right, low, (10, 10, 34, 30)), DEEP, 10)
    pages = cut(left + 40, low - 74, right - 16, low - 20, (4, 4, 14, 4))
    solid(pages, PAGE, 5)
    for i in range(1, 4):
        y = low - 74 + 15 + i * 9.5
        out.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="#8B7048" stroke-width="3" opacity="0.6"/>' % (left + 46, y, right - 24, y))
    # the front cover
    cover = cut(left, top, right, low - 58, (30, 44, 44, 8))
    soft([(x, y + 14) for x, y in cover], 12)
    dark([(x, y + 5) for x, y in cover], 4, "#111A3C")
    solid(cover, COVER, 15)
    # the spine at its left, with its bands
    spine = cut(left, top, left + 84, low - 14, (30, 4, 4, 30))
    soft([(x + 9, y) for x, y in cut(left + 20, top + 22, left + 84, low - 74, 0)], 12)
    dark(cut(left + 20, top + 6, left + 84, low - 62, 0), 7, "#111A3C")
    solid(spine, DEEP, 13)
    for y in (top + 70, low - 150):
        dark(cut(left - 5, y, left + 88, y + 40, 6), 11, "#111A3C")
        solid(cut(left - 5, y, left + 88, y + 40, 6), SKY, 8)
    # the plate the mark stands on
    cx, cy = (left + 84 + right) / 2 + 2, (top + low - 58) / 2
    # the corners
    for sy in (-1,):
        x, y = right, top if sy < 0 else low - 58
        pts = [(x - 128, y), (x - 44, y), (x, y - sy * 44), (x, y - sy * 128), (x - 34, y - sy * 128 + sy * 34 * 0), (x - 128, y - sy * 34)]
        if sy > 0:
            pts = pts[::-1]
        soft([(px - 7, py + 9) for px, py in pts], 12)
        dark([(px - 2, py + 2) for px, py in pts], 5, "#111A3C")
        solid(pts, SKY, 11)
    return cx, cy


def mark(cx, cy):
    """The mark of a quest to take, in tan."""
    k = 1.0
    bar = [(cx - 40 * k, cy - 168), (cx + 40 * k, cy - 168), (cx + 58 * k, cy - 148), (cx + 32 * k, cy + 42), (cx + 17 * k, cy + 58),
           (cx - 17 * k, cy + 58), (cx - 32 * k, cy + 42), (cx - 58 * k, cy - 148)]
    dot = cut(cx - 43, cy + 84, cx + 43, cy + 170, 25)
    for shape in (bar, dot):
        soft([(x + 3, y + 10) for x, y in shape], 14, 34)
    for shape in (bar, dot):
        dark(shape, 9, "#101840")
        solid(shape, TAN, 15)


# ---- the compass, in tan like the coins
def compass(cx, cy, r):
    dark(circle(cx, cy + 7, r, 32), 30)
    n = 24
    low = circle(cx, cy + 16, r, n, 7.5)  # its side
    high = circle(cx, cy, r, n, 7.5)
    for i in range(n):
        j = (i + 1) % n
        a = math.radians(7.5 + (i + 0.5) * 360 / n)
        if math.sin(a) > -0.1:
            tone = mix("#A8824C", "#6B4F2B", 0.5 + 0.5 * math.cos(a))
            poly([high[i], high[j], low[j], low[i]], tone, ' stroke="%s" stroke-width="0.8"' % tone)
    inner = circle(cx, cy, r * 0.74, n, 7.5)
    for i in range(n):  # the rim, a face for each side
        j = (i + 1) % n
        a = math.radians(7.5 + (i + 0.5) * 360 / n)
        lit = math.cos(a) * LIGHT[0] + math.sin(a) * LIGHT[1]
        tone = mix("#D2AD78", "#F6E0B9", lit) if lit > 0 else mix("#D2AD78", "#94724A", -lit)
        poly([high[i], high[j], inner[j], inner[i]], tone, ' stroke="%s" stroke-width="0.8"' % tone)
    poly(circle(cx, cy, r * 0.75, 48), "#6B4F2B")
    poly(circle(cx, cy + 2, r * 0.69, 48), "#16224E")
    poly(circle(cx, cy + 5, r * 0.64, 48), "#22326C")
    for i in range(4):  # the four winds
        a = math.radians(i * 90)
        out.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#8FA5E0" stroke-width="8"/>'
                   % (cx + r * 0.50 * math.cos(a), cy + 3 + r * 0.50 * math.sin(a), cx + r * 0.62 * math.cos(a), cy + 3 + r * 0.62 * math.sin(a)))
    # the needle, to the top right
    at, turn = (cx, cy + 3), 38
    long, wide = r * 0.56, r * 0.2
    for pts, tone in (([(0, -long), (0, 0), (-wide, 0)], "#FBE9C8"), ([(0, -long), (wide, 0), (0, 0)], "#D0A86C"),
                      ([(0, long), (0, 0), (-wide, 0)], "#8FA5E0"), ([(0, long), (wide, 0), (0, 0)], "#5870B4")):
        poly(spin([(at[0] + x, at[1] + y) for x, y in pts], turn, at), tone, ' stroke="%s" stroke-width="0.8"' % tone)
    poly(circle(at[0], at[1], r * 0.075, 16), "#16224E")


def drawing(plain=False):
    """`plain`: without the shadows and the grain, all of it shapes, for Figma."""
    ring()
    rolled_map()
    mark(*log())
    compass(626, 660, 106)
    if plain:
        out[:] = [line for line in out if 'class="soft"' not in line]
        defs[:] = [line for line in defs if not line.startswith("<filter")]
    else:  # a little grain, as on leather and brass
        defs.append('<filter id="grain" x="0" y="0" width="878" height="878" filterUnits="userSpaceOnUse" color-interpolation-filters="sRGB">'
                    '<feTurbulence type="fractalNoise" baseFrequency="0.16 0.2" numOctaves="4" seed="4" result="n"/>'
                    '<feColorMatrix in="n" type="matrix" values="0.33 0.33 0.33 0 0 0.33 0.33 0.33 0 0 0.33 0.33 0.33 0 0 0 0 0 0 1" result="g"/>'
                    '<feComposite in="SourceGraphic" in2="g" operator="arithmetic" k1="0.2" k2="0.9" k3="0" k4="0" result="t"/>'
                    '<feComposite in="t" in2="SourceAlpha" operator="in"/></filter>')
        at = 3  # after the ring, which is plain
        out[at:] = ['<g filter="url(#grain)">'] + out[at:] + ["</g>"]
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 878 878" width="878" height="878"><defs>%s</defs>%s</svg>'
            % ("".join(defs), "".join(out)))


RENDER = """const { chromium } = require('playwright');
(async () => { const b = await chromium.launch({ args: ['--allow-file-access-from-files'] });
const p = await b.newPage({ viewport: { width: %d, height: %d } });
await p.goto('file://%s'); await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(200);
await p.screenshot({ path: '%s', omitBackground: true }); await b.close(); })();"""


def render(body, w, h, style=""):
    """A page of this size as a picture, clear where nothing is drawn."""
    with tempfile.TemporaryDirectory() as tmp:
        with open(tmp + "/page.html", "w", encoding="utf-8") as f:
            f.write("<style>body{margin:0}svg{position:absolute;overflow:visible}%s</style>%s" % (style, body))
        subprocess.run(["node", "-e", RENDER % (w, h, tmp + "/page.html", tmp + "/page.png")], check=True)
        return Image.open(tmp + "/page.png").convert("RGBA")


def write_tga(img, path):
    w, h = img.size
    px = img.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA")  # TGA rows go bottom-up
    with open(path, "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8) + px)
    print("wrote", path)


def placed(svg, x, y, size):
    """The drawing with its ring's square (64 of the 73.14 the whole of it takes) at this place and size."""
    k = size / 64
    return svg.replace("<svg ", '<svg style="left:%.3fpx;top:%.3fpx;width:%.3fpx;height:%.3fpx" ' % (x - 4.571 * k, y - 4 * k, 73.143 * k, 73.143 * k), 1)


def main(font):
    svg = drawing()
    up = 8  # drawn larger, then brought down to size
    write_tga(render(placed(svg, 0, 0, 64 * up), 64 * up, 64 * up).resize((64, 64), Image.LANCZOS), "Media/Logo.tga")
    # the logo over the name in a 256 square, where The Item One has them; Options.lua cuts out the part with something in it
    up = 4
    style = "@font-face{font-family:Manrope;src:url('file://%s');font-weight:200 800}" % os.path.abspath(font)
    name = ('<div style="position:absolute;left:0;top:%dpx;width:%dpx;text-align:center;white-space:nowrap;'
            'font:700 %.2fpx/%dpx Manrope;letter-spacing:-0.02em;color:#F7F3EE">The Quest One</div>' % (176 * up, 256 * up, 31.5 * up, 40 * up))
    word = render(placed(svg, (128 - 62) * up, (100 - 63) * up, 124 * up) + name, 256 * up, 256 * up, style)
    write_tga(word.resize((256, 256), Image.LANCZOS), "Media/Wordmark.tga")
    os.makedirs("docs/logo", exist_ok=True)
    render(placed(svg, 0, 0, 1024), 1024, 1024).save("docs/logo/logo.png")  # for CurseForge
    word.crop(word.getbbox()).save("docs/logo/logo-with-name.png")


if __name__ == "__main__":
    main(sys.argv[1])
