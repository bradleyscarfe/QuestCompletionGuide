-- A copy of Quartermaster's Widgets/Widget.lua, made by tools/sync_widgets.py: change it there.
--[[
Widget: the base of every Quartermaster widget, and the one Quartermaster look. Every window, list, button and menu in every Quartermaster module
is made here; no addon makes widgets of its own.

Each widget has its own file in this folder (Window.lua, ItemList.lua, ...) and registers itself here, so this one
table reaches all of them:

	local Widget = QM.Widget
	local window = Widget.Window:New(UIParent, { name = "QuartermasterBagsWindow", title = "Bags", ... })
	local search = Widget.SearchBox:New(window, width, height, onChange)

This file also holds the look itself: the sizes, the fonts, the colours (read from Config.style, Quartermaster/UI/Config.lua)
and the small drawing helpers every widget uses (a flat fill, lines, text). The v2 pieces (bronze frames, wells,
rounded fills, gradients, shadows, colour fades) are in Style.lua.

How a widget class works:
	- Widget.Register("Name", "ParentName") makes the class, built on another class or on Base, as Widget.Name.
	- Widget.Name:New(parent, ...) makes the frame (class.frameType, "Frame" unless set, or the class's own
	  MakeFrame), copies the class's functions onto it and calls frame:Init(...).
	- The frame IS the widget: window:Show(), search:GetText() and so on.
Game frames have a metatable of their own, so a widget's functions are copied onto the frame rather than inherited.
]]

local QM = select(2, ...).UI
local pairs, ipairs, next, type, tonumber, floor, getmetatable, setmetatable, rawget, format =
	pairs, ipairs, next, type, tonumber, math.floor, getmetatable, setmetatable, rawget, format

local Widget = {}
QM.Widget = Widget

---------------------------------------------------------------------------------------------------------------------
-- Images
---------------------------------------------------------------------------------------------------------------------

local MEDIA = "Interface\\AddOns\\TheQuestOne\\Widgets\\Media\\"
Widget.MEDIA = MEDIA
Widget.WHITE = MEDIA.."White" -- a plain white square: tinted, it is any flat colour
Widget.CLOSE = MEDIA.."Close"
Widget.CHEVRON = MEDIA.."Chevron"
Widget.CHECK = MEDIA.."Check"
Widget.PENCIL = MEDIA.."Pencil"
Widget.QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Media/Icons.tga: the icons in one white image, 8 to a row in cells of 64, each icon 48 square in the middle of its
-- cell. The icons are drawn on a 24 grid with 2 clear all round, and shown at 16 (menus 20).
-- Widget.SetIcon(texture, "swap") shows one; tint it with Widget.SetColor.
local ICONS = MEDIA.."Icons"
local ICON_NAMES = [[
	general restock crafting auctioning disenchant vendor bags bag
	bagBar sort swap up down left right unlearn
	list grid category search columns more refresh close
	check pencil mail gather itemOne questOne talk accept
	turnin kill loot use explore fly boat zeppelin
	tram goto buy destroy replan skip place rare
	route complete dungeon level compass radar character group
	guild helmet shield sword heal bow potion food
	scroll book gem key lock unlock bank gold
	repair mining herb cooking skull crown pet mount
	cooldown history favourite achievement meter map target alert
	info warning plus minus filter show hide import
	export copy move undo
]] -- in the order of their cells: a new icon goes at the end
local ICON_CELLS, iconCount = {}, 0
for name in ICON_NAMES:gmatch("%S+") do
	ICON_CELLS[name], iconCount = iconCount, iconCount + 1
end
local ICONS_WIDTH, ICONS_HEIGHT = 512, 1024 -- the sheet

function Widget.SetIcon(texture, name)
	local cell = ICON_CELLS[name]
	local left, top = (cell % 8) * 64 + 8, floor(cell / 8) * 64 + 8
	texture:SetTexture(ICONS)
	texture:SetTexCoord(left / ICONS_WIDTH, (left + 48) / ICONS_WIDTH, top / ICONS_HEIGHT, (top + 48) / ICONS_HEIGHT)
end

function Widget.HasIcon(name)
	return ICON_CELLS[name] ~= nil
end

