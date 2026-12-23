-- A copy of Quartermaster's Widgets/EmptyState.lua, made by tools/sync_widgets.py: change it there.
--[[
EmptyState: what a list, table or window shows when it has nothing (Figma "Empty State"): a Body Medium title and a
Caption hint under it, centred, 40 down from the top of the area it stands in.

	local empty = Widget.EmptyState:New(parent)    -- placed over the area: TOP of the parent's area, 40 down
	empty:SetText("Your inbox is empty", "New mail shows up here when you open a mailbox.")
	empty:SetShown(#entries == 0)
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local EmptyState = Widget.Register("EmptyState")

EmptyState.TOP = Widget.SPACE.s40

function EmptyState:Init()
	self:SetSize(360, 40)
	self.title = Widget.CreateText(self, "QuestCompletionGuideFontBodyMedium", "CENTER")
	self.title:SetPoint("TOP")
	self.title:SetPoint("LEFT")
	self.title:SetPoint("RIGHT")
	self.note = Widget.CreateText(self, "QuestCompletionGuideFontSmall", "CENTER")
	self.note:SetPoint("TOP", self.title, "BOTTOM", 0, -Widget.SPACE.s2)
	self.note:SetPoint("LEFT")
	self.note:SetPoint("RIGHT")
	self.note:SetWordWrap(true)
	Widget.SetTextColor(self.note, COLORS.textMuted)
	self:SetPoint("TOP", self:GetParent(), "TOP", 0, -EmptyState.TOP)
	self:Hide()
end

function EmptyState:SetText(title, note)
	self.title:SetText(title or "")
	self.note:SetText(note or "")
end
