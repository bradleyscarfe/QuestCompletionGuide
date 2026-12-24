-- A copy of Quartermaster's Widgets/Menu.lua, made by tools/sync_widgets.py: change it there.
--[[
Menu: the one popup menu look, used by every menu and dropdown list: Fill
inside a round 1 px Card Border, the popup shadow, 4 padding, closed by a click anywhere outside it. Each line is a Menu Item: 24
tall, 10 in from each side, round, Hover under the mouse, and an Accent tick at the right on the chosen line.

	local menu = Widget.Menu:New(parent, width, keep)
	menu:SetItems({
		{ title = "Linen Cloth" },                                   -- an H2 title line (Accent, can't be clicked)
		{ text = "Favourite", checked = true, onClick = function(info, item) ... end },
		{ separator = true },                                        -- a 1 px Rule across the menu
		{ text = "Delete", danger = true, onClick = ... },           -- Danger text
		{ text = "Later", disabled = true },
	})
	menu:Open(anchor, "BOTTOMRIGHT")   -- under the anchor, its right edges lined up ("BOTTOMLEFT": left edges)
	menu:Toggle(anchor, side, items)   -- the same, or closes it when it is open from that anchor
	menu:OpenAtCursor(items)           -- a right-click menu at the mouse

A click on an item closes the menu (keepOpen = true on the item keeps it open, for ticks you set several of).
keep (optional) lists frames a click on which leaves the menu alone: the button that opened it, so that button can
close it again as a toggle. Widget.CreateMenuItem(menu) makes one line for menus that lay out their own (Dropdown).
]]

local QM = select(2, ...).UI
local ipairs, max = ipairs, math.max
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Menu = Widget.Register("Menu")

Widget.MENU_ROW = Widget.SPACE.s24 -- a Menu Item
Widget.MENU_PAD = Widget.SPACE.s4 -- the items sit this far inside the menu's outline
local ITEM_PAD = Widget.SPACE.s10
local TICK_SIZE = 12
local SEPARATOR = 5 -- a separator line's height: the rule in the middle

local function PaintItem(item)
	local lit = item.hovered and item:IsEnabled() and not item.isTitle
	Widget.ShowSlices(item.face, lit and true or false)
end

local function OnItemEnter(item)
	item.hovered = true
	item:Paint()
	if item.OnHover then
		item:OnHover()
	end
end

local function OnItemLeave(item)
	item.hovered = false
	item:Paint()
	GameTooltip:Hide()
end

-- One Menu Item on `menu`: item.text (the label), item.tick (the Accent tick, hidden), item.note (Muted, right).
function Widget.CreateMenuItem(menu)
	local item = CreateFrame("Button", nil, menu)
	item:SetHeight(Widget.MENU_ROW)
	item.face = Widget.AddRound(item, "BACKGROUND", 0, Widget.SMALL_RADIUS)
	Widget.PaintSlices(item.face, COLORS.hover)
	Widget.ShowSlices(item.face, false)
	item.text = Widget.CreateText(item, "TheQuestOneFontBody")
	item.text:SetPoint("LEFT", ITEM_PAD, 0)
	item.text:SetPoint("RIGHT", -(ITEM_PAD + TICK_SIZE + Widget.SPACE.s6), 0)
	item.tick = Widget.CreateTexture(item, "OVERLAY", 0, Widget.CHECK)
	item.tick:SetSize(TICK_SIZE, TICK_SIZE)
	item.tick:SetPoint("RIGHT", -ITEM_PAD, 0)
	Widget.SetColor(item.tick, COLORS.accent)
	item.tick:Hide()
	item.note = Widget.CreateText(item, "TheQuestOneFontSmall", "RIGHT")
	item.note:SetPoint("RIGHT", -ITEM_PAD, 0)
	item:SetScript("OnEnter", OnItemEnter)
	item:SetScript("OnLeave", OnItemLeave)
	item.Paint = PaintItem
	return item
end

function Menu:Init(width, keep)
	self:SetWidth(width)
	self:SetFrameStrata("DIALOG")
	self:EnableMouse(true)
	Widget.SetPopup(self) -- Fill in a round 1 px Card Border, with the popup shadow
	self.items, self.separators = {}, {}
	self:Hide()
	Widget.HideOnClickOutside(self, keep)
end

local function OnItemClick(item)
	local info = item.info
	local menu = item:GetParent()
	if not info.keepOpen then
		menu:Hide()
	end
	if info.onClick then
		info.onClick(info, item)
	end
	if info.keepOpen and menu:IsShown() and menu.itemList then
		menu:SetItems(menu.itemList) -- show the new ticks
	end
end

-- Fills the menu with `items` (see the top of the file) and sizes it to them.
function Menu:SetItems(items)
	self.itemList = items
	local y, used, separators = Widget.MENU_PAD, 0, 0
	for _, info in ipairs(items) do
		if info.separator then
			separators = separators + 1
			local line = self.separators[separators]
			if not line then
				line = Widget.CreateTexture(self, "ARTWORK")
				line:SetHeight(Widget.LINE)
				Widget.SetColor(line, COLORS.rule)
				self.separators[separators] = line
			end
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", Widget.MENU_PAD, -(y + 2))
			line:SetPoint("TOPRIGHT", -Widget.MENU_PAD, -(y + 2))
			line:Show()
			y = y + SEPARATOR
		else
			used = used + 1
			local item = self.items[used]
			if not item then
				item = Widget.CreateMenuItem(self)
				item:SetScript("OnClick", OnItemClick)
				self.items[used] = item
			end
			item.info, item.isTitle = info, info.title ~= nil
			item:ClearAllPoints()
			item:SetPoint("TOPLEFT", Widget.MENU_PAD, -y)
			item:SetPoint("RIGHT", self, "RIGHT", -Widget.MENU_PAD, 0)
			item.text:SetFontObject(info.title and "TheQuestOneFontH2" or "TheQuestOneFontBody") -- titles are H2
			item.text:SetText(info.title or info.text or "")
			local color = info.title and COLORS.accent or info.disabled and COLORS.textDisabled
				or info.danger and COLORS.danger or COLORS.text
			Widget.SetTextColor(item.text, color)
			item.tick:SetShown(info.checked == true)
			item.note:SetText(info.note or "")
			item:EnableMouse(not info.title)
			item:SetEnabled(not info.disabled)
			item.hovered = false
			item:Paint()
			item:Show()
			y = y + Widget.MENU_ROW
		end
	end
	for i = used + 1, #self.items do
		self.items[i]:Hide()
	end
	for i = separators + 1, #self.separators do
		self.separators[i]:Hide()
	end
	self:SetHeight(max(y + Widget.MENU_PAD, 2 * Widget.MENU_PAD + Widget.MENU_ROW))
end

-- Shows the menu 4 under `anchor`. side "BOTTOMRIGHT" lines up the right edges, otherwise the left edges.
function Menu:Open(anchor, side)
	self:ClearAllPoints()
	if side == "BOTTOMRIGHT" then
		self:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -Widget.MENU_PAD)
	else
		self:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -Widget.MENU_PAD)
	end
	self:Show()
end

-- Shows the menu with its top left corner at the mouse (a right-click menu), kept on the screen.
function Menu:OpenAtCursor(items)
	if items then
		self:SetItems(items)
	end
	local x, y = GetCursorPosition()
	local scale = self:GetEffectiveScale()
	self.anchor = nil
	self:SetClampedToScreen(true)
	self:ClearAllPoints()
	self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
	self:Show()
end

-- Opens the menu, or closes it when it is already open from the same anchor (a toolbar button's toggle).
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