---------------------------------------------------------------------------------------------------------------------
-- Sizes, in interface units, all from the Figma size variables (Config.space): a 28 button in Figma is 28 units in
-- game, and windows follow the game's UI scale (UI-57). Everything is a multiple of 2 (Brad, 2026-12-22: compact).
---------------------------------------------------------------------------------------------------------------------

local SPACE = QM.Config.space
Widget.SPACE = SPACE

Widget.PAD = SPACE.s12 -- from a window's left and right edges to its content (UI-01)
Widget.GAP = SPACE.s12 -- between items side by side (UI-10)
Widget.STACK_GAP = SPACE.s6 -- between elements one under another (UI-10)
Widget.LINE = 1 -- rules: dividers, heading lines, row lines, drawn inside their box
Widget.TAB_LINE = 2 -- the tan underline of a selected tab
Widget.TITLE_HEIGHT = 48 -- the header: 8 over and under a 32 row, its line inside (UI-02)
Widget.STATUS_HEIGHT = 34 -- the footer (a status bar): 8 over and 6 under a 20 line
Widget.FOOTER_ROW_Y = -1 -- the line's middle sits 1 under the footer's middle (8 over it, 6 under)
Widget.CONTENT_PAD = SPACE.s12 -- round a window's content (Figma "Content": 12; some windows 6)
Widget.CONTENT_TOP = -(Widget.TITLE_HEIGHT + Widget.CONTENT_PAD) -- where a window's content starts (y, from its top)
Widget.CONTENT_BOTTOM = Widget.CONTENT_PAD -- room under the content, over the footer or the window's bottom
Widget.BUTTON_HEIGHT = SPACE.s28
Widget.FIELD_HEIGHT = SPACE.s28
Widget.ROW_PAD = SPACE.s12 -- room at each end of a row
Widget.LIST_INSET = 0 -- a card list's first row touches its heading, its last row the card's bottom line
Widget.ITEM_ROW_HEIGHT = SPACE.s40 -- UI-31
Widget.ITEM_ICON_SIZE = SPACE.s24 -- an item row's icon: the table size. Icons come in two sizes only: 24 (tables, rows) and 40 (lists, tiles, grid)
Widget.ITEM_TEXT_X = Widget.ROW_PAD + Widget.ITEM_ICON_SIZE + SPACE.s10
Widget.TILE_HEIGHT = SPACE.s48 -- a List Item tile: 4 above and below its 40 icon, 12 at the sides; tiles touch
Widget.TILE_ICON_SIZE = SPACE.s40 -- Large
Widget.TABLE_ROW_HEIGHT = SPACE.s32 -- B2: 32 rows with a 1 px Rule
Widget.TABLE_ICON_SIZE = SPACE.s24 -- Small
Widget.TABLE_HEADER_HEIGHT = SPACE.s28
Widget.FOLD_HEADER_HEIGHT = SPACE.s28 -- every section heading, folding or not
Widget.HEADING_GAP = SPACE.s6
Widget.SCROLL_THUMB_ROOM = 0 -- lists and their cards take their full width: the scroll bar stands in the padding beside them
Widget.SCROLL_THUMB_X = 8 -- the scroll bar's right edge, out from its list's: 4 free, the 4 wide bar, 4 to the window's edge
Widget.BAR_THICKNESS = SPACE.s8
Widget.TAB_HEIGHT = Widget.BUTTON_HEIGHT
Widget.FORM_LABEL_WIDTH = 240 -- UI-27
Widget.FORM_ROW_HEIGHT = SPACE.s32
Widget.DIALOG_PAD = SPACE.s12 -- UI-36
Widget.DIALOG_WIDTH = 360
Widget.DIALOG_FIELD_HEIGHT = SPACE.s28
Widget.DIALOG_TITLE_HEIGHT = SPACE.s20
Widget.DIALOG_TEXT_TOP = -(Widget.DIALOG_PAD + Widget.DIALOG_TITLE_HEIGHT + SPACE.s6) -- under the title and a 6 gap
Widget.MAIN_WIDTH = 624
Widget.MAIN_HEIGHT = 672
Widget.LARGE_WIDTH = 1080 -- Crafting: room for long recipe names
Widget.SIDE_WIDTH = 424 -- docked cards, Disenchant, the Crafting queue
Widget.SIDE_HEIGHT = Widget.MAIN_HEIGHT
Widget.OPTIONS_WIDTH = 944
Widget.AUCTION_HOUSE_WIDTH = 1280
Widget.AUCTION_HOUSE_HEIGHT = 800

