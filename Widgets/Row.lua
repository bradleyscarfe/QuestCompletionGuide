-- A copy of Quartermaster's Widgets/Row.lua, made by tools/sync_widgets.py: change it there.
--[[
Row: makes a list row (a Button) selectable (UI-31): no background normally, Hover (a faint tan) under the mouse, Selected
(a tan wash, stronger at the left) while row.selected. Rows stay square (UI-05). Colours fade (UI-55a).

	Widget.MakeSelectable(row, onClick)
	row.selected = true   row:UpdateColor()
	row.OnHover = function(row) ... end   -- optional: runs when the mouse comes onto the row (show a tooltip)

The game tooltip hides when the mouse leaves the row.
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS

local function Apply(self, colors)
	Widget.SetFlatGradient(self, colors.left, colors.right)
end

-- The two ends of a row's (or tile's) fill for its state.
function Widget.RowColors(row)
	if row.selected then
		return COLORS.accentWash, COLORS.hover
	end
	local color = row.hovered and COLORS.hover or COLORS.clear
	return color, color
end

local function UpdateColor(self)
	local left, right = Widget.RowColors(self)
	Widget.FadeColors(self, { left = left, right = right }, Apply)
end

local function OnEnter(self)
	self.hovered = true
	self:UpdateColor()
	if self.OnHover then
		self:OnHover()
	end
end

local function OnLeave(self)
	-- still over the row when the mouse went onto one of its own buttons
	self.hovered = self:IsMouseOver()
	self:UpdateColor()
	GameTooltip:Hide()
end

function Widget.MakeSelectable(row, onClick)
	Widget.SetFlat(row, COLORS.clear)
	-- the ledger rule under every row
	row.rule = Widget.Line(row, "BORDER", -1, "BOTTOM", 0, COLORS.rule)
	row.UpdateColor = UpdateColor
	row:SetScript("OnEnter", OnEnter)
	row:SetScript("OnLeave", OnLeave)
	row:SetScript("OnClick", onClick)
end
