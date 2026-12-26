--[[
Widget: the base of every widget, and the one look they share.

Each widget has its own file in this folder (Window.lua, List.lua, ...) and registers itself here, so this one table
reaches all of them:

	local Widget = UI.Widget
	local window = Widget.Window:New(UIParent, { name = "TheQuestOneSettings", title = "Settings", ... })

This file also holds the look itself: the sizes, the fonts, the colours (from Config.lua) and the small drawing helpers
every widget uses. Round shapes, outlines and colour fades are in Style.lua.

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
-- Images: white, tinted in game (tools/media/make_look.py draws them)
---------------------------------------------------------------------------------------------------------------------

local MEDIA = "Interface\\AddOns\\TheQuestOne\\Widgets\\Media\\"
Widget.MEDIA = MEDIA
Widget.WHITE = MEDIA.."White" -- a plain white square: tinted, it is any flat colour
Widget.DISC = MEDIA.."Disc"
Widget.QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Media/Icons.tga, and IconsLight.tga for the light colours: cells of 64, 8 to a row, in the order of these names. A new
-- icon goes at the end, and into SOURCES in make_look.py. The large ones, for 40, take four cells each, from the bottom up.
-- Widget.SetIcon(texture, "map") shows one; tint it with Widget.SetColor.
local ICON_NAMES = [[
	general close plus skip replan search columns check
	up down left right list route types automation
	explore map level dungeon talk accept turnin kill
	loot use flag fly boat zeppelin tram goto
	buy destroy rare
]]
local LARGE_NAMES = [[ map level dungeon ]]
local ICONS_SIZE, CELL, CLEAR = 512, 64, 2
local small, large, count = {}, {}, 0
for name in ICON_NAMES:gmatch("%S+") do
	small[name], count = { count % 8 * CELL + CLEAR, floor(count / 8) * CELL + CLEAR, CELL - 2 * CLEAR }, count + 1
end
count = 0
for name in LARGE_NAMES:gmatch("%S+") do
	large[name] = { count % 4 * 2 * CELL + 2 * CLEAR, (6 - floor(count / 4) * 2) * CELL + 2 * CLEAR, 2 * CELL - 4 * CLEAR }
	count = count + 1
end
local icons = MEDIA.."Icons" -- the sheet for the colours in use

function Widget.HasIcon(name)
	return small[name] ~= nil
end

-- big: the drawing for a size of 40.
function Widget.SetIcon(texture, name, big)
	local cell = big and large[name] or small[name]
	texture:SetTexture(icons)
	texture:SetTexCoord(cell[1] / ICONS_SIZE, (cell[1] + cell[3]) / ICONS_SIZE, cell[2] / ICONS_SIZE,
		(cell[2] + cell[3]) / ICONS_SIZE)
end

---------------------------------------------------------------------------------------------------------------------
-- Sizes, in interface units. Windows follow the game's UI scale.
---------------------------------------------------------------------------------------------------------------------

Widget.SPACE = QM.Config.space
Widget.LINE = 1 -- outlines and dividers
Widget.PAD = 16 -- round a window's content, and at the ends of a list's lines
Widget.HEADER_HEIGHT = 64
Widget.ACTIONS_HEIGHT = 64 -- a window's bottom section: 16 round a button
Widget.RADIUS = { menu = 2, button = 4, list = 6, window = 8, pill = 16 } -- the corners
Widget.CONTROL_HEIGHT = 32 -- buttons, fields, switches, chips, a menu's lines
Widget.ICON_SIZE, Widget.LARGE_ICON_SIZE = 20, 40
Widget.SMALL_WIDTH, Widget.MEDIUM_WIDTH, Widget.LARGE_WIDTH, Widget.WINDOW_HEIGHT = 424, 624, 1080, 640

---------------------------------------------------------------------------------------------------------------------
-- Colours: Widget.COLORS.primary and so on, each { red, green, blue, alpha } from 0 to 1. Changing the theme changes
-- these same tables, so what holds on to one has the new colour; what is already drawn does not change with it. What is
-- worked out from a colour goes through Widget.OnTheme.
---------------------------------------------------------------------------------------------------------------------

local OPACITY = QM.Config.opacity
Widget.OPACITY = OPACITY
local COLORS = { clear = { 0, 0, 0, 0 }, scrim = { 0, 0, 0, OPACITY.scrim }, white = { 1, 1, 1, 1 } }
Widget.COLORS = COLORS
Widget.QUALITY_COLORS = {}
local onTheme = {}

local function SetHex(colors, key, hex)
	local color = colors[key] or { 0, 0, 0, 1 }
	color[1], color[2], color[3] = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
	colors[key] = color
end

-- "dark" or "light", before any window is made: what is drawn keeps its colours until the interface is loaded again.
function Widget.SetTheme(name)
	local theme = QM.Config.themes[name] and name or "dark"
	Widget.theme = theme
	icons = MEDIA..(theme == "light" and "IconsLight" or "Icons")
	for key, value in pairs(QM.Config.themes[theme]) do
		if type(value) == "table" then
			for number, hex in pairs(value) do
				SetHex(Widget.QUALITY_COLORS, number, hex)
			end
		else
			SetHex(COLORS, key, value)
		end
	end
	for _, callback in ipairs(onTheme) do
		callback()
	end
end

-- Runs fn now, and again whenever the theme is set.
function Widget.OnTheme(fn)
	onTheme[#onTheme + 1] = fn
	fn()
end

Widget.SetTheme("dark")

local function Mix(a, b, t)
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t,
		(a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * t }
end
Widget.MixColors = Mix

function Widget.WithAlpha(color, alpha)
	return { color[1], color[2], color[3], alpha }
end

-- A fill as it is under the mouse or pressed: with a little of the colour of what stands on it.
function Widget.Lit(fill, content, amount)
	if (fill[4] or 1) == 0 then
		return { content[1], content[2], content[3], amount or OPACITY.hover }
	end
	return Mix(fill, content, amount or OPACITY.hover)
end

-- A colour as the "|cffrrggbb" text escape.
function Widget.ColorCode(color)
	return format("|cff%02x%02x%02x", floor(color[1] * 255 + 0.5), floor(color[2] * 255 + 0.5), floor(color[3] * 255 + 0.5))
end

function Widget.ColorText(color, text)
	return Widget.ColorCode(color)..text.."|r"
end

---------------------------------------------------------------------------------------------------------------------
-- Fonts, all shipped: Roboto Serif for headlines and titles, Roboto for the rest, Roboto Mono for numbers in columns.
--   TheQuestOneFontHeadline  24  a window's title
--   TheQuestOneFontTitle     16  over a list, a dialog's question
--   TheQuestOneFontLabel     14  Medium: buttons, tabs, what is chosen
--   TheQuestOneFontBody      14  what you read
--   TheQuestOneFontSmall     12  the line under it, notes: quiet
--   TheQuestOneFontMono      11  counts and levels
---------------------------------------------------------------------------------------------------------------------

local FONTS = "Fonts\\"
local TEXT_STYLES = { -- file, size, the height of a line, colour
	TheQuestOneFontHeadline = { "RobotoSerif-Regular", 24, 32, "onSurface" },
	TheQuestOneFontTitle = { "RobotoSerif-Medium", 16, 24, "onSurface" },
	TheQuestOneFontLabel = { "Roboto-Medium", 14, 20, "onSurface" },
	TheQuestOneFontBody = { "Roboto-Regular", 14, 20, "onSurface" },
	TheQuestOneFontSmall = { "Roboto-Regular", 12, 16, "onSurfaceVariant" },
	TheQuestOneFontMono = { "RobotoMono-Medium", 11, 16, "onSurface" },
}
for name, style in pairs(TEXT_STYLES) do
	local font = CreateFont(name)
	font:SetFont(MEDIA..FONTS..style[1]..".ttf", style[2], "")
	font:SetShadowColor(0, 0, 0, 0)
	font:SetShadowOffset(0, 0)
	Widget.OnTheme(function()
		local color = COLORS[style[4]]
		font:SetTextColor(color[1], color[2], color[3])
	end)
end

-- Text that runs on for several lines, a line's height apart as the design has it. The game leaves no room over the first
-- line and under the last, so what is `height` tall there is `slack` less here: Widget.TextHeight gives the design's.
function Widget.Wrap(text, font)
	local style = TEXT_STYLES[font]
	text:SetWordWrap(true)
	text:SetSpacing(style[3] - style[2])
	text.slack = style[3] - style[2]
	return text
end

function Widget.TextHeight(text)
	return floor(text:GetStringHeight() + 0.5) + (text.slack or 0)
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

-- A plain texture (white unless a file is given). The game snaps it to whole screen pixels, so thin lines stay sharp
-- at any UI scale.
function Widget.CreateTexture(owner, layer, sublevel, file)
	local texture = owner:CreateTexture(nil, layer or "ARTWORK", nil, sublevel or 0)
	texture:SetTexture(file or Widget.WHITE)
	return texture
end

-- An icon, 20 unless a size is given; 40 has its own drawing.
function Widget.CreateIcon(owner, name, size, color)
	local icon = Widget.CreateTexture(owner, "ARTWORK")
	icon:SetSize(size or Widget.ICON_SIZE, size or Widget.ICON_SIZE)
	if name then
		Widget.SetIcon(icon, name, size == Widget.LARGE_ICON_SIZE)
	end
	SetColor(icon, color or COLORS.onSurfaceVariant)
	return icon
end

-- One line of text, cut with "..." when it does not fit. font = the name of one of the font objects above.
function Widget.CreateText(parent, font, justify, color)
	local text = parent:CreateFontString(nil, "OVERLAY", font or "TheQuestOneFontBody")
	text:SetJustifyH(justify or "LEFT")
	text:SetWordWrap(false)
	if color then
		Widget.SetTextColor(text, color)
	end
	return text
end

-- Every control repaints itself (control:Paint) when the mouse comes on or goes off it, presses it, and when it is enabled
-- or disabled. control.hovered and control.pressed say how it is.
local function Follow(key, value)
	return function(control)
		control[key] = value
		control:Paint()
	end
end

function Widget.PaintOnStateChange(control)
	control:SetScript("OnEnter", Follow("hovered", true))
	control:SetScript("OnLeave", Follow("hovered", false))
	control:SetScript("OnMouseDown", Follow("pressed", true))
	control:SetScript("OnMouseUp", Follow("pressed", false))
	control:SetScript("OnEnable", control.Paint)
	control:SetScript("OnDisable", control.Paint)
	control:HookScript("OnHide", function(self) self.hovered, self.pressed = false, false end)
end

-- How much of its content's colour a control's fill has now.
function Widget.StateAmount(control)
	return control.pressed and OPACITY.pressed or control.hovered and OPACITY.hover or 0
end

-- A flat colour filling the whole frame, behind everything on it (frame.flatFill). SetFlatColor recolours it.
function Widget.SetFlat(frame, color, sublevel)
	if not frame.flatFill then
		frame.flatFill = Widget.CreateTexture(frame, "BACKGROUND", sublevel)
		frame.flatFill:SetAllPoints(frame)
	end
	SetColor(frame.flatFill, color)
end

-- A thin line along one side ("TOP", "BOTTOM", "LEFT", "RIGHT") of a frame, inside it, `inset` in from both ends.
function Widget.Line(frame, layer, sublevel, side, inset, color)
	local line = Widget.CreateTexture(frame, layer, sublevel)
	SetColor(line, color or COLORS.outlineVariant)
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

-- A picture of the game's, without the edge it has all round.
function Widget.CropIcon(texture)
	texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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

-- One more frame a click on which leaves the popup alone (the button that toggles it).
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
-- The classes
---------------------------------------------------------------------------------------------------------------------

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