---------------------------------------------------------------------------------------------------------------------
-- Colours: { red, green, blue, alpha }, each 0 to 1, made from Config.style. Widget.COLORS.name is the Config.style
-- entry of that name; the few with other names say which entry they use.
---------------------------------------------------------------------------------------------------------------------

local function Hex(entry)
	local hex = entry[1]
	return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255,
		entry[2] }
end

local COLORS = {}
for name, entry in pairs(QM.Config.style) do
	COLORS[name] = Hex(entry)
end

-- The uses of the palette that need an opacity of their own (UI-40a: opacity is set where a colour is used). Every
-- other colour is read by its palette name (COLORS.textMuted, COLORS.fill ...).
local OPACITY = QM.Config.opacity
local function WithAlpha(color, alpha)
	return { color[1], color[2], color[3], alpha }
end
COLORS.clear = { 0, 0, 0, 0 }
COLORS.window = WithAlpha(COLORS.fill, OPACITY.window) -- the top of a window
COLORS.windowDeep = WithAlpha(COLORS.fillDeep, OPACITY.window) -- its bottom
COLORS.sideMenu = WithAlpha(COLORS.chrome, OPACITY.sideMenu) -- behind a side menu: the navy Chrome
COLORS.headerGlowEnd = WithAlpha(COLORS.headerGlow, 0) -- a title bar's light, faded out
COLORS.headerGlow = WithAlpha(COLORS.headerGlow, OPACITY.headerGlow) -- the light at the top of a title bar
COLORS.card = WithAlpha(COLORS.cardGlow, OPACITY.card) -- Card: the top of every card
COLORS.cardDeep = WithAlpha(COLORS.cardGlow, OPACITY.cardDeep) -- Card Deep: its bottom
COLORS.hover = WithAlpha(COLORS.accent, OPACITY.hover) -- Hover: under the mouse, and the right end of a selected row
COLORS.selected = WithAlpha(COLORS.accent, OPACITY.selected) -- Selected: the bottom of the active filter tab
COLORS.accentWash = WithAlpha(COLORS.accent, OPACITY.accentWash) -- Accent Wash: the left end of a selected row
COLORS.accentWashEnd = WithAlpha(COLORS.accent, 0) -- the right end of the chosen side menu row
COLORS.scrollThumb = WithAlpha(COLORS.accent, OPACITY.scrollThumb)
COLORS.scrollThumbDeep = WithAlpha(COLORS.accentDeep, OPACITY.scrollThumb)
COLORS.scrim = { 0, 0, 0, 0.4 } -- darkens a window behind its dialog
Widget.COLORS = COLORS

-- The tan gradient on every accent fill (Figma: Accent to Accent Deep). Text, strokes and icons stay solid Accent.
-- direction: "HORIZONTAL" (tab underlines, progress), "VERTICAL" (chart bars, buttons: the game has no diagonal).
function Widget.SetAccentGradient(texture, direction, alpha)
	local a, b = COLORS.accent, COLORS.accentDeep
	alpha = alpha or 1
	texture:SetVertexColor(1, 1, 1, 1)
	if direction == "HORIZONTAL" then
		texture:SetGradient("HORIZONTAL", CreateColor(a[1], a[2], a[3], alpha), CreateColor(b[1], b[2], b[3], alpha))
	else -- Accent at the top
		texture:SetGradient("VERTICAL", CreateColor(b[1], b[2], b[3], alpha), CreateColor(a[1], a[2], a[3], alpha))
	end
end

-- Hex colour lists from Config as COLORS-style tables: { r, g, b, 1 }.
local function HexTable(list)
	local colors = {}
	for key, hex in pairs(list) do
		colors[key] = Hex({ hex, 1 })
	end
	return colors
end

Widget.QUALITY_COLORS = HexTable(QM.Config.qualityColors)
Widget.DIFFICULTY_COLORS = HexTable(QM.Config.difficultyColors)

-- A colour as the "|cffrrggbb" text escape.
function Widget.ColorCode(color)
	return format("|cff%02x%02x%02x", floor(color[1] * 255 + 0.5), floor(color[2] * 255 + 0.5), floor(color[3] * 255 + 0.5))
