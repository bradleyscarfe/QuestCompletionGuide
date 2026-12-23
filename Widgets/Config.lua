-- A copy of Quartermaster's UI/Config.lua, made by tools/sync_widgets.py: change it there.
--[[
Config: every colour and size Quartermaster uses, from Brad's Figma file.

Config.style has one entry per Figma colour variable (v2 mode), with the same name: { hex colour, opacity }. Change a
colour here (and in Figma) and every window follows, because the widgets (Quartermaster/Widgets/Widget.lua) read their colours
from here and nowhere else. Config.opacity says how strongly each use shows a palette colour.

Config.space mirrors the Figma size variables (Space/2, Space/4 ...): every size, gap and padding is one of them.
Config.qualityColors are the Figma "Quality/..." colours. The accent is always
WoW Forever's own tan: it is not a setting. The look is navy and tan: soft two-colour gradients, ruled tables, a faint
picture behind each window (Widget.AddWindowArt), and tan for outlines, icons, headings and wherever you act.
]]

local QM = select(2, ...).UI
local Config = {}
QM.Config = Config

Config.style = {
	-- The approved design (2026-12-23): navy panels and tan (the colour WoW Forever's own menus use).
	text = { "E4E8ED", 1 }, -- Text: everything you read
	textMuted = { "8E97A3", 1 }, -- Text Muted: labels, hints, column headings, inactive tabs, placeholders
	textDisabled = { "5D6672", 1 }, -- Text Disabled: unavailable options, an empty cell's dash
	fill = { "131C2F", 1 }, -- Fill: the top of a window, popups, dialogs, and the label on a tan face
	fillDeep = { "0C1220", 1 }, -- Fill Deep: the bottom of a window, the tick on a ticked box
	field = { "0A0F1B", 1 }, -- Field: inputs, checkboxes, dropdowns
	button = { "1B2439", 1 }, -- Button: the button face, bar tracks
	buttonHover = { "26324E", 1 }, -- Button Hover: the face under the mouse
	chrome = { "0C1321", 1 }, -- Chrome: the status bar, side menus and dock tabs (the logo's navy)
	headerRow = { "1B2540", 1 }, -- Header Row: table column headings, group bands, totals
	headerGlow = { "4A66AE", 1 }, -- Header Glow: the light at the top of title bars and side menus (Config.opacity)
	cardGlow = { "7F9AD6", 1 }, -- Card and Card Deep: the face of every card (Config.opacity)
	rule = { "38342F", 1 }, -- Rule: the 1 px lines between rows and round cards; an empty icon slot
	border = { "5C503E", 1 }, -- Border: outlines (buttons, popups, fields, icons) and the line under a title bar
	accent = { "D6B380", 1 }, -- Accent: Forever tan. Primary button, icons, headings, focus, sorted column, selected tab
	accentDeep = { "A68553", 1 }, -- Accent Deep: the far end of every tan gradient, a window's outline
	positive = { "4CB782", 1 }, -- Positive: enough, profit, credit
	danger = { "E5605B", 1 }, -- Danger: errors, not enough, debit
	gold = { "FFD700", 1 }, -- Coin/Gold
}

-- The Figma alpha variables: how strongly a colour shows where it is laid over another. No other colour is see-through.
Config.opacity = {
	card = 0.10, -- Card Glow at the top of a card
	cardDeep = 0.03, -- and at its bottom
	headerGlow = 0.36, -- Header Glow at the top of a title bar, fading to nothing at its bottom
	hover = 0.07, -- Accent: under the mouse (rows, menu items)
	selected = 0.14, -- Accent: the bottom of the active filter tab
	accentWash = 0.24, -- Accent: the left of a selected row or menu item, the top of the active filter tab
	scrollThumb = 0.55, -- Accent: the scroll bar
	windowArt = 0.42, -- the picture behind a window
	window = 1, -- Fill behind a window (Brad: fully opaque)
	sideMenu = 1, -- Chrome behind a side menu
}

-- Figma "Space/..." variables, and the control heights (28).
Config.space = { s2 = 2, s4 = 4, s6 = 6, s8 = 8, s10 = 10, s12 = 12, s14 = 14, s16 = 16, s20 = 20, s24 = 24, s28 = 28,
	s32 = 32, s40 = 40, s48 = 48 }

-- Figma "Quality/..." variables, by the game's item quality number.
Config.qualityColors = { [0] = "9D9D9D", [1] = "FFFFFF", [2] = "1EFF00", [3] = "0070DD", [4] = "A335EE", [5] = "FF8000" }
-- The game's recipe difficulty colours (CRF-04): orange, yellow, green, grey.
Config.difficultyColors = { optimal = "FF8040", medium = "FFFF00", easy = "40BF40", trivial = "808080" }
