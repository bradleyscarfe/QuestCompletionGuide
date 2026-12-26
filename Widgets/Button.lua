--[[
Button: 32 tall, as wide as its label, with an icon before it if you like. A window has one filled button, for what
it is for; the others are only text. Only its colours change: a little of the label's colour over the button under the
mouse and while it is pressed, grey when it is off.

	local button = Widget.Button:New(parent, { label = "Next", icon = "right", kind = "filled", onClick = fn })
	button:SetLabel("Done")

kind: "filled" or nil (text).
A text button's label is 12 in from its edge: line up the label with what is over it, not the button (Widget.BUTTON_PAD).
]]

local QM = select(2, ...).UI
local ceil = math.ceil
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Button = Widget.Register("Button")
Button.frameType = "Button"

local PAD, ICON_GAP = Widget.SPACE.s12, Widget.SPACE.s4
Widget.BUTTON_PAD = PAD

local function Apply(self, colors)
	Widget.PaintSlices(self.fill, colors.fill)
	Widget.SetTextColor(self.label, colors.content)
	if self.icon then
		Widget.SetColor(self.icon, colors.content)
	end
end

function Button:Paint()
	local filled = self.kind == "filled"
	local content = filled and COLORS.onPrimary or COLORS.primary
	local fill = filled and COLORS.primary or Widget.WithAlpha(content, 0)
	if not self:IsEnabled() then
		content = Widget.WithAlpha(COLORS.onSurface, Widget.OPACITY.off)
		fill = Widget.WithAlpha(COLORS.onSurface, filled and Widget.OPACITY.offFill or 0)
	else
		fill = Widget.Lit(fill, content, Widget.StateAmount(self))
	end
	Widget.FadeColors(self, { fill = fill, content = content }, Apply)
end

function Button:Init(opts)
	self:SetHeight(Widget.CONTROL_HEIGHT)
	self.kind = opts.kind
	self.fill = Widget.AddRound(self, "BACKGROUND", 0, Widget.RADIUS.button)
	self.label = Widget.CreateText(self, "TheQuestOneFontLabel")
	if opts.icon then
		self.icon = Widget.CreateIcon(self, opts.icon)
		self.icon:SetPoint("LEFT", PAD, 0)
	end
	self.label:SetPoint("LEFT", PAD + (self.icon and Widget.ICON_SIZE + ICON_GAP or 0), 0)
	self:SetLabel(opts.label)
	self:SetScript("OnClick", opts.onClick)
	Widget.PaintOnStateChange(self)
	self:Paint()
end

function Button:SetLabel(text)
	self.label:SetText(text)
	self:SetWidth(ceil(self.label:GetStringWidth()) + 2 * PAD + (self.icon and Widget.ICON_SIZE + ICON_GAP or 0))
end
