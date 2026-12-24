-- A copy of Quartermaster's Widgets/NavItem.lua, made by tools/sync_widgets.py: change it there.
--[[
NavItem: a row of a side menu: plain text, NAV_ITEM_HEIGHT (32) tall, its label (and optional icon)
NAV_ITEM_PAD (6) in; the chosen row gets a round (radius 4) Selected blue that fades out to the right and an Accent label, a hovered one the
Hover fill. Side menus are never cards: rows NAV_ITEM_GAP (2) apart, NAV_MENU_PAD (6) from the menu's sides.

	local item = Widget.NavItem:New(menu, width, "General", "general", function(item) ... end)
	item:SetPoint("TOPLEFT", Widget.NAV_MENU_PAD, -y)
	item:SetSelected(true)
	y = y + Widget.NAV_ITEM_STEP
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local NavItem = Widget.Register("NavItem")
NavItem.frameType = "Button"

Widget.NAV_ITEM_HEIGHT = Widget.SPACE.s32
Widget.NAV_ITEM_GAP = Widget.SPACE.s2
Widget.NAV_ITEM_STEP = Widget.NAV_ITEM_HEIGHT + Widget.NAV_ITEM_GAP
Widget.NAV_ITEM_PAD = Widget.SPACE.s6
Widget.NAV_MENU_PAD = Widget.SPACE.s6
local ICON_SIZE = 20

function NavItem:Init(width, label, icon, onClick)
	self:SetSize(width, Widget.NAV_ITEM_HEIGHT)
	self.face = Widget.AddRound(self, "BACKGROUND", 0, Widget.SMALL_RADIUS)
	if icon then
		self.icon = Widget.CreateTexture(self, "ARTWORK")
		self.icon:SetSize(ICON_SIZE, ICON_SIZE)
		self.icon:SetPoint("LEFT", Widget.NAV_ITEM_PAD, 0)
		Widget.SetIcon(self.icon, icon)
	end
	self.label = Widget.CreateText(self, "TheQuestOneFontBody", "LEFT")
	if self.icon then
		self.label:SetPoint("LEFT", self.icon, "RIGHT", Widget.SPACE.s6, 0)
	else
		self.label:SetPoint("LEFT", Widget.NAV_ITEM_PAD, 0)
	end
	self.label:SetPoint("RIGHT", -Widget.NAV_ITEM_PAD, 0)
	self.label:SetText(label or "")
	self.onClick = onClick
	self:SetScript("OnClick", function(item)
		if item.onClick then
			item.onClick(item)
		end
	end)
	self:SetScript("OnEnter", function(item)
		item.hovered = true
		item:Paint()
	end)
	self:SetScript("OnLeave", function(item)
		item.hovered = false
		item:Paint()
	end)
	self:Paint()
end

function NavItem:SetLabel(text)
	self.label:SetText(text or "")
end

function NavItem:SetSelected(selected)
	self.selected = selected and true or false
	self:Paint()
end

function NavItem:Paint()
	local fill = self.selected and COLORS.selected or self.hovered and COLORS.hover
	Widget.ShowSlices(self.face, fill and true or false) -- fill is false (not nil) once the mouse has left
	if fill then
		Widget.PaintSlices(self.face, fill, self.selected and COLORS.selectedEnd or nil, true)
	end
	local color = self.selected and COLORS.accent or self.hovered and COLORS.text or COLORS.textMuted
	Widget.SetTextColor(self.label, color)
	if self.icon then
		Widget.SetColor(self.icon, color)
	end
end
