-- A copy of Quartermaster's Widgets/Button.lua, made by tools/sync_widgets.py: change it there.
--[[
Button: the one button build (UI-68): a dark edge, a 2 bronze band, a dark inner edge, a bevelled face, 3 corners and a
soft drop shadow, 28 tall. As built now: a flat face inside a 1 px outline, no shadow. Only the colours change
between states, and they fade (UI-55a):
	Default   outline Frame/Top, face Button, label Text
	Hover     outline a touch lighter, face Button Hover
	Primary   the tan gradient face (Accent to Accent Deep), Accent outline, label Fill; disabled it is a plain button (button:MakeMain(); UI-69)
	Selected  band Accent, face Button, label Accent (button:SetSelected(true): a choice that was made; UI-69b)
	Disabled  the default colours, the whole button at 50%, label Muted
Labels are fixed action words only ("Post", "Buy All"), never counts or prices.

	local button = Widget.Button:New(parent, "Send", nil, nil, onClick)   -- as wide as its label
	local cast = Widget.Button:New(parent, "Disenchant", nil, nil, nil, "SecureActionButtonTemplate")
	button:MakeMain()        -- Primary; returns the button
	button:SetLabel("Stop")  -- a new label, and the width that fits it

width nil sizes the button to its label (12 from the frame's outer edge to the label; 20 on a Primary button);
height defaults to BUTTON_HEIGHT. template (optional) makes the game's secure button, for actions the game only allows
from a click. A framed IconButton is painted by the same Widget.PaintButton.
]]

local QM = select(2, ...).UI
local ceil = math.ceil
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Button = Widget.Register("Button")

local LABEL_PAD, MAIN_LABEL_PAD = Widget.SPACE.s12, Widget.SPACE.s20

function Button:MakeFrame(parent, _, _, _, _, template)
	return CreateFrame("Button", nil, parent, template)
end

-- The colours of each state, from the palette (flat faces, 1 px outline).
local function StateColors(self)
	local enabled = self:IsEnabled()
	local hovered = self.hovered and enabled
	local band, face, faceEnd, label
	if self.isMain and enabled then
		-- the tan gradient: Accent at the top to Accent Deep at the bottom, lighter under the mouse
		local lift = hovered and 0.14 or 0
		face = Widget.MixColors(COLORS.accent, { 1, 1, 1, 1 }, lift)
		faceEnd = Widget.MixColors(COLORS.accentDeep, { 1, 1, 1, 1 }, lift)
		band, label = COLORS.accent, COLORS.fill
	elseif self.selected then
		band, face, label = COLORS.accent, COLORS.button, COLORS.accent
	elseif hovered then
		band, face, label = Widget.MixColors(COLORS.border, { 1, 1, 1, 1 }, 0.1), COLORS.buttonHover, COLORS.text
	else
		band, face, label = COLORS.border, COLORS.button, COLORS.text
	end
	if not enabled and not self.selected then
		label = COLORS.textMuted
	end
	return { bandTop = band, bandBottom = band, faceTop = face, faceBottom = faceEnd or face, label = label,
		icon = hovered and COLORS.text or COLORS.textMuted }
end

local function Apply(self, colors)
	Widget.PaintSlices(self.ring, colors.bandTop, colors.bandBottom)
	Widget.SetGradient(self.face, colors.faceTop, colors.faceBottom)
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
	Widget.FadeColors(self, StateColors(self), Apply)
end
Button.Paint = Widget.PaintButton

-- Draws the frame and face on a button (also used by IconButton).
function Widget.AddButtonLook(button)
	button.ring = Widget.AddFrame(button, "BACKGROUND", 1)
	button.face = Widget.CreateTexture(button, "BACKGROUND", 2)
	button.face:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	button.face:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
	-- the bevel's top highlight and bottom shade, inside the face
	local highlight = Widget.CreateTexture(button, "BACKGROUND", 3)
	highlight:SetPoint("TOPLEFT", button.face)
	highlight:SetPoint("TOPRIGHT", button.face)
	highlight:SetHeight(1)
	Widget.SetColor(highlight, { 1, 1, 1, 0 }) -- flat look: no bevel
	local shade = Widget.CreateTexture(button, "BACKGROUND", 3)
	shade:SetPoint("BOTTOMLEFT", button.face)
	shade:SetPoint("BOTTOMRIGHT", button.face)
	shade:SetHeight(1)
	Widget.SetColor(shade, { 0, 0, 0, 0 })
end

function Button:Init(text, width, height, onClick)
	self:SetHeight(height or Widget.BUTTON_HEIGHT)
	Widget.AddButtonLook(self)
	self.label = self:CreateFontString(nil, "OVERLAY", "QuestCompletionGuideFontBody")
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
	self.label:SetFontObject("QuestCompletionGuideFontBodyMedium")
	self:FitLabel()
	self:Paint()
	return self
end

-- A choice that was made (UI-69b): Accent band and label.
function Button:SetSelected(selected)
	self.selected = selected and true or false
	self:Paint()
end
