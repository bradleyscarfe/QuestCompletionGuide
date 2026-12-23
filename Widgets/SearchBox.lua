-- A copy of Quartermaster's Widgets/SearchBox.lua, made by tools/sync_widgets.py: change it there.
--[[
SearchBox: an EditBox with "Search" in it while it is empty and an X at the right (once there is text) that empties it.

	local search = Widget.SearchBox:New(parent, width, height, function(text, typed) ... end, "Item name")
	-- the last argument (optional) is the text shown while it is empty ("Search" when nil)
	search.holder:SetPoint("TOPLEFT", 16, -48)
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local SearchBox = Widget.Register("SearchBox", "EditBox")

local function Clear(button)
	local box = button:GetParent().box
	box:SetText("")
	box:ClearFocus()
end

function SearchBox:Init(width, height, onChange, placeholder)
	Widget.EditBox.Init(self, width, height, placeholder or "Search", false, onChange)
	local size = self.holder:GetHeight()
	self.clear = Widget.IconButton:New(self.holder, Widget.CLOSE, Clear):SetIconSize(12):SetRestColor(Widget.COLORS.textMuted)
	self.clear:SetSize(size, size)
	self.clear:SetPoint("RIGHT", 0, 0)
	self.clear:Hide()
	self:SetPoint("BOTTOMRIGHT", -size, 0) -- the text stays clear of the X
end
