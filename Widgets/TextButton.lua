-- A copy of Quartermaster's Widgets/TextButton.lua, made by tools/sync_widgets.py: change it there.
--[[
TextButton: a text with no box, for small secondary actions (UI-21: Max, Full Scan, Scan Again). Text at rest, Accent
under the mouse, Disabled when it can't be used. Tab.lua is built on it.

	local max = Widget.TextButton:New(parent, "Max", nil, onClick)   -- as wide as its text (width optional)
	max:SetLabel("Stop")                                              -- a new text, and the width that fits it
]]

local QM = select(2, ...).UI
local ceil = math.ceil
local Widget = QM.Widget
local COLORS = Widget.COLORS
local TextButton = Widget.Register("TextButton")
TextButton.frameType = "Button"

local function Apply(self, colors)
	Widget.SetTextColor(self.label, colors.label)
end

function TextButton:Paint()
	local color = not self:IsEnabled() and COLORS.textDisabled or self.hovered and COLORS.accent or COLORS.text
	Widget.FadeColors(self, { label = color }, Apply)
end

function TextButton:Init(text, width, onClick, height)
	self:SetHeight(height or Widget.BUTTON_HEIGHT)
	self.label = self:CreateFontString(nil, "OVERLAY", "QuestCompletionGuideFontBody")
	self.label:SetPoint("CENTER")
	self:SetFontString(self.label)
	self.fixedWidth = width
	self:SetLabel(text)
	self:SetScript("OnClick", onClick)
	Widget.PaintOnStateChange(self)
	self:Paint()
end

-- Changes the text and refits the width (on the 4 grid).
function TextButton:SetLabel(text)
	self:SetText(text)
	self:SetWidth(self.fixedWidth or ceil(self.label:GetStringWidth() / 2) * 2)
end
