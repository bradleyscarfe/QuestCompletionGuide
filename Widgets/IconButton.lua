-- A copy of Quartermaster's Widgets/IconButton.lua, made by tools/sync_widgets.py: change it there.
--[[
IconButton: a button that shows an icon instead of a label. Plain (UI-22a): the icon alone in a 24 box, Text at rest
and Accent under the mouse (a row's X and pencil, Muted at rest); a header's (sort, bag bar, swap, close) and a dock
tab's are Accent at rest and Text under the mouse (MakeAccent).
Framed (UI-22): the Button build at 28 square (the stepper's up and down).

	local close = Widget.IconButton:New(header, Widget.CLOSE, onClick, "Close"):SetIconSize(12)
	local remove = Widget.IconButton:New(row, Widget.CLOSE, onClick, "Remove"):SetRestColor(Widget.COLORS.textMuted)
	local up = Widget.IconButton:New(stepper, "up", onClick):MakeFramed()
	Widget.PointChevron(Widget.IconButton:New(dialog, Widget.CHEVRON, onClick):MakeFramed():SetIconSize(12).icon, "left")

icon is a name in Media/Icons (Widget.SetIcon) or an image path. The setters return the button. tooltip (optional)
shows under the mouse. A row's own buttons keep the row lit while the mouse moves between them (Row.lua).
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local IconButton = Widget.Register("IconButton")
IconButton.frameType = "Button"

local BOX, ICON = 24, 16

local function Apply(self, colors)
	Widget.SetColor(self.icon, colors.icon)
end

function IconButton:Paint()
	if self.framed then
		Widget.PaintButton(self)
		return
	end
	local color = not self:IsEnabled() and COLORS.textDisabled or self.hovered and self.hoverColor or self.restColor
	Widget.FadeColors(self, { icon = color }, Apply)
end

local function ShowTooltip(self)
	if self.tooltip then
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(self.tooltip, 1, 1, 1)
		GameTooltip:Show()
	end
end

-- Leaving a row's button for the row keeps the row lit; leaving both lets it go dark.
local function OnLeave(self)
	GameTooltip:Hide()
	local row = self:GetParent()
	if row.UpdateColor then
		row.hovered = row:IsMouseOver()
		row:UpdateColor()
	end
end

function IconButton:Init(icon, onClick, tooltip)
	self:SetSize(BOX, BOX)
	self.icon = Widget.CreateTexture(self, "ARTWORK")
	if Widget.HasIcon(icon) then
		Widget.SetIcon(self.icon, icon)
	else
		self.icon:SetTexture(icon)
	end
	self.icon:SetSize(ICON, ICON)
	self.icon:SetPoint("CENTER")
	self.restColor, self.hoverColor, self.tooltip = COLORS.text, COLORS.accent, tooltip
	self:SetScript("OnClick", onClick)
	Widget.PaintOnStateChange(self)
	self:HookScript("OnEnter", ShowTooltip)
	self:HookScript("OnLeave", OnLeave)
	self:Paint()
end

-- Changes the icon (a name in Media/Icons or an image path) and, optionally, the tooltip.
function IconButton:SetIcon(icon, tooltip)
	if Widget.HasIcon(icon) then
		Widget.SetIcon(self.icon, icon)
	else
		self.icon:SetTexture(icon)
	end
	self.tooltip = tooltip or self.tooltip
	return self
end

function IconButton:SetIconSize(size)
	self.icon:SetSize(size, size)
	return self
end

function IconButton:SetRestColor(color)
	self.restColor = color
	self:Paint()
	return self
end

-- Accent at rest, Text under the mouse: the title bar's icons.
function IconButton:MakeAccent()
	self.restColor, self.hoverColor = COLORS.accent, COLORS.text
	self:Paint()
	return self
end

function IconButton:MakeFramed()
	self.framed = true
	self:SetSize(Widget.BUTTON_HEIGHT, Widget.BUTTON_HEIGHT)
	Widget.AddButtonLook(self)
	self:Paint()
	return self
end
