-- A copy of Quartermaster's Widgets/FormRow.lua, made by tools/sync_widgets.py: change it there.
--[[
FormRow: one setting in a form: 32 tall, the label in a fixed 240 column at the left (dim), 12 gap, then the
control. A row with only text is the same height as one with an input.

	local row = Widget.FormRow:New(parent, "Banker")
	row:SetControl(dropdown)   -- the widget goes 252 in, centred on the row (a field: place it by its holder)
	row.label
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local FormRow = Widget.Register("FormRow")

FormRow.CONTROL_X = Widget.FORM_LABEL_WIDTH + Widget.GAP

function FormRow:Init(text)
	self:SetHeight(Widget.FORM_ROW_HEIGHT)
	self.label = Widget.CreateText(self, "TheQuestOneFontBody")
	self.label:SetPoint("LEFT")
	self.label:SetWidth(Widget.FORM_LABEL_WIDTH)
	self.label:SetText(text)
	Widget.SetTextColor(self.label, Widget.COLORS.textMuted)
end

function FormRow:SetControl(control)
	control:ClearAllPoints()
	control:SetPoint("LEFT", self, "LEFT", FormRow.CONTROL_X, 0)
	self.control = control
	return control
end
