--[[
Menu: what opens under a button or a field: lines of 32 in a thin outline, closed by a click anywhere outside it.

	local menu = Widget.Menu:New(parent, Widget.MENU_WIDTH, { keep = { button }, maxRows = 13 })
	menu:SetItems({
		{ title = "Also show" },                                     -- a quiet line over the ones under it
		{ text = "Completed", check = true, onClick = function(item) ... end },   -- a check box: the menu stays open
		{ separator = true },
		{ text = "All zones", selected = true, onClick = ... },      -- the chosen one, with a check at its end
		{ text = "Kalimdor", items = function() return { ... } end },   -- opens these in a second column beside it
	})
	menu:Open(anchor, "BOTTOMRIGHT")   -- under the anchor, its right edges lined up ("BOTTOMLEFT": the left ones)
	menu:Toggle(anchor, side, items)   -- the same, or closes it when it is open from that anchor

keep: what a click on leaves the menu open: the button that opens it, which closes it itself. maxRows: a column with more
lines than this scrolls. An item with a check box changes its own `check` and is drawn again after its onClick.
]]

local QM = select(2, ...).UI
local ipairs, max, min, type = ipairs, math.max, math.min, type
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Menu = Widget.Register("Menu")

Widget.MENU_WIDTH, Widget.MENU_WIDE = 216, 280
local ROW, PAD, ITEM_PAD, WORD_GAP = 32, Widget.SPACE.s4 + Widget.LINE, Widget.SPACE.s12, Widget.SPACE.s8
local DIVIDER, DIVIDER_INSET = 9, Widget.SPACE.s8 -- 4 over and under the line
local COLUMN_GAP, OFF = Widget.SPACE.s24, Widget.SPACE.s4
local CHECK = 18

---------------------------------------------------------------------------------------------------------------------
-- One line
---------------------------------------------------------------------------------------------------------------------

local function ApplyItem(item, colors)
	Widget.PaintSlices(item.fill, colors.fill)
	Widget.SetTextColor(item.text, colors.content)
	Widget.SetColor(item.mark, colors.mark)
end

local function PaintItem(item)
	local info = item.info
	if not info then
		return
	end
	local content = info.selected and COLORS.onSecondaryContainer or info.title and COLORS.onSurfaceVariant or COLORS.onSurface
	local fill = info.selected and COLORS.secondaryContainer or Widget.WithAlpha(content, 0)
	local amount = Widget.StateAmount(item)
	if item.open and amount == 0 then
		amount = Widget.OPACITY.hover -- its column is the one beside it
	end
	Widget.FadeColors(item, { content = content, fill = Widget.Lit(fill, content, amount),
		mark = info.selected and content or COLORS.onSurfaceVariant }, ApplyItem)
end

local function OnItemEnter(item)
	item.hovered = true
	item:Paint()
	if item.column == 1 then
		item.menu:OpenColumn(item.info)
	end
end

local function OnItemClick(item)
	local info, menu = item.info, item.menu
	if info.items then
		return
	end
	if info.check == nil then
		menu:Hide()
		info.onClick(info)
	else
		info.check = not info.check
		info.onClick(info)
		menu:Refresh()
	end
end

local function CreateItem(menu, column)
	local item = CreateFrame("Button", nil, column)
	item:SetHeight(ROW)
	item.menu, item.column = menu, column.number
	item.fill = Widget.AddRound(item, "BACKGROUND", 0, Widget.RADIUS.menu)
	item.text = Widget.CreateText(item)
	item.mark = Widget.CreateIcon(item)
	item.mark:SetPoint("RIGHT", -ITEM_PAD, 0)
	item.Paint = PaintItem
	Widget.PaintOnStateChange(item)
	item:SetScript("OnEnter", OnItemEnter)
	item:SetScript("OnClick", OnItemClick)
	return item
end

local function FillItem(item, info)
	if item.info ~= info then
		Widget.ForgetColors(item)
	end
	item.info = info
	local x, right = ITEM_PAD, ITEM_PAD
	if info.check ~= nil and not item.check then
		item.check = Widget.CreateCheck(item)
		item.check:SetPoint("LEFT", ITEM_PAD, 0)
	end
	if item.check then
		item.check:SetShown(info.check ~= nil)
		item.check:SetOn(info.check == true)
	end
	if info.check ~= nil then
		x = x + CHECK + WORD_GAP
	end
	item.mark:SetShown(info.selected or info.items ~= nil)
	if info.selected or info.items then
		Widget.SetIcon(item.mark, info.items and "right" or "check")
		right = right + Widget.ICON_SIZE + WORD_GAP
	end
	item.text:SetFontObject(info.title and "TheQuestOneFontLabel" or "TheQuestOneFontBody")
	item.text:SetPoint("LEFT", x, 0)
	item.text:SetPoint("RIGHT", -right, 0)
	item.text:SetText(info.title or info.text)
	item.open = info.items ~= nil and item.menu.openItem == info
	item:EnableMouse(not info.title)
	item:Paint()
end

---------------------------------------------------------------------------------------------------------------------
-- A column of them
---------------------------------------------------------------------------------------------------------------------

local function HeightOf(info)
	return info.separator and DIVIDER or ROW
end

