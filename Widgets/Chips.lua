--[[
Chips: a few options side by side, one of them chosen.

	local chips = Widget.Chips:New(row, { { value = "dark", text = "Dark" }, { value = "light", text = "Light" } }, function(value) ... end)
	chips:SetValue("dark")   chips.value

A click only asks (onPick): the caller sets the value when it is so. chips.items has the buttons, in order.
]]

local QM = select(2, ...).UI
local ipairs, ceil = ipairs, math.ceil
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Chips = Widget.Register("Chips")

local PAD, GAP = Widget.SPACE.s16, Widget.SPACE.s8

local function Apply(chip, colors)
	Widget.PaintSlices(chip.fill, colors.fill)
	Widget.PaintSlices(chip.edge, colors.edge)
	Widget.SetTextColor(chip.label, colors.label)
end

local function Paint(chip)
	local label = chip.selected and COLORS.onSecondaryContainer or COLORS.onSurfaceVariant
	local fill = chip.selected and COLORS.secondaryContainer or Widget.WithAlpha(label, 0)
	Widget.FadeColors(chip, { label = label, fill = Widget.Lit(fill, label, Widget.StateAmount(chip)),
		edge = chip.selected and Widget.WithAlpha(COLORS.outlineVariant, 0) or COLORS.outlineVariant }, Apply)
end

function Chips:Init(options, onPick)
	self.items = {}
	local x = 0
	for i, option in ipairs(options) do
		local chip = CreateFrame("Button", nil, self)
		chip.fill = Widget.AddRound(chip, "BACKGROUND", 0, Widget.RADIUS.pill)
		chip.edge = Widget.CreateOutline(chip, "BORDER", 0, chip, Widget.RADIUS.pill)
		chip.label = Widget.CreateText(chip, "TheQuestOneFontLabel", "CENTER")
		chip.label:SetPoint("CENTER")
		chip.label:SetText(option.text)
		chip:SetSize(ceil(chip.label:GetStringWidth()) + 2 * PAD, Widget.CONTROL_HEIGHT)
		chip:SetPoint("LEFT", x, 0)
		x = x + chip:GetWidth() + GAP
		chip.value, chip.Paint = option.value, Paint
		Widget.PaintOnStateChange(chip)
		chip:SetScript("OnClick", function(clicked)
			if not clicked.selected then
				onPick(clicked.value)
			end
		end)
		self.items[i] = chip
	end
	self:SetSize(x - GAP, Widget.CONTROL_HEIGHT)
	self:SetValue(nil)
end

function Chips:SetValue(value)
	self.value = value
	for _, chip in ipairs(self.items) do
		chip.selected = chip.value == value
		chip:Paint()
	end
end
