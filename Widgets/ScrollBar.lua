--[[
ScrollBar: shows where you are in something longer than its place: 4 wide, in the middle of the margin beside it, and
there whenever there is more to see. It is only to look at: the mouse wheel scrolls.

	list.bar = Widget.CreateScrollBar(list)    -- a second argument: its right side from the list's, when the margin isn't 16;
	                                           -- a third: its parent, when the owner cuts off what sticks out
	list.bar:Update(offset, maxOffset, part)   -- part: how much of it all is on show, 0 to 1
]]

local QM = select(2, ...).UI
local floor, max, min = math.floor, math.max, math.min
local Widget = QM.Widget

local WIDTH, OUT, LEAST = 4, 10, 24 -- OUT: its right side from the list's; LEAST: its height at least

local function Update(bar, offset, maxOffset, part)
	bar:SetShown(maxOffset > 0)
	if maxOffset <= 0 then
		return
	end
	local room = bar.owner:GetHeight()
	local height = min(room, max(LEAST, floor(room * part + 0.5)))
	bar:SetHeight(height)
	bar:ClearAllPoints()
	bar:SetPoint("TOPRIGHT", bar.owner, "TOPRIGHT", bar.out, -floor((room - height) * offset / maxOffset + 0.5))
end

function Widget.CreateScrollBar(owner, out, parent)
	local bar = CreateFrame("Frame", nil, parent or owner)
	bar:SetFrameLevel(owner:GetFrameLevel() + 20)
	bar:SetWidth(WIDTH)
	Widget.PaintSlices(Widget.AddRound(bar, "ARTWORK", 0, WIDTH / 2), Widget.COLORS.onSurfaceVariant)
	bar.owner, bar.out, bar.Update = owner, out or OUT, Update
	bar:Hide()
	return bar
end
