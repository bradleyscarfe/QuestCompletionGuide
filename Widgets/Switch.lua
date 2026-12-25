--[[
Switch: a setting that works at once, on or off: 52 x 32, at the right of a list's line.

	local switch = Widget.Switch:New(row, function(on) ... end)
	switch:SetChecked(true)   switch.checked
	switch:Toggle()                                             -- as a click on it does (a click on its line)
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Switch = Widget.Register("Switch")
Switch.frameType = "Button"

local WIDTH, HEIGHT, EDGE = 52, 32, 2
local SMALL, BIG = 16, 24 -- the knob, off and on

local function Apply(self, colors)
	Widget.PaintSlices(self.edge, colors.edge)
	Widget.PaintSlices(self.track, colors.track)
	Widget.SetColor(self.knob, colors.knob)
end

function Switch:Paint()
	local on = self.checked
	Widget.FadeColors(self, { edge = on and COLORS.primary or COLORS.onSurfaceVariant,
		track = on and COLORS.primary or COLORS.surfaceContainerHighest,
		knob = on and COLORS.onPrimary or COLORS.onSurfaceVariant }, Apply)
	self:SetAlpha(self:IsEnabled() and 1 or Widget.OPACITY.off)
end

function Switch:Init(onToggle)
	self:SetSize(WIDTH, HEIGHT)
	self.edge = Widget.AddRound(self, "BACKGROUND", 0, 16)
	self.track = Widget.AddRound(self, "BACKGROUND", 1, 14, self, EDGE)
	self.knob = Widget.CreateTexture(self, "ARTWORK", 0, Widget.DISC)
	self.onToggle = onToggle
	self:SetScript("OnClick", self.Toggle)
	self:SetScript("OnEnable", self.Paint)
	self:SetScript("OnDisable", self.Paint)
	self:SetChecked(false)
end

function Switch:SetChecked(checked)
	self.checked = checked and true or false
	local size = self.checked and BIG or SMALL
	self.knob:SetSize(size, size)
	self.knob:ClearAllPoints()
	-- as far from the end as from the top and the bottom
	self.knob:SetPoint(self.checked and "RIGHT" or "LEFT", (self.checked and -1 or 1) * (HEIGHT - size) / 2, 0)
	self:Paint()
end

function Switch:Toggle()
	if not self:IsEnabled() then
		return
	end
	self:SetChecked(not self.checked)
	if self.onToggle then
		self.onToggle(self.checked)
	end
end
