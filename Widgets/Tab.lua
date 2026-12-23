-- A copy of Quartermaster's Widgets/Tab.lua, made by tools/sync_widgets.py: change it there.
--[[
Tab: a TextButton that is one of a set (UI-25a): Muted at rest, Text under the mouse, and Text with a short 2
tan underline while selected. A window's header tabs are made by Window:SetTabs; tabs inside a
window's content are made here and placed with Widget.PlaceTabs.

	local tab = Widget.Tab:New(parent, "Search", onClick)
	tab:SetSelected(true)
	Widget.PlaceTabs({ tab, other })   -- left to right, 12 apart; hidden tabs take no room
]]

local QM = select(2, ...).UI
local ipairs = ipairs
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Tab = Widget.Register("Tab", "TextButton")

local function Apply(self, colors)
	Widget.SetTextColor(self.label, colors.label)
end

function Tab:Paint()
	local color = (self.selected or self.hovered) and COLORS.text or COLORS.textMuted
	Widget.FadeColors(self, { label = color }, Apply)
end

function Tab:Init(text, onClick)
	self.line = Widget.CreateTexture(self, "ARTWORK")
	self.line:SetHeight(Widget.TAB_LINE)
	Widget.SetAccentGradient(self.line, "HORIZONTAL") -- the tan gradient, left to right
	Widget.TextButton.Init(self, text, nil, onClick, Widget.TAB_HEIGHT)
	self.line:SetPoint("TOPLEFT", self.label, "BOTTOMLEFT", -4, -4)
	self.line:SetPoint("TOPRIGHT", self.label, "BOTTOMRIGHT", 4, -4)
	self:SetSelected(false)
end

function Tab:SetSelected(selected)
	self.selected = selected
	self.line:SetShown(selected)
	self.label:SetFontObject(selected and "QuestCompletionGuideFontBodyMedium" or "QuestCompletionGuideFontBody") -- Figma: the active tab is Medium
	self:Paint()
end

function Widget.PlaceTabs(tabs)
	local x = 0
	for _, tab in ipairs(tabs) do
		if tab:IsShown() then
			tab:ClearAllPoints()
			tab:SetPoint("TOPLEFT", x, 0)
			x = x + tab:GetWidth() + Widget.GAP
		end
	end
end
