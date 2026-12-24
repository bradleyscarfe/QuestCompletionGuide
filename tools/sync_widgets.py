"""Brings Quartermaster's widgets and look into this addon, as our own copy under Widgets/.

The two addons stay apart: this one never reads Quartermaster in game, works without it, and only
changes when this is run. Nothing in Widgets/ is edited by hand; what is ours is in UI.lua (what the
widgets need from their addon), Media/, and OURS below: changes made to the copy each time.

Usage, from the repo's root: python3 tools/sync_widgets.py <Quartermaster's folder> [widget ...]
With names (CheckBox) only those widgets are copied, and the rest stays as it is.
Its folder is called TheItemOne in the game since 2026-12-23: the name comes from the .toc in it."""
import glob
import os
import re
import shutil
import sys

LUA = """UI/Config Anim/Anim Widgets/Widget Widgets/Style Widgets/Container Widgets/Card Widgets/EmptyState
Widgets/Button Widgets/CheckBox Widgets/TextButton Widgets/Tab Widgets/IconButton Widgets/SecureCover Widgets/EditBox
Widgets/SearchBox Widgets/Heading Widgets/ScrollBar Widgets/Row Widgets/List Widgets/Menu Widgets/Dropdown
Widgets/Toolbar Widgets/Footer Widgets/ActionRow Widgets/FormRow Widgets/NavItem Widgets/Window""".split()  # in the order they load
MEDIA = """Check.tga Chevron.tga Close.tga Corners.tga Disc.tga Glow.tga Gold.tga Icons.tga Pencil.tga White.tga
Fonts/Alegreya-Medium.ttf Fonts/Alegreya-Bold.ttf Fonts/Alegreya-OFL.txt Fonts/SourceSans3-Regular.ttf
Fonts/SourceSans3-Medium.ttf Fonts/SourceSans3-SemiBold.ttf Fonts/SourceSans3-OFL.txt""".split()  # not the logo: ours is in Media/ (tools/media/make_logo.py)
NAMESPACE = "local _, QM = ..."

# What we have otherwise than Quartermaster, by widget: what is in its file once it has this too, then (its text, ours).
OURS = {
    "Widgets/Window": ("CLOSE_ICON = 18", [
        # the title bar's icons 4 apart instead of 12, tabs as they were
        ("""region:SetPoint("RIGHT", previous, "LEFT", -Widget.GAP, 0)""",
         """region:SetPoint("RIGHT", previous, "LEFT", -(gap or Widget.GAP), 0)"""),
        ("local function Place(region)", "local function Place(region, gap)"),
        ("Place(self.rightButtons[i])", "Place(self.rightButtons[i], Widget.SPACE.s4)"),
        # the X as big as the icons beside it: its picture has a wide margin
        ("""Widget.CLOSE, function() window:Hide() end)
			:SetIconSize(12)""", """Widget.CLOSE, function() window:Hide() end)
			:SetIconSize(18)"""),
    ]),
}

src, only = sys.argv[1], sys.argv[2:]
tocs = glob.glob(os.path.join(src, "*.toc"))
assert tocs, src + ": no .toc, so not an addon's folder"
THEIRS = os.path.splitext(os.path.basename(tocs[0]))[0].split("_")[0]  # its fonts and pictures go by this name
os.makedirs("Widgets/Media/Fonts", exist_ok=True)
loads = []
for name in LUA:
    out = "Widgets/" + os.path.basename(name) + ".lua"
    loads.append(out.replace("/", "\\"))
    if only and os.path.basename(name) not in only:
        continue
    text = open(os.path.join(src, name + ".lua"), encoding="utf-8").read().replace("\r\n", "\n")
    assert text.count(NAMESPACE) == 1, name + ": it gets its addon's table another way now"
    done, changes = OURS.get(name, ("", []))
    for theirs, ours in [] if done and done in text else changes:
        assert text.count(theirs) == 1, name + ": changed in Quartermaster, look at OURS again: " + theirs
        text = text.replace(theirs, ours)
    text = text.replace(NAMESPACE, "local QM = select(2, ...).UI")
    text = text.replace(THEIRS + "Font", "TheQuestOneFont")
    text = text.replace("AddOns\\\\" + THEIRS + "\\\\Media", "AddOns\\\\TheQuestOne\\\\Widgets\\\\Media")
    code = re.sub(r"--\[\[.*?\]\]|--[^\n]*", "", text, flags=re.S)
    assert THEIRS not in code and "Quartermaster" not in code, name + ": still names " + THEIRS
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- A copy of Quartermaster's " + name + ".lua, made by tools/sync_widgets.py: change it there.\n" + text)
for name in [] if only else MEDIA:
    shutil.copyfile(os.path.join(src, "Media", name), "Widgets/Media/" + name)

toc = open("TheQuestOne.toc", encoding="utf-8").read()
toc = re.sub(r"(?m)^Widgets\\.*\n", "", toc)
toc = toc.replace("UI.lua\n", "UI.lua\n" + "\n".join(loads) + "\n", 1)
open("TheQuestOne.toc", "w", encoding="utf-8", newline="\n").write(toc)
print("copied", len(only or LUA), "widget files and", 0 if only else len(MEDIA), "media files")