end

function Widget.ColorText(color, text)
	return Widget.ColorCode(color)..text.."|r"
end

-- Footer and header texts are joined by a grey dot (UI-45): Widget.JoinDots({ "22 of 44 free", "123g" }).
local DOT = "  "..Widget.ColorCode(COLORS.textMuted).."·|r  "
-- A missing part (nil or false, also between others) is left out.
function Widget.JoinDots(parts)
	local shown = {}
	for i = 1, table.maxn(parts) do
		local part = parts[i]
		if part and part ~= "" then
			shown[#shown + 1] = part
		end
	end
	return table.concat(shown, DOT)
end

---------------------------------------------------------------------------------------------------------------------
-- Fonts: Fira Sans (Regular, Medium, SemiBold), the one family Quartermaster ships (UI-70). One font object per role (UI-71), so no window picks a
-- size of its own. Hierarchy comes from size and colour only.
--   TheQuestOneFontTitle     20  window titles
--   TheQuestOneFontSubtitle  16  dialog titles, section headings and item titles
--   TheQuestOneFontH1        14  Medium, Text: the top heading of a card (list headings, table bands, card titles)
--   TheQuestOneFontH2        14  Medium, Accent: a heading under an H1 (Planner place rows, Restock · Mail lines),
--                                  and menu titles
--   TheQuestOneFontH3        14  Regular, Muted: a heading under an H2 (the Planner's "To <alt>" lines)
--   TheQuestOneFontBody      14  rows, sentences, buttons, tabs, labels, values
--   TheQuestOneFontSmall     12  sub lines, hints, detail lines, captions, column headings (Muted)
-- Heading levels follow nesting (Brad, 2026-12-20).
---------------------------------------------------------------------------------------------------------------------

local FONT = MEDIA.."Fonts\\FiraSans-Regular.ttf"
local FONT_MEDIUM = MEDIA.."Fonts\\FiraSans-Medium.ttf"
local FONT_SEMIBOLD = MEDIA.."Fonts\\FiraSans-SemiBold.ttf"

-- The Figma text styles, plus Count for the counts on icons. size, colour, file (Regular when nil).
local FONTS = {
	TheQuestOneFontTitle = { 20, COLORS.text, FONT_SEMIBOLD }, -- Title: window titles
	TheQuestOneFontSubtitle = { 16, COLORS.text, FONT_MEDIUM }, -- Subtitle: dialog titles, section and item titles
	TheQuestOneFontH1 = { 14, COLORS.text, FONT_MEDIUM }, -- H1: card headings
	TheQuestOneFontH2 = { 14, COLORS.accent, FONT_MEDIUM }, -- H2: headings under an H1, menu titles
	TheQuestOneFontH3 = { 14, COLORS.textMuted }, -- H3: headings under an H2
	TheQuestOneFontBody = { 14, COLORS.text }, -- Body: rows, values, buttons, tabs, labels
	TheQuestOneFontBodyMedium = { 14, COLORS.text, FONT_MEDIUM }, -- Body Medium: list headings, group bands, card titles
	TheQuestOneFontSmall = { 12, COLORS.textMuted }, -- Caption: details, notes, column headings, subtotals
	TheQuestOneFontCount = { 12, { 1, 1, 1 }, FONT_MEDIUM, "OUTLINE" }, -- stack counts on icons: white, outlined (Brad, 2026-12-12)
}

-- Every text carries the same faint shadow, 1 down and right, black at 30% (UI-72): windows are nearly opaque, so
-- text needs little help. Used for the game's own tooltip fonts too.
function Widget.AddTextShadow(font)
	font:SetShadowColor(0, 0, 0, 0.3)
	font:SetShadowOffset(1, -1)
end

for name, font in pairs(FONTS) do
	local object = CreateFont(name)
	object:SetFont(font[3] or FONT, font[1], font[4] or "")
	object:SetTextColor(font[2][1], font[2][2], font[2][3])
	Widget.AddTextShadow(object)
	if font[4] then -- outlined text sits over icons: a full-strength shadow as well
		object:SetShadowColor(0, 0, 0, 1)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Drawing helpers
---------------------------------------------------------------------------------------------------------------------

-- Gives a texture one of the COLORS.
function Widget.SetColor(texture, color)
	texture:SetVertexColor(color[1], color[2], color[3], color[4])
end
local SetColor = Widget.SetColor

function Widget.SetTextColor(fontString, color)
	fontString:SetTextColor(color[1], color[2], color[3], color[4])
end

-- Every control repaints itself (control:Paint) when the mouse comes on or goes off it and when it is enabled or
-- disabled, so each state change is a colour fade (UI-55a). control.hovered says whether the mouse is on it.
local function PaintHovered(control)
	control.hovered = true
	control:Paint()
end

local function PaintLeft(control)
	control.hovered = false
	control:Paint()
end

function Widget.PaintOnStateChange(control)
	control:SetScript("OnEnter", PaintHovered)
	control:SetScript("OnLeave", PaintLeft)
	control:SetScript("OnEnable", control.Paint)
	control:SetScript("OnDisable", control.Paint)
end

-- A plain texture (white unless a file is given). The game snaps it to whole screen pixels, so thin lines stay sharp
-- at any UI scale (UI-59a).
function Widget.CreateTexture(owner, layer, sublevel, file)
	local texture = owner:CreateTexture(nil, layer or "ARTWORK", nil, sublevel or 0)
	texture:SetTexture(file or Widget.WHITE)
	return texture
end

-- A flat colour filling the whole frame, behind everything on it (frame.flatFill). SetFlatColor recolours it.
function Widget.SetFlat(frame, color, sublevel)
	if not frame.flatFill then
		frame.flatFill = Widget.CreateTexture(frame, "BACKGROUND", sublevel)
		frame.flatFill:SetAllPoints(frame)
	end
	SetColor(frame.flatFill, color)
end

function Widget.SetFlatColor(frame, color)
	SetColor(frame.flatFill, color)
end

-- A fill on the HIGHLIGHT layer: the game shows it while the mouse is over the frame.
function Widget.AddRowHighlight(row)
	local highlight = Widget.CreateTexture(row, "HIGHLIGHT")
	highlight:SetAllPoints(row)
	SetColor(highlight, COLORS.hover)
	return highlight
end

-- One line of text, cut with "..." when it does not fit. font = the name of one of the font objects above.
function Widget.CreateText(parent, font, justify)
	local text = parent:CreateFontString(nil, "OVERLAY", font or "TheQuestOneFontBody")
	text:SetJustifyH(justify or "LEFT")
	text:SetWordWrap(false)
	return text
end

-- The chevron image points down; this turns it "up", "left", "right" or back "down".
function Widget.PointChevron(texture, direction)
	if direction == "right" then
		texture:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1)
	elseif direction == "left" then
		texture:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
	elseif direction == "up" then
		texture:SetTexCoord(0, 1, 1, 0)
	else
		texture:SetTexCoord(0, 1, 0, 1)
	end
end

function Widget.CreateChevron(parent)
	local chevron = Widget.CreateTexture(parent, "OVERLAY", 0, Widget.CHEVRON)
	chevron:SetSize(12, 12)
	SetColor(chevron, COLORS.textMuted) -- a heading's and a tab's are Accent
	return chevron
end

-- An item's name in its quality colour (UI-41). quality may be nil (an item the game has not loaded yet).
function Widget.QualityText(quality, text)
	local color = quality and Widget.QUALITY_COLORS[quality]
	return color and Widget.ColorText(color, text) or text
end

function Widget.GetItemIcon(itemKey)
	local itemId = QM.Util.GetItemId(itemKey)
	return itemId and C_Item.GetItemIconByID(itemId) or Widget.QUESTION_MARK
end

-- Shows the game tooltip for `owner`, filled by one of its Set functions: ShowTooltip(row, "SetBagItem", bag, slot).
function Widget.ShowTooltip(owner, setter, ...)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip[setter](GameTooltip, ...)
	GameTooltip:Show()
end

-- A secure button acts on the press or the release, whichever the game's own action buttons use.
function Widget.RegisterSecureClicks(button)
	button:RegisterForClicks(GetCVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp")
end

---------------------------------------------------------------------------------------------------------------------
-- Lines. Every divider and line is LINE (1) unit thick and drawn inside its box, so it never changes the box's size.
---------------------------------------------------------------------------------------------------------------------

-- A line along one side ("TOP", "BOTTOM", "LEFT", "RIGHT") of frame, inside it, `inset` in from both ends.
function Widget.Line(frame, layer, sublevel, side, inset, color)
	local line = Widget.CreateTexture(frame, layer, sublevel)
	SetColor(line, color)
	inset = inset or 0
	if side == "TOP" or side == "BOTTOM" then
		line:SetHeight(Widget.LINE)
		line:SetPoint(side.."LEFT", frame, side.."LEFT", inset, 0)
		line:SetPoint(side.."RIGHT", frame, side.."RIGHT", -inset, 0)
	else
		line:SetWidth(Widget.LINE)
		line:SetPoint("TOP"..side, frame, "TOP"..side, 0, -inset)
		line:SetPoint("BOTTOM"..side, frame, "BOTTOM"..side, 0, inset)
	end
	return line
end

-- A divider (UI-04) along `side` ("TOP" or "BOTTOM"), inset from both ends.
function Widget.AddSeparator(frame, side, inset)
	return Widget.Line(frame, "BORDER", 0, side or "TOP", inset, COLORS.rule)
end

-- Moves a frame so its top left corner sits on a whole unit (after the player drags it), keeping its lines sharp.
function Widget.SnapToPixels(frame)
	local left, top = frame:GetLeft(), frame:GetTop()
	if left then
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", floor(left + 0.5), floor(top + 0.5))
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Menus and popups close when the player clicks anywhere outside them. `keep` lists frames a click on which is left
-- alone (the button that opened the menu, so it can close it as a toggle); `hide` replaces the plain Hide.
---------------------------------------------------------------------------------------------------------------------

local popups = {}

local function IsOverAny(frames)
	for _, frame in ipairs(frames) do
		if frame:IsShown() and frame:IsMouseOver() then
			return true
		end
	end
	return false
end

local function OnGlobalMouseDown()
	for popup, info in pairs(popups) do
		if popup:IsShown() and not popup:IsMouseOver() and not IsOverAny(info.keep) then
			if info.hide then
				info.hide()
			else
				popup:Hide()
			end
		end
	end
end

function Widget.HideOnClickOutside(frame, keep, hide)
	if not next(popups) then
		QM.RegisterEvent("GLOBAL_MOUSE_DOWN", OnGlobalMouseDown)
	end
	popups[frame] = { keep = keep or {}, hide = hide }
end

-- One more frame a click on which leaves the popup alone (the toolbar button that toggles it).
function Widget.KeepPopupFor(frame, keepFrame)
	local info = popups[frame]
	if info then
		for _, kept in ipairs(info.keep) do
			if kept == keepFrame then
				return
			end
		end
		info.keep[#info.keep + 1] = keepFrame
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Widget classes
---------------------------------------------------------------------------------------------------------------------

-- Base: the functions every widget has. A class finds the ones it does not write itself here.
local Base = {}
Widget.Base = Base

-- Makes the widget's frame. A class with special needs (a global name, a template) writes its own, and gets the
-- same arguments as Init after the parent.
function Base:MakeFrame(parent, ...)
	return CreateFrame(self.frameType or "Frame", nil, parent)
end

-- Copies a class's functions, and those of the classes it builds on, onto a frame. The class's own come first, so
-- they win over its parent's; a function the game gives every frame (Show, SetText...) is replaced by the widget's
-- own, because the game's come from the frame's metatable, not the frame itself.
local function CopyFunctions(frame, class)
	while class do
		for key, value in pairs(class) do
			if type(value) == "function" and rawget(frame, key) == nil then
				frame[key] = value
			end
		end
		local meta = getmetatable(class)
		class = meta and meta.__index
	end
end

-- Widget.Name:New(parent, ...) makes a new widget. Everything after the parent goes to the class's Init.
function Base:New(parent, ...)
	local frame = self:MakeFrame(parent, ...)
	CopyFunctions(frame, self)
	frame.New, frame.MakeFrame = nil, nil -- class functions, not widget functions
	frame:Init(...)
	return frame
end

function Base:Init()
end

-- Makes a widget class called `name`, built on the class `parentName` (Base when nil), and stores it as Widget[name].
function Widget.Register(name, parentName)
	local class = setmetatable({}, { __index = parentName and Widget[parentName] or Base })
	Widget[name] = class
	return class
end
