--[[
NavItem: a line of the menu at the left of a window (Window's `rail`): 40 tall, an icon and a word.

	local item = Widget.NavItem:New(window.rail, "Automation", "automation", function() ... end)
	item:SetSelected(true)
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local NavItem = Widget.Register("NavItem")
NavItem.frameType = "Button"

local HEIGHT, PAD, GAP = 40, Widget.SPACE.s12, Widget.SPACE.s8

local function Apply(self, colors)
	Widget.PaintSlices(self.fill, colors.fill)
	Widget.SetTextColor(self.label, colors.content)
	Widget.SetColor(self.icon, colors.content)
end

function NavItem:Paint()
	local content = self.selected and COLORS.onSecondaryContainer or COLORS.onSurfaceVariant
	local fill = self.selected and COLORS.secondaryContainer or COLORS.surface
	Widget.FadeColors(self, { content = content, fill = Widget.Lit(fill, content, Widget.StateAmount(self)) }, Apply)
end

function NavItem:Init(label, icon, onClick)
	self:SetHeight(HEIGHT)
	self.fill = Widget.AddRound(self, "BACKGROUND", 0, Widget.RADIUS.button)
	self.icon = Widget.CreateIcon(self, icon)
	self.icon:SetPoint("LEFT", PAD, 0)
	self.label = Widget.CreateText(self, "TheQuestOneFontLabel")
	self.label:SetPoint("LEFT", PAD + Widget.ICON_SIZE + GAP, 0)
	self.label:SetText(label)
	self:SetScript("OnClick", onClick)
	Widget.PaintOnStateChange(self)
	self:Paint()
end

function NavItem:SetSelected(selected)
	self.selected = selected and true or false
	self:Paint()
end
