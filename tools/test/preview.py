"""Draws the guide window to a picture without the game (needs Pillow, lua5.1 and Playwright for node).
Usage, from the repo's root: python3 tools/test/preview.py <zone key, e.g. m1429> <out.png> [scenario.lua]"""
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageFont

FONT = "/usr/share/fonts/opentype/inter/Inter-Medium.otf"
key, out = sys.argv[1], os.path.abspath(sys.argv[2])
tmp = tempfile.mkdtemp()
font = ImageFont.truetype(FONT, 100)
with open(tmp + "/widths.lua", "w") as f:
    f.write("return {" + ",".join("[%s]=%.3f" % ('"\\%d"' % c, font.getlength(chr(c)) / 100) for c in range(32, 127)) + "}")
Image.open("Media/GuideIcons.tga").save(tmp + "/icons.png")
Image.open("Media/Arrow.tga").save(tmp + "/arrow.png")
shutil.copy(FONT, tmp + "/font")
subprocess.run(["lua5.1", "tools/test/preview.lua", tmp + "/widths.lua", key, tmp + "/page.html"] + sys.argv[3:4], check=True)
js = """const { chromium } = require('playwright');
(async () => { const b = await chromium.launch({ args: ['--allow-file-access-from-files'] });
const p = await b.newPage({ viewport: { width: 380, height: 460 }, deviceScaleFactor: 2 });
await p.goto('file://%s/page.html'); await p.waitForTimeout(300); await p.screenshot({ path: '%s' }); await b.close(); })();""" % (tmp, out)
subprocess.run(["node", "-e", js], check=True)
