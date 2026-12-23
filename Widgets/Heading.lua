-- A copy of Quartermaster's Widgets/Heading.lua, made by tools/sync_widgets.py: change it there.
--[[
Heading: the headings, the same in every window. Three kinds (style):

	"list"     Figma "List Heading": 36 tall, an Accent chevron at the left (folding headings only), the title in
	           H1, a Caption note after it, an optional value at the right, a 1 px Rule along the bottom while
	           open. It is the first row of its card.
	"band"     a table's group band (B2): 32 tall on Header Row, the chevron, the title in H1 and the count,
	           then the group's subtotals under the table's columns in Caption (Table.lua adds those).
	"section"  (default) the plain heading: Subtitle (16 Medium) and a note, a 1 px Rule along the bottom.

	local heading = Widget.Heading:New(parent, onClick, inset, "list")   -- the caller sets the width
	heading:SetText("Consumables", "3", "64s")    -- note and value are optional
	heading:SetExpanded(false)                     -- a folded heading's chevron points right

onClick (optional) makes it a folding heading. inset is the room before the chevron or title (12 when nil for list
and band, 0 for section).
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Heading = Widget.Register("Heading")

local CHEVRON_BOX = Widget.SPACE.s16
local CHEVRON_SIZE = 12
local NOTE_GAP = Widget.SPACE.s6

Widget.LIST_HEADING_HEIGHT = 36
Widget.BAND_HEIGHT = Widget.TABLE_ROW_HEIGHT

local HEIGHTS = { list = Widget.LIST_HEADING_HEIGHT, band = Widget.BAND_HEIGHT }

function Heading:MakeFrame(parent, onClick)
	return CreateFrame(onClick and "Button" or "Frame", nil, parent)
end

function Heading:Init(onClick, inset, style)
	style = style or "section"
	self.style = style
	local boxed = style ~= "section"
	inset = inset or (boxed and Widget.SPACE.s12 or 0)
	self:SetHeight(HEIGHTS[style] or Widget.FOLD_HEADER_HEIGHT)
	if style == "band" then
		Widget.SetFlat(self, COLORS.headerRow)
	end
	local titleX = inset
	if onClick and boxed then
		self.chevron = Widget.CreateChevron(self)
		self.chevron:SetSize(CHEVRON_SIZE, CHEVRON_SIZE)
		self.chevron:SetPoint("LEFT", inset + (CHEVRON_BOX - CHEVRON_SIZE) / 2, 0)
		titleX = inset + CHEVRON_BOX + Widget.SPACE.s6
	end
	self.titleX = titleX
	self.title = Widget.CreateText(self, boxed and "QuestCompletionGuideFontH1" or "QuestCompletionGuideFontSubtitle")
	self.title:SetPoint("LEFT", titleX, 0)
	Widget.SetTextColor(self.title, COLORS.text)
	self.note = Widget.CreateText(self, "QuestCompletionGuideFontSmall")
	self.value = Widget.CreateText(self, "QuestCompletionGuideFontBody", "RIGHT")
	self.value:SetPoint("RIGHT", -(boxed and Widget.SPACE.s10 or inset), 0)
	self.line = Widget.CreateTexture(self, "BORDER")
	self.line:SetPoint("BOTTOMLEFT", boxed and 0 or inset, 0)
	self.line:SetPoint("BOTTOMRIGHT", boxed and 0 or -inset, 0)
	self.line:SetHeight(Widget.LINE)
	Widget.SetColor(self.line, COLORS.rule)
	if onClick then
		if not boxed then
			self.chevron = Widget.CreateChevron(self)
			self.chevron:SetSize(CHEVRON_SIZE, CHEVRON_SIZE)
			self.chevron:SetPoint("RIGHT", -inset, 0)
		end
		Widget.SetColor(self.chevron, COLORS.accent)
		self:SetScript("OnClick", onClick)
		if style == "list" then
			local highlight = Widget.AddRowHighlight(self)
			highlight:ClearAllPoints()
			highlight:SetPoint("TOPLEFT")
			highlight:SetPoint("BOTTOMRIGHT", 0, Widget.LINE)
		end
	end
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
		if self.style == "section" then
			Widget.PointChevron(self.chevron, expanded and "up" or "down")
		else
			Widget.PointChevron(self.chevron, expanded and "down" or "right")
		end
	end
	if self.style == "list" then
		self.line:SetShown(expanded) -- a closed heading is its card's only row: the card's edge is enough
	end
end