-- Fills a column from the entry after its offset, as far as its room goes. Returns how tall it is.
local function FillColumn(column)
	local y, items, dividers, list = 0, 0, 0, column.list
	for i = column.offset + 1, #list do
		local info = list[i]
		if y + HeightOf(info) > column.room then
			break
		end
		if info.separator then
			dividers = dividers + 1
			local line = column.dividers[dividers]
			if not line then
				line = Widget.CreateTexture(column, "ARTWORK")
				line:SetHeight(Widget.LINE)
				Widget.SetColor(line, COLORS.outlineVariant)
				column.dividers[dividers] = line
			end
			line:SetPoint("TOPLEFT", DIVIDER_INSET, -(y + 4))
			line:SetPoint("RIGHT", -DIVIDER_INSET, 0)
			line:Show()
		else
			items = items + 1
			local item = column.items[items]
			if not item then
				item = CreateItem(column.menu, column)
				column.items[items] = item
			end
			item:SetPoint("TOPLEFT", 0, -y)
			item:SetWidth(column:GetWidth())
			FillItem(item, info)
			item:Show()
		end
		y = y + HeightOf(info)
	end
	for i = items + 1, #column.items do
		column.items[i]:Hide()
	end
	for i = dividers + 1, #column.dividers do
		column.dividers[i]:Hide()
	end
	return y
end

local function MaxOffset(column)
	local used = 0
	for i = #column.list, 1, -1 do
		used = used + HeightOf(column.list[i])
		if used > column.room then
			return i
		end
	end
	return 0
end

local function DrawColumn(column)
	local last = MaxOffset(column)
	column.offset = min(column.offset, last)
	local height = FillColumn(column)
	column:SetHeight(max(height, ROW))
	column.bar:Update(column.offset, last, #column.items > 0 and height / (height + last * ROW) or 1)
	return height
end

-- Scrolled so that the chosen one shows.
local function ToSelected(column)
	column.offset = 0
	for i, info in ipairs(column.list) do
		if info.selected then
			local used = 0
			for at = i, 1, -1 do
				used = used + HeightOf(column.list[at])
				if used > column.room then
					column.offset = at
					return
				end
			end
		end
	end
end

local function CreateColumn(menu, number, width, room)
	local column = CreateFrame("Frame", nil, menu)
	column.menu, column.number, column.room = menu, number, room
	column.list, column.offset, column.items, column.dividers = {}, 0, {}, {}
	column:SetWidth(width)
	column.bar = Widget.CreateScrollBar(column, PAD - Widget.LINE)
	column:EnableMouseWheel(true)
	column:SetScript("OnMouseWheel", function(self, delta)
		self.offset = max(self.offset - delta, 0)
		DrawColumn(self)
	end)
	return column
end

---------------------------------------------------------------------------------------------------------------------

function Menu:Init(width, opts)
	self.width, self.room = width - 2 * PAD, (opts.maxRows or 20) * ROW
	self:SetFrameStrata("DIALOG")
	self:SetClampedToScreen(true)
	self:EnableMouse(true)
	Widget.AddPanel(self, Widget.RADIUS.list, COLORS.surfaceContainer)
	self.first = CreateColumn(self, 1, self.width, self.room)
	self.first:SetPoint("TOPLEFT", PAD, -PAD)
	self:SetWidth(width)
	self:Hide()
	Widget.HideOnClickOutside(self, opts.keep)
end

-- Sizes the menu to its columns. One with a second column is as tall as maxRows, whatever that column has.
local function Fit(self)
	local height = DrawColumn(self.first)
	local two = self.second and self.second:IsShown()
	if two then
		DrawColumn(self.second)
		height = self.room
	end
	self:SetSize(2 * PAD + (two and self.columnWidth * 2 + COLUMN_GAP or self.width), height + 2 * PAD)
end

function Menu:SetItems(items)
	self.first.list, self.openItem = items, nil
	ToSelected(self.first)
	local open
	for _, info in ipairs(items) do
		if info.items and (info.open or not open) then
			open = info
		end
	end
	if open then
		if not self.second then
			self.columnWidth = Widget.MENU_WIDTH
			self.first:SetWidth(self.columnWidth)
			self.second = CreateColumn(self, 2, self.columnWidth, self.room)
			self.second:SetPoint("TOPLEFT", self.first, "TOPRIGHT", COLUMN_GAP, 0)
		end
		self:OpenColumn(open)
	end
	if self.second then
		self.second:SetShown(open ~= nil)
	end
	Fit(self)
end

-- Shows what an item of the first column has, in the second.
function Menu:OpenColumn(info)
	if not info.items or self.openItem == info then
		return
	end
	self.openItem = info
	self.second.list = type(info.items) == "function" and info.items() or info.items
	ToSelected(self.second)
	Fit(self)
end

function Menu:Refresh()
	if self:IsShown() then
		Fit(self)
	end
end

function Menu:Open(anchor, side)
	self:ClearAllPoints()
	if side == "BOTTOMRIGHT" then
		self:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -OFF)
	else
		self:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -OFF)
	end
	self:Show()
end

function Menu:Toggle(anchor, side, items)
	if self:IsShown() and self.anchor == anchor then
		self:Hide()
		return
	end
	self.anchor = anchor
	Widget.KeepPopupFor(self, anchor)
	if items then
		self:SetItems(items)
	end
	self:Open(anchor, side)
end
