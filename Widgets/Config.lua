-- A copy of Quartermaster's UI/Config.lua, made by tools/sync_widgets.py: change it there.
--[[
Config: every colour and size The Item One uses.

Config.style has one entry per colour: { hex colour, opacity }. Change a
colour here and every window follows, because the widgets (TheItemOne/Widgets/Widget.lua) read their colours
from here and nowhere else. Config.opacity says how strongly each use shows a palette colour.

Config.space has the sizes: every size, gap and padding is one of them.
Config.qualityColors are the item quality colours. The accent is always
WoW Forever's own tan: it is not a setting. The look is blue and tan: soft two-colour gradients (a window darkens from
its top left to its bottom right), small round corners, ruled tables, and thin gold lines on a window's corners, under its
title and round a gold button.
]]

local QM = select(2, ...).UI
local Config = {}
QM.Config = Config

Config.style = {
	-- Blue panels and tan (the colour WoW Forever's own menus use). Two entries named X and XDeep are one gradient.
	text = { "E4E8ED", 1 }, -- Text: everything you read
	textMuted = { "8E97A3", 1 }, -- Text Muted: labels, hints, inactive tabs, placeholders
	textDisabled = { "5D6672", 1 }, -- Text Disabled: unavailable options, an empty cell's dash
	heading = { "E2DEC1", 1 }, -- Heading: a table's column titles
	fillLight = { "25394D", 1 }, -- Fill Light: the top left of a window
	fill = { "172A3D", 1 }, -- Fill: popups, the middle of a window, and the label on a tan face
	fillDeep = { "0F1C2A", 1 }, -- Fill Deep: the bottom right of a window, the tick on a ticked box
	header = { "2E3E4D", 1 }, -- Header: a title bar, top to bottom
	headerDeep = { "172736", 1 },
	headerLine = { "6F6A5B", 1 }, -- Header Line: under a title bar, over a footer, beside a side menu
	headerRow = { "2F3F4E", 1 }, -- Header Row: a table's column titles, top to bottom
	headerRowDeep = { "1F3041", 1 },
	group = { "2B4259", 1 }, -- Group: headings and a table's group rows, left to right
	groupDeep = { "1F3142", 1 },
	card = { "1C3044", 1 }, -- Card: a table's background, left to right
	cardDeep = { "152637", 1 },
	rowLight = { "22364A", 1 }, -- Row Light and Row Dark: a table's rows by turns, left to right; an item's card is Row Light
	rowLightDeep = { "1D2B39", 1 },
	rowDark = { "1C3043", 1 },
	rowDarkDeep = { "192632", 1 },
	selected = { "2F506B", 1 }, -- Selected: the chosen row, item or side menu line, left to right; the active filter tab
	selectedDeep = { "1A3347", 1 },
	selectedLine = { "294A65", 1 }, -- Selected Line: under a chosen row
	slot = { "11202E", 1 }, -- Slot: an empty icon slot
	field = { "0D1826", 1 }, -- Field: inputs, checkboxes, dropdowns, bar tracks
	button = { "293847", 1 }, -- Button: the button face, top to bottom
	buttonDeep = { "132332", 1 },
	buttonHover = { "384C5F", 1 }, -- Button Hover: the top of the face under the mouse (its bottom is Button)
	buttonBorder = { "666252", 1 }, -- Button Border: round buttons, headings and item cards
	chrome = { "0F1B28", 1 }, -- Chrome: the bottom of side menus, dock tabs, tab strips
	footer = { "0E1B27", 0.55 }, -- Footer: laid over the window's bottom
	rule = { "293A4B", 1 }, -- Rule: the 1 px lines between rows
	border = { "7B725B", 1 }, -- Border: round windows, fields and icons
	cardBorder = { "978A6C", 1 }, -- Card Border: round tables, popups, menus and dialogs
	edge = { "0B141B", 1 }, -- Edge: the dark line outside a window's border
	accent = { "D6B380", 1 }, -- Accent: Forever tan. Primary button, icons, sub headings, focus, sorted column, selected tab
	accentDeep = { "A68553", 1 }, -- Accent Deep: the far end of every tan gradient
	highlight = { "9CC3E6", 1 }, -- Highlight: under the mouse (Config.opacity.hover)
	positive = { "4CB782", 1 }, -- Positive: enough, profit, credit
	danger = { "E5605B", 1 }, -- Danger: errors, not enough, debit
	gold = { "FFD700", 1 }, -- Coin/Gold
}

-- How strongly a colour shows where it is laid over another.
Config.opacity = {
	hover = 0.08, -- Highlight: under the mouse (rows, menu items)
	scrollThumb = 0.55, -- Accent: the scroll bar
	fineLine = 0.55, -- Accent: the shorter, finer line beside a gold line
}

-- Gaps, paddings and heights, in interface units.
Config.space = { s2 = 2, s4 = 4, s6 = 6, s8 = 8, s10 = 10, s12 = 12, s14 = 14, s16 = 16, s20 = 20, s24 = 24, s28 = 28,
	s32 = 32, s40 = 40, s48 = 48 }

-- Item name and border colours, by the game's item quality number.
Config.qualityColors = { [0] = "9D9D9D", [1] = "FFFFFF", [2] = "1EFF00", [3] = "0070DD", [4] = "A335EE", [5] = "FF8000" }
-- The game's recipe difficulty colours: orange, yellow, green, grey.
Config.difficultyColors = { optimal = "FF8040", medium = "FFFF00", easy = "40BF40", trivial = "808080" }
