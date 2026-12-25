--[[
Items: a short list that is all on show: lines 2 apart that together are one round card. Each has words, a small line under
them if you like, and perhaps an icon at the left and a control or a few words at the right.

	local items = Widget.Items:New(parent, width)
	local item = items:Add({ title = "Compass", note = "At the top of the screen.", control = switch, onClick = fn })
	items:Add({ icon = "map", large = true, title = ..., note = ... })    -- 20, or 40 at the top beside the words
	item:SetWords("Duskwood", "67 quests around your level")
	item:SetEnd("Best for you", true)          -- true: not quiet
	item.selected = true   item:Paint()
	items:Layout()                             -- after showing, hiding or changing some: places them, and sets the height

What stands over a list: Widget.CreateTitle(parent), title:SetText("Rares", "3"): its name and a small note, 8 above.
]]

local QM = select(2, ...).UI
local ipairs, max = ipairs, math.max
local Widget = QM.Widget
local Items = Widget.Register("Items")

local PAD, PAD_Y, GAP, BETWEEN = Widget.PAD, Widget.SPACE.s8, Widget.SPACE.s12, Widget.SPACE.s2
local LINE = 20 -- a line of words
local CONTROL = 48 -- at least, with a control

local function PaintContent(item, content, quiet)
	Widget.SetTextColor(item.title, content)
	Widget.SetTextColor(item.note, quiet)
	Widget.SetTextColor(item.side, item.sideLoud and content or quiet)
	if item.icon then
		Widget.SetColor(item.icon, quiet)
	end
end

local function SetWords(item, title, note)
	item.title:SetText(title)
	item.note:SetText(note or "")
end

local function SetEnd(item, text, loud)
	item.side:SetText(text or "")
	item.sideLoud = loud
	item:PaintContent(Widget.RowColors(item))
end

function Items:Init(width)
	self:SetSize(width, 1)
	self.items = {}
end

function Items:Add(opts)
	local item = CreateFrame("Button", nil, self)
	item:SetWidth(self:GetWidth())
	local x, right = PAD, PAD
	if opts.icon then
		local size = opts.large and Widget.LARGE_ICON_SIZE or Widget.ICON_SIZE
		item.icon = Widget.CreateIcon(item, opts.icon, size)
		if opts.large then
			item.icon:SetPoint("TOPLEFT", x, -PAD_Y)
		else
			item.icon:SetPoint("LEFT", x, 0)
		end
		x = x + size + GAP
	end
	if opts.control then
		opts.control:SetParent(item)
		opts.control:SetPoint("RIGHT", -PAD, 0)
		right = right + opts.control:GetWidth() + GAP
		item.control = opts.control
	end
	item.side = Widget.CreateText(item, nil, "RIGHT")
	item.side:SetPoint("RIGHT", -right, 0)
	item.words = CreateFrame("Frame", nil, item)
	item.words:SetPoint(opts.large and "TOPLEFT" or "LEFT", x, opts.large and -PAD_Y or 0)
	item.words:SetWidth(self:GetWidth() - x - right)
	item.title = Widget.CreateText(item)
	item.title:SetPoint("TOPLEFT", item.words, "TOPLEFT", 0, -3)
	item.note = Widget.Wrap(Widget.CreateText(item, "TheQuestOneFontSmall"), "TheQuestOneFontSmall")
	item.note:SetPoint("TOPLEFT", item.words, "TOPLEFT", 0, -(LINE + 2))
	item.note:SetWidth(self:GetWidth() - x - right)
	item.least = opts.control and CONTROL or 0
	item.SetWords, item.SetEnd, item.PaintContent = SetWords, SetEnd, PaintContent
	Widget.MakeRow(item, opts.onClick)
	item:SetWords(opts.title, opts.note)
	self.items[#self.items + 1] = item
	return item
end

function Items:Layout()
	local shown, y = {}, 0
	for _, item in ipairs(self.items) do
		if item:IsShown() then
			shown[#shown + 1] = item
		end
	end
	for i, item in ipairs(shown) do
		local note = item.note:GetText()
		local words = LINE + (note and note ~= "" and Widget.TextHeight(item.note) or 0)
		item.words:SetHeight(words)
		item:SetHeight(max(words + 2 * PAD_Y, item.least))
		item:ClearAllPoints()
		item:SetPoint("TOPLEFT", 0, -y)
		item:SetEnds(i == 1, i == #shown)
		y = y + item:GetHeight() + BETWEEN
	end
	self:SetHeight(max(1, y - BETWEEN))
end

---------------------------------------------------------------------------------------------------------------------
-- What stands over a list
---------------------------------------------------------------------------------------------------------------------

Widget.TITLE_HEIGHT, Widget.TITLE_GAP = 24, Widget.SPACE.s8
Widget.BLOCK_GAP = Widget.SPACE.s16 -- between one list and the next one's title

local function SetTitle(title, text, note)
	title.name:SetText(text)
	title.note:SetText(note or "")
end

function Widget.CreateTitle(parent)
	local title = CreateFrame("Frame", nil, parent)
	title:SetHeight(Widget.TITLE_HEIGHT)
	title.name = Widget.CreateText(title, "TheQuestOneFontTitle")
	title.name:SetPoint("LEFT")
	title.note = Widget.CreateText(title, "TheQuestOneFontSmall")
	title.note:SetPoint("LEFT", title.name, "RIGHT", Widget.SPACE.s8, 0)
	title.SetText = SetTitle
	return title
end
