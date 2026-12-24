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
import subprocess
import sys

LUA = """UI/Config Anim/Anim Widgets/Widget Widgets/Style Widgets/Container Widgets/Card Widgets/EmptyState
Widgets/Button Widgets/CheckBox Widgets/TextButton Widgets/Tab Widgets/IconButton Widgets/SecureCover Widgets/EditBox
Widgets/SearchBox Widgets/Heading Widgets/ScrollBar Widgets/Row Widgets/List Widgets/Menu Widgets/Dropdown
Widgets/Toolbar Widgets/Footer Widgets/ActionRow Widgets/FormRow Widgets/NavItem Widgets/Window""".split()  # in the order they load
MEDIA = """Check.tga Chevron.tga Close.tga Disc.tga Glow.tga Gold.tga Icons.tga Pencil.tga White.tga
Fonts/Alegreya-Medium.ttf Fonts/Alegreya-Bold.ttf Fonts/Alegreya-OFL.txt Fonts/SourceSans3-Regular.ttf
Fonts/SourceSans3-Medium.ttf Fonts/SourceSans3-SemiBold.ttf Fonts/SourceSans3-OFL.txt""".split()  # not the logo: ours is in Media/ (tools/media/make_logo.py); not Corners.tga: we are square
NAMESPACE = "local _, QM = ..."

# What we have otherwise than Quartermaster, by widget: what is in its file once it has this too ("": it never will),
# then (its text, ours). Its text may be a pair: from the first up to the second.
OURS = {
    # everything square (Brad, 2026-12-24): the widgets ask for a radius and round corners as they do there, and get
    # plain pieces. Its gold lines are made square by tools/media/square_gold.py when the picture is copied.
    "Widgets/Style": ("", [
        (("\tCorners      quarter", "\tGold         the thin"), ""),
        (("A round fill or outline is", "\tlocal fill = "), """In this addon everything is square: whatever radius or round corners a widget asks for, a fill is one plain piece and an
outline four lines (OURS in tools/sync_widgets.py). What it asks for is left in, so the widgets are the same in both:

"""),
        (("-- Round fills and outlines. Pieces", "local POINTS = "), """-- Fills and outlines. Pieces: 1 2 3 / 4 5 6 / 7 8 9, left to right, top to bottom: a fill is 5, an outline 2, 4, 6 and 8.
---------------------------------------------------------------------------------------------------------------------

local SCALE = 3 -- pixels to a unit in the pictures
"""),
        (("-- One corner (index 1, 3, 7 or 9)", "-- A round fill over a whole frame"), """-- Which corners of a fill are round: none here.
function Widget.SetRoundCorners() end

-- A filled shape. Not asked for here: a radius, and which corners have it.
function Widget.CreateRound(owner, layer, sublevel)
	return { whole = true, pieces = { [5] = NewPiece(owner, layer, sublevel) } }
end

-- Puts a fill over `region` (a frame or texture), `inset` in on every side (negative: outside it), and remembers the
-- region for gradients.
function Widget.PlaceSlices(slices, region, inset)
	inset = inset or 0
	local piece = slices.pieces[5]
	slices.region = region
	piece:ClearAllPoints()
	piece:SetPoint("TOPLEFT", region, "TOPLEFT", inset, -inset)
	piece:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -inset, inset)
	return slices
end

"""),
        (("-- shimmers into dots at small UI scales)", "\tfor _, index in ipairs({ 2, 4, 6, 8 }) do"), """-- shimmers into dots at small UI scales). A radius is not looked at here.
-- outset (optional) puts it that far outside the region.
function Widget.CreateOutline(owner, layer, sublevel, region, _, outset)
	local w, out = Widget.OUTLINE, outset or 0
	local p = {}
"""),
        (("\tlocal along = size - out", "local function Mix("), """\tp[2]:SetPoint("TOPLEFT", region, "TOPLEFT", -out, out)
	p[2]:SetPoint("TOPRIGHT", region, "TOPRIGHT", out, out)
	p[2]:SetHeight(w)
	p[8]:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", -out, -out)
	p[8]:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", out, -out)
	p[8]:SetHeight(w)
	local down = w - out -- the sides run between the top and bottom lines
	p[4]:SetPoint("TOPLEFT", region, "TOPLEFT", -out, -down)
	p[4]:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", -out, down)
	p[4]:SetWidth(w)
	p[6]:SetPoint("TOPRIGHT", region, "TOPRIGHT", out, -down)
	p[6]:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", out, down)
	p[6]:SetWidth(w)
	return { region = region, pieces = p }
end

"""),
    ]),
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
        if isinstance(theirs, tuple):
            at = text.find(theirs[0])
            to = text.find(theirs[1], at + 1)
            assert text.count(theirs[0]) == 1 and to > 0, name + ": changed in Quartermaster, look at OURS again: " + theirs[0]
            theirs = text[at:to]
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
    if name == "Gold.tga":
        subprocess.run([sys.executable, "tools/media/square_gold.py", "Widgets/Media/" + name], check=True)

toc = open("TheQuestOne.toc", encoding="utf-8").read()
toc = re.sub(r"(?m)^Widgets\\.*\n", "", toc)
toc = toc.replace("UI.lua\n", "UI.lua\n" + "\n".join(loads) + "\n", 1)
open("TheQuestOne.toc", "w", encoding="utf-8", newline="\n").write(toc)
print("copied", len(only or LUA), "widget files and", 0 if only else len(MEDIA), "media files")
