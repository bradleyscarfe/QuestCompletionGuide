-- A copy of Quartermaster's Widgets/Heading.lua, made by tools/sync_widgets.py: change it there.
--[[
Heading: the headings, the same in every window: 36 tall, an Accent chevron at the left (folding headings only), the title
in H1, a Caption note after it and an optional value at the right. Two kinds (style):

	"bar"      (default) a bar of its own over its section: Group, left to right, inside a round 1 px Button Border.
	           What is under it starts HEADING_SPACE (8) lower
	"band"     a table's group row: the same blue, square, with only a 1 px Rule along its bottom; the group's
	           subtotals stand under the table's columns in Caption (Table.lua adds those)

	local heading = Widget.Heading:New(parent, onClick)   -- the caller places it and sets its width
	heading:SetText("Consumables", "3", "64s")             -- note and value are optional
	heading:SetExpanded(false)                              -- a folded heading's chevron points right

onClick (optional) makes it a folding heading.
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Heading = Widget.Register("Heading")

local PAD = Widget.SPACE.s12
local CHEVRON_BOX = Widget.SPACE.s16
local CHEVRON_SIZE = 12
local NOTE_GAP = Widget.SPACE.s6

Widget.HEADING_SPACE = Widget.SPACE.s8 -- from a heading bar to what is under it

function Heading:MakeFrame(parent, onClick)
	return CreateFrame(onClick and "Button" or "Frame", nil, parent)
end

function Heading:Init(onClick, style)
	self:SetHeight(Widget.HEADING_HEIGHT)
	local band = style == "band"
	if band then
		Widget.AddRowFill(self)
		Widget.PaintRowFill(self, COLORS.group, COLORS.groupDeep)
	else
		Widget.AddBar(self)
	end
	local titleX = PAD
	if onClick then
		self.chevron = Widget.CreateChevron(self)
		self.chevron:SetSize(CHEVRON_SIZE, CHEVRON_SIZE)
		self.chevron:SetPoint("LEFT", PAD + (CHEVRON_BOX - CHEVRON_SIZE) / 2, 0)
		Widget.SetColor(self.chevron, COLORS.accent)
		titleX = PAD + CHEVRON_BOX + Widget.SPACE.s6
		self:SetScript("OnClick", onClick)
		-- under the mouse: the game shows the HIGHLIGHT layer by itself
		if band then
			Widget.AddRowHighlight(self)
		else
			Widget.PaintSlices(Widget.AddRound(self, "HIGHLIGHT", 0, Widget.RADIUS), COLORS.hover)
		end
	end
	self.title = Widget.CreateText(self, "TheQuestOneFontH1")
	self.title:SetPoint("LEFT", titleX, 0)
	self.note = Widget.CreateText(self, "TheQuestOneFontSmall")
	self.value = Widget.CreateText(self, "TheQuestOneFontBody", "RIGHT")
	self.value:SetPoint("RIGHT", -PAD, 0)
	self:SetText("")
	self:SetExpanded(true)
end

function Heading:SetText(title, note, value)
	local hasNote = note ~= nil and note ~= ""
	self.title:SetText(title or "")
	self.note:SetText(hasNote and note or "")
	self.note:SetPoint("LEFT", self.title, "RIGHT", hasNote and NOTE_GAP or 0, 0)
	self.value:SetText(value or "")
end

function Heading:SetExpanded(expanded)
	self.expanded = expanded
	if self.chevron then
		Widget.PointChevron(self.chevron, expanded and "down" or "right")
	end
end
