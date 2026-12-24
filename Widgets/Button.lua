-- A copy of Quartermaster's Widgets/Button.lua, made by tools/sync_widgets.py: change it there.
--[[
Button: the one button build: a flat round face inside a 1 px outline, 28 tall, no shadow. Only the colours change
between states, and they fade:
	Default   outline Button Border, face Button, label Text
	Hover     face Button Hover
	Primary   the tan gradient face (Accent to Accent Deep) with no outline, a thin gold line with a diamond at each end,
	          label Fill; disabled it is a plain button (button:MakeMain())
	Selected  outline and label Accent, face Selected (button:SetSelected(true): a choice that was made)
	Disabled  the default colours, the whole button at 50%, label Muted
Labels are fixed action words only ("Post", "Buy All"), never counts or prices.

	local button = Widget.Button:New(parent, "Send", nil, nil, onClick)   -- as wide as its label
	local cast = Widget.Button:New(parent, "Disenchant", nil, nil, nil, "SecureActionButtonTemplate")
	button:MakeMain()        -- Primary; returns the button
	button:SetLabel("Stop")  -- a new label, and the width that fits it

width nil sizes the button to its label (18 from the button's edge to the label; 26 on a Primary button);
height defaults to BUTTON_HEIGHT. template (optional) makes the game's secure button, for actions the game only allows
from a click. A framed IconButton is painted by the same Widget.PaintButton.
]]

local QM = select(2, ...).UI
local ceil, ipairs = math.ceil, ipairs
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Button = Widget.Register("Button")

local LABEL_PAD, MAIN_LABEL_PAD = 18, 26

function Button:MakeFrame(parent, _, _, _, _, template)
	return CreateFrame("Button", nil, parent, template)
end

-- The colours of each state, from the palette. A Primary button has no outline: its edge is clear.
local function StateColors(self)
	local enabled = self:IsEnabled()
	local hovered = self.hovered and enabled
	local edge, top, bottom, label = COLORS.buttonBorder, COLORS.button, COLORS.buttonDeep, COLORS.text
	if self.isMain and enabled then
		-- the tan gradient: Accent at the top to Accent Deep at the bottom, lighter under the mouse
		local lift = hovered and 0.14 or 0
		top = Widget.MixColors(COLORS.accent, { 1, 1, 1, 1 }, lift)
		bottom = Widget.MixColors(COLORS.accentDeep, { 1, 1, 1, 1 }, lift)
		edge, label = COLORS.clear, COLORS.fill
	elseif self.selected then
		edge, top, bottom, label = COLORS.accent, COLORS.selected, COLORS.selectedDeep, COLORS.accent
	elseif hovered then
		top, bottom = COLORS.buttonHover, COLORS.button
	end
	if not enabled and not self.selected then
		label = COLORS.textMuted
	end
	return { edge = edge, top = top, bottom = bottom, label = label, icon = hovered and COLORS.text or COLORS.textMuted }
end

local function Apply(self, colors)
	Widget.PaintSlices(self.ring, colors.edge)
	Widget.PaintSlices(self.face, colors.top, colors.bottom)
	if self.label then
		Widget.SetTextColor(self.label, colors.label)
	end
	if self.icon then
		Widget.SetColor(self.icon, colors.icon) -- a framed icon button's image: Muted, Text under the mouse
	end
end

-- Paints a button (or a framed IconButton) for its state: disabled, Primary, selected, under the mouse, or at rest.
function Widget.PaintButton(self)
	local enabled = self:IsEnabled()
	self:SetAlpha((enabled or self.selected) and 1 or 0.5) -- a made choice stays clear while it can't be clicked
	if self.ends then
		for _, piece in ipairs(self.ends) do
			piece:SetShown(enabled)
		end
	end
	Widget.FadeColors(self, StateColors(self), Apply)
end
Button.Paint = Widget.PaintButton

-- Draws the face and outline on a button (also used by IconButton and the toolbar's buttons).
function Widget.AddButtonLook(button)
	button.face = Widget.AddRound(button, "BACKGROUND", 1, Widget.SMALL_RADIUS)
	button.ring = Widget.CreateOutline(button, "BACKGROUND", 2, button, Widget.SMALL_RADIUS)
end

function Button:Init(text, width, height, onClick)
	self:SetHeight(height or Widget.BUTTON_HEIGHT)
	Widget.AddButtonLook(self)
	self.label = self:CreateFontString(nil, "OVERLAY", "TheQuestOneFontBody")
	self.label:SetPoint("CENTER")
	self:SetFontString(self.label)
	self.fixedWidth = width
	self:SetLabel(text)
	if onClick then
		self:SetScript("OnClick", onClick)
	end
	Widget.PaintOnStateChange(self)
	self:Paint()
end

-- Sizes the button to its label (unless it was given a width), on the 2 grid.
function Button:FitLabel()
	local pad = self.isMain and MAIN_LABEL_PAD or LABEL_PAD
	self:SetWidth(self.fixedWidth or ceil((self.label:GetStringWidth() + 2 * pad) / 2) * 2)
end

function Button:SetLabel(text)
	self:SetText(text)
	self:FitLabel()
end

function Button:MakeMain()
	self.isMain = true
	self.ends = self.ends or Widget.AddGoldEnds(self, "BORDER", 0)
	self.label:SetFontObject("TheQuestOneFontBodyMedium")
	self.label:SetShadowColor(0, 0, 0, 0) -- dark on gold: a shadow would only blur it
	self:FitLabel()
	self:Paint()
	return self
end

-- A choice that was made: Accent outline and label.
function Button:SetSelected(selected)
	self.selected = selected and true or false
	self:Paint()
end
