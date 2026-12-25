--[[
IconButton: a button that is only an icon, 20 in a box of 32.

	local button = Widget.IconButton:New(parent, "general", onClick, "Settings")   -- the tooltip: its text, or function(tip)
	button:SetIcon("skip")

It stands 4 from the next one.
]]

local QM = select(2, ...).UI
local type = type
local Widget = QM.Widget
local COLORS = Widget.COLORS
local IconButton = Widget.Register("IconButton")
IconButton.frameType = "Button"

Widget.ICON_BUTTON_GAP = Widget.SPACE.s4

local function Apply(self, colors)
	Widget.PaintSlices(self.fill, colors.fill)
	Widget.SetColor(self.icon, colors.icon)
end

function IconButton:Paint()
	local color = COLORS.onSurfaceVariant
	if not self:IsEnabled() then
		color = Widget.WithAlpha(COLORS.onSurface, Widget.OPACITY.off)
	end
	Widget.FadeColors(self, { icon = color,
		fill = Widget.WithAlpha(color, self:IsEnabled() and Widget.StateAmount(self) or 0) }, Apply)
end

local function ShowTip(self)
	if not self.tooltip then
		return
	end
	Widget.Tip:Start(self)
	if type(self.tooltip) == "function" then
		self.tooltip(Widget.Tip)
	else
		Widget.Tip:Title(self.tooltip)
	end
	Widget.Tip:Show()
end

function IconButton:Init(icon, onClick, tooltip)
	self:SetSize(Widget.CONTROL_HEIGHT, Widget.CONTROL_HEIGHT)
	self.fill = Widget.AddRound(self, "BACKGROUND", 0, Widget.RADIUS.button)
	self.icon = Widget.CreateIcon(self, icon)
	self.icon:SetPoint("CENTER")
	self.tooltip = tooltip
	self:SetScript("OnClick", onClick)
	Widget.PaintOnStateChange(self)
	self:HookScript("OnEnter", ShowTip)
	self:HookScript("OnLeave", Widget.HideTip)
	self:Paint()
end

function IconButton:SetIcon(icon)
	Widget.SetIcon(self.icon, icon)
end
