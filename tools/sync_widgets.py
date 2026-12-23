"""Brings Quartermaster's widgets and look into this addon, as our own copy under Widgets/.

The two addons stay apart: this one never reads Quartermaster in game, works without it, and only
changes when this is run. Nothing in Widgets/ is edited by hand; what is ours is in UI.lua (what the
widgets need from their addon) and Media/.

Usage, from the repo's root: python3 tools/sync_widgets.py <Quartermaster's folder>"""
import os
import re
import shutil
import sys

LUA = """UI/Config Anim/Anim Widgets/Widget Widgets/Style Widgets/Container Widgets/Card Widgets/EmptyState
Widgets/Button Widgets/TextButton Widgets/Tab Widgets/IconButton Widgets/SecureCover Widgets/EditBox
Widgets/SearchBox Widgets/Heading Widgets/ScrollBar Widgets/Row Widgets/List Widgets/Menu Widgets/Dropdown
Widgets/Toolbar Widgets/Footer Widgets/ActionRow Widgets/Window""".split()  # in the order they load
MEDIA = """Check.tga Chevron.tga Close.tga Disc.tga FrameR3.tga FrameWindow.tga Glow.tga Icons.tga Pencil.tga
White.tga Fonts/FiraSans-Regular.ttf Fonts/FiraSans-Medium.ttf Fonts/FiraSans-SemiBold.ttf
Fonts/FiraSans-OFL.txt""".split()  # not the logo: Widgets/Media/Badge.tga is ours (tools/media/make_guide_icons.py)
NAMESPACE = "local _, QM = ..."

src = sys.argv[1]
os.makedirs("Widgets/Media/Fonts", exist_ok=True)
loads = []
for name in LUA:
    text = open(os.path.join(src, name + ".lua"), encoding="utf-8").read().replace("\r\n", "\n")
    assert text.count(NAMESPACE) == 1, name + ": it gets its addon's table another way now"
    text = text.replace(NAMESPACE, "local QM = select(2, ...).UI")
    text = text.replace("QuartermasterFont", "QuestCompletionGuideFont")
    text = text.replace("AddOns\\\\Quartermaster\\\\Media", "AddOns\\\\QuestCompletionGuide\\\\Widgets\\\\Media")
    code = re.sub(r"--\[\[.*?\]\]|--[^\n]*", "", text, flags=re.S)
    assert "Quartermaster" not in code, name + ": still names Quartermaster"
    out = "Widgets/" + os.path.basename(name) + ".lua"
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- A copy of Quartermaster's " + name + ".lua, made by tools/sync_widgets.py: change it there.\n" + text)
    loads.append(out.replace("/", "\\"))
for name in MEDIA:
    shutil.copyfile(os.path.join(src, "Media", name), "Widgets/Media/" + name)

toc = open("QuestCompletionGuide.toc", encoding="utf-8").read()
toc = re.sub(r"(?m)^Widgets\\.*\n", "", toc)
toc = toc.replace("UI.lua\n", "UI.lua\n" + "\n".join(loads) + "\n", 1)
open("QuestCompletionGuide.toc", "w", encoding="utf-8", newline="\n").write(toc)
print("copied", len(LUA), "widget files and", len(MEDIA), "media files")
