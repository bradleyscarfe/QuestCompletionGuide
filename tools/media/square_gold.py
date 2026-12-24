"""Makes the gold lines of a window's corners and of a gold button's ends square, in our copy of The Item One's
Widgets/Media/Gold.tga: the same lines, as wide and as long, meeting in a corner instead of a curve. The diamonds and
the tick stay as they are. tools/sync_widgets.py does it whenever it copies the picture; doing it twice changes nothing.

Usage, from the repo's root: python3 tools/media/square_gold.py [Widgets/Media/Gold.tga]  (needs Pillow)"""
import sys

from PIL import Image


def cover(at, start, stop):
    """How much of the pixel from `at` to at + 1 lies between start and stop."""
    return max(0.0, min(at + 1, stop) - max(at, start))


def line(pixels, cell, outer, inner, alpha, keep):
    """Draws the line between two boxes (left, top, right, bottom; in pixels from the cell's corner), over what is there
    within the outer one. keep(x, y): the pixels that stay."""
    for y in range(int(outer[1]), int(outer[3]) + 1):
        for x in range(int(outer[0]), int(outer[2]) + 1):
            if keep(x, y):
                continue
            part = [cover(x, b[0], b[2]) * cover(y, b[1], b[3]) for b in (outer, inner)]
            pixels[cell[0] + x, cell[1] + y] = (255, 255, 255, round(alpha * (part[0] - part[1])))


def square(path):
    picture = Image.open(path).convert("RGBA")
    pixels = picture.load()
    # the cells as in GOLD (Widgets/Style.lua), 3 pixels to a unit
    for cell, fine in (((0, 0), True), ((100, 0), False)):  # corner, cornerPlain
        # 1.4 wide, its middle 4.5 in, 24 long; the diamonds past its ends are not reached
        line(pixels, cell, (11.4, 11.4, 72, 72), (15.6, 15.6, 72, 72), 255, lambda x, y: False)
        if fine:  # 0.8 wide, its middle 9 in, 17.5 long
            line(pixels, cell, (25.8, 25.8, 52.5, 52.5), (28.2, 28.2, 52.5, 52.5), 179, lambda x, y: False)
    # buttonEnd: 1 wide, 2.5 outside the button; the diamond in the middle stays
    line(pixels, (0, 112), (15, 3, 48, 105), (18, 6, 48, 102), 255, lambda x, y: 36 <= y < 72)
    picture.save(path)


if __name__ == "__main__":
    square(sys.argv[1] if len(sys.argv) > 1 else "Widgets/Media/Gold.tga")
