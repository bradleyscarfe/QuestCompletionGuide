--[[
CheckBox: a choice among others: a box of 18, its words after it, and a small line under them if you like. For a setting
that works at once there is a Switch.

	local box = Widget.CheckBox:New(parent, { label = "Group quests", note = "Quests for more than one.", width = 280, onToggle = fn })
	box:SetChecked(true)

Its box alone, for a menu's lines: Widget.CreateCheck(parent), check:SetOn(true).
]]

local QM = select(2, ...).UI
local ceil = math.ceil
local Widget = QM.Widget
local COLORS = Widget.COLORS
local CheckBox = Widget.Register("CheckBox")
CheckBox.frameType = "Button"

local BOX, EDGE, WORDS_X = 18, 2, 18 + Widget.SPACE.s8

local function SetOn(check, on)
	Widget.ShowSlices(check.full, on)
	check.mark:SetShown(on)
	for _, line in pairs(check.edge) do
		line:SetShown(not on)
	end
end

-- Off it is an outline of 2, on it is full with a check in it.
function Widget.CreateCheck(parent)
	local check = CreateFrame("Frame", nil, parent)
	check:SetSize(BOX, BOX)
	check.full = Widget.AddRound(check, "BACKGROUND", 0, Widget.RADIUS.menu)
	Widget.PaintSlices(check.full, COLORS.primary)
	check.mark = Widget.CreateIcon(check, "check", BOX, COLORS.onPrimary)
	check.mark:SetPoint("CENTER")
	check.edge = {}
	for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local line = Widget.Line(check, "BACKGROUND", 0, side, i > 2 and EDGE or 0, COLORS.onSurfaceVariant)
		if i > 2 then
			line:SetWidth(EDGE)
		else
			line:SetHeight(EDGE)
		end
		check.edge[i] = line
	end
	check.SetOn = SetOn
	check:SetOn(false)
	return check
end

local function OnClick(self)
	self:SetChecked(not self.checked)
	if self.onToggle then
		self.onToggle(self.checked)
	end
end

local function Paint(self)
	self:SetAlpha(self:IsEnabled() and 1 or Widget.OPACITY.off)
end

function CheckBox:Init(opts)
	self.check = Widget.CreateCheck(self)
	self.check:SetPoint("TOPLEFT", 0, -1)
	self.label = Widget.CreateText(self)
	self.label:SetPoint("TOPLEFT", WORDS_X, -3)
	self.label:SetText(opts.label)
	local height = 20
	if opts.note then
		self.note = Widget.Wrap(Widget.CreateText(self, "TheQuestOneFontSmall"), "TheQuestOneFontSmall")
		self.note:SetPoint("TOPLEFT", WORDS_X, -(height + 2))
		self.note:SetWidth(opts.width - WORDS_X)
		self.note:SetText(opts.note)
		height = height + Widget.TextHeight(self.note)
	end
	self:SetSize(opts.width or WORDS_X + ceil(self.label:GetStringWidth()), height)
	self.onToggle = opts.onToggle
	self:SetScript("OnClick", OnClick)
	self:SetScript("OnEnable", Paint)
	self:SetScript("OnDisable", Paint)
	self:SetChecked(false)
end

function CheckBox:SetChecked(checked)
	self.checked = checked and true or false
	self.check:SetOn(self.checked)
end
