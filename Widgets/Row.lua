-- A copy of Quartermaster's Widgets/Row.lua, made by tools/sync_widgets.py: change it there.
--[[
Row: makes a table's row (a Button) selectable. Rows are square, by turns Row Light and Row Dark (row.dark), with a 1 px
Rule under each; under the mouse a row lights up a little, and while row.selected it is Selected with a 3 wide
Accent bar at its left. Colours fade.

	Widget.MakeSelectable(row, onClick)
	row.selected = true   row:UpdateColor()
	row.OnHover = function(row) ... end   -- optional: runs when the mouse comes onto the row (show a tooltip)

The game tooltip hides when the mouse leaves the row.
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS

local BAR = 3 -- the Accent bar at the left of the chosen row

-- A colour with the mouse over it: Highlight laid on it.
local HOVER = QM.Config.opacity.hover
function Widget.Lit(color)
	return Widget.MixColors(color, COLORS.highlight, HOVER)
end

-- A row's square fill, and the 1 px Rule under it. A row at the top or the bottom of its box (Widget.SetRowEnds) has
-- round corners there, as the box has; the bottom one has no rule. Also a table's group rows (Heading.lua).
function Widget.AddRowFill(row)
	Widget.SetFlat(row, COLORS.rowLight)
	row.rule = Widget.Line(row, "BORDER", -1, "BOTTOM", 0, COLORS.rule)
	row.endFill = Widget.AddRound(row, "BACKGROUND", 0, Widget.RADIUS)
	Widget.ShowSlices(row.endFill, false)
end

function Widget.PaintRowFill(row, left, right)
	Widget.SetFlatGradient(row, left, right)
	Widget.PaintSlices(row.endFill, left, right, true)
end

function Widget.SetRowEnds(row, first, last)
	local ends = (first and 1 or 0) + (last and 2 or 0)
	if ends ~= (row.ends or 0) then
		row.ends = ends
		if ends > 0 then
			Widget.SetRoundCorners(row.endFill, { [1] = first, [3] = first, [7] = last, [9] = last })
		end
		Widget.ShowSlices(row.endFill, ends > 0)
		row.flatFill:SetShown(ends == 0)
		row.rule:SetShown(not last)
	end
end

local function Apply(self, colors)
	Widget.PaintRowFill(self, colors.left, colors.right)
	Widget.SetColor(self.rule, colors.rule)
end

local function UpdateColor(self)
	local left, right, rule
	if self.selected then
		left, right, rule = COLORS.selected, COLORS.selectedDeep, COLORS.selectedLine
	else
		-- rows by turns light and dark (row.dark, set by List.lua)
		left = self.dark and COLORS.rowDark or COLORS.rowLight
		right = self.dark and COLORS.rowDarkDeep or COLORS.rowLightDeep
		rule = COLORS.rule
		if self.hovered then
			left, right = Widget.Lit(left), Widget.Lit(right)
		end
	end
	self.bar:SetShown(self.selected and true or false)
	Widget.FadeColors(self, { left = left, right = right, rule = rule }, Apply)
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

-- The mouse on a row whose UpdateColor paints it: row.hovered, row.OnHover, its click.
function Widget.TrackRow(row, onClick)
	row:SetScript("OnEnter", OnEnter)
	row:SetScript("OnLeave", OnLeave)
	row:SetScript("OnClick", onClick)
end

function Widget.MakeSelectable(row, onClick)
	Widget.AddRowFill(row)
	row.bar = Widget.Line(row, "BORDER", 0, "LEFT", 0, COLORS.accent)
	row.bar:SetPoint("TOPLEFT", 0, -Widget.LINE) -- clear of a round corner
	row.bar:SetPoint("BOTTOMLEFT", 0, Widget.SPACE.s4)
	row.bar:SetWidth(BAR)
	row.UpdateColor = UpdateColor
	Widget.TrackRow(row, onClick)
	row:UpdateColor()
end
