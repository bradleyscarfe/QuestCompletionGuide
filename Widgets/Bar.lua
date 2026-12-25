--[[
Bar: how far something is: 4 tall, what is done and what is left with a gap of 4 between them.

	local bar = Widget.Bar:New(parent, width)
	bar:SetPart(0.4)
]]

local QM = select(2, ...).UI
local floor = math.floor
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Bar = Widget.Register("Bar")

local HEIGHT, GAP = 4, 4

function Bar:Init(width)
	self:SetSize(width, HEIGHT)
	self.done = Widget.CreateTexture(self, "ARTWORK")
	self.done:SetPoint("LEFT")
	Widget.SetColor(self.done, COLORS.primary)
	self.left = Widget.CreateTexture(self, "ARTWORK")
	self.left:SetPoint("RIGHT")
	Widget.SetColor(self.left, COLORS.secondaryContainer)
	self:SetPart(0)
end

function Bar:SetPart(part)
	local width = self:GetWidth()
	local both = part > 0 and part < 1
	local done = both and floor((width - GAP) * part + 0.5) or width
	self.done:SetSize(done, HEIGHT)
	self.left:SetSize(both and width - GAP - done or width, HEIGHT)
	self.done:SetShown(part > 0)
	self.left:SetShown(part < 1)
end
