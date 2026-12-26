--[[
Field: the look of what takes a choice or text: 32 tall, filled, and with a ring of 2 while it is in use. A Dropdown, an
EditBox and a SearchBox have it.

	Widget.AddField(frame)
	frame.active = true   frame:PaintField()
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS

local RING = 2

local function Apply(self, colors)
	Widget.PaintSlices(self.ring, colors.ring)
	Widget.PaintSlices(self.fieldFill, colors.fill)
end

local function PaintField(self)
	local fill = COLORS.surfaceContainerHighest
	if self.clickable then
		fill = Widget.Lit(fill, COLORS.onSurface, Widget.StateAmount(self))
	end
	Widget.FadeColors(self, { fill = fill, ring = self.active and COLORS.primary or fill }, Apply)
end

function Widget.AddField(frame)
	-- the ring is the fill's own edge: a fill in its colour, and the field 2 in on top of it
	frame.ring = Widget.AddRound(frame, "BACKGROUND", 0, Widget.RADIUS.button)
	frame.fieldFill = Widget.AddRound(frame, "BACKGROUND", 1, Widget.RADIUS.menu, frame, RING)
	frame.PaintField = PaintField
end
