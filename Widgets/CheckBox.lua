-- A copy of Quartermaster's Widgets/CheckBox.lua, made by tools/sync_widgets.py: change it there.
--[[
CheckBox: every on/off setting (UI-23). A 20 square well (the field style), filled with the tan gradient and a dark tick
while on, and its label after it; 28 tall and as wide as the box and label (on the 2 grid). Disabled greys the label and
the tick and has no tan fill.

	local box = Widget.CheckBox:New(parent, "Usable only", function(checked) ... end)
	box:SetChecked(true)   box:SetLabel("C.O.D.")
]]

local QM = select(2, ...).UI
local ceil = math.ceil
local Widget = QM.Widget
local COLORS = Widget.COLORS
local CheckBox = Widget.Register("CheckBox")
CheckBox.frameType = "Button"

local BOX, TICK, LABEL_GAP = 20, 14, Widget.SPACE.s6

local function OnClick(self)
	self:SetChecked(not self.checked)
	if self.onToggle then
		self.onToggle(self.checked)
	end
end

local function Paint(self)
	local enabled = self:IsEnabled()
	Widget.SetWellState(self.box, enabled and "normal" or "disabled")
	Widget.SetTextColor(self.label, enabled and COLORS.text or COLORS.textDisabled)
	local filled = self.checked and enabled
	self.fill:SetShown(filled)
	if filled then
		Widget.PaintSlices(self.box.wellEdge, COLORS.accent)
	end
	Widget.SetColor(self.mark, enabled and COLORS.fillDeep or COLORS.textDisabled)
end

function CheckBox:Init(text, onToggle)
	self:SetHeight(Widget.BUTTON_HEIGHT)
	self.box = CreateFrame("Frame", nil, self)
	self.box:SetSize(BOX, BOX)
	self.box:SetPoint("LEFT")
	Widget.AddWell(self.box)
	self.fill = Widget.CreateTexture(self.box, "BACKGROUND", 3)
	self.fill:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	self.fill:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
	Widget.SetAccentGradient(self.fill, "VERTICAL")
	self.mark = Widget.CreateTexture(self.box, "ARTWORK", 0, Widget.CHECK)
	self.mark:SetSize(TICK, TICK)
	self.mark:SetPoint("CENTER")
	self.label = Widget.CreateText(self, "QuestCompletionGuideFontBody")
	self.label:SetPoint("LEFT", self.box, "RIGHT", LABEL_GAP, 0)
	self.onToggle = onToggle
	self:SetScript("OnClick", OnClick)
	self:SetScript("OnEnable", Paint)
	self:SetScript("OnDisable", Paint)
	self:SetLabel(text)
	self:SetChecked(false)
end

-- The label after the box; the check box is as wide as both.
function CheckBox:SetLabel(text)
	self.label:SetText(text or "")
	local labelWidth = text and text ~= "" and self.label:GetStringWidth() + LABEL_GAP or 0
	self:SetWidth(ceil((BOX + labelWidth) / 2) * 2)
end

function CheckBox:SetChecked(checked)
	self.checked = checked and true or false
	self.mark:SetShown(self.checked)
	Paint(self)
end
