"""Draws one of the addon's windows to a picture without the game (needs Pillow, lua5.1 and Playwright for node).
Usage, from the repo's root: python3 tools/test/preview.py <zone key, e.g. m1429> <out.png> [scenario.lua] [window]
window: the frame's global name, TheQuestOneGuide unless given; the options menu is ThePodOptions. THEME=light before it: the light
colours."""
import glob
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageFont

POD = os.getenv("THE_POD") or "../the-pod"  # the addon with the windows, the fonts and their pictures
key, out = sys.argv[1], os.path.abspath(sys.argv[2])
scenario = sys.argv[3] if len(sys.argv) > 3 else "tools/test/preview_scenario.lua"
window = sys.argv[4] if len(sys.argv) > 4 else "TheQuestOneGuide"
tmp = tempfile.mkdtemp()
with open(tmp + "/widths.lua", "w") as f:  # the width of each letter at size 1, by font
    f.write("return {")
    for path in sorted(glob.glob(POD + "/Media/Fonts/*.ttf")):
        name, font = os.path.basename(path), ImageFont.truetype(path, 100)
        shutil.copy(path, tmp)
        f.write('["%s"]={' % name + ",".join('["\\%d"]=%.3f' % (c, font.getlength(chr(c)) / 100) for c in range(32, 127)) + "},")
    f.write("}")
for path in glob.glob("Media/*.tga") + glob.glob(POD + "/Media/*.tga"):
    Image.open(path).save(tmp + "/" + os.path.basename(path)[:-4] + ".png")
size = subprocess.run(["lua5.1", "tools/test/preview.lua", tmp + "/widths.lua", key, tmp + "/page.html", scenario, window],
                      check=True, stdout=subprocess.PIPE, text=True).stdout.split("SIZE ")[-1].split()
js = """const { chromium } = require('playwright');
(async () => { const b = await chromium.launch({ args: ['--allow-file-access-from-files'] });
const p = await b.newPage({ viewport: { width: %s, height: %s }, deviceScaleFactor: 2 });
await p.goto('file://%s/page.html'); await p.waitForTimeout(300); await p.screenshot({ path: '%s' }); await b.close(); })();""" % (size[0], size[1], tmp, out)
subprocess.run(["node", "-e", js], check=True)
