-- A copy of Quartermaster's Widgets/Card.lua, made by tools/sync_widgets.py: change it there.
--[[
Card: the bordered boxes. Two kinds:

	Widget.AddCard(frame)        a table's box: the Card blue inside a round 1 px Card Border, on a frame that exists
	Widget.AddItemCard(frame)    one item of a list: a box of its own, 60 tall: Row Light inside a round 1 px Button
	                             Border; under the mouse it lights up a little, and chosen (frame.selected) it is Selected
	                             inside an Accent border. Widget.PaintItemCard(frame) paints it for its state, fading
	Widget.Card:New(parent)      a frame with a table's box

Forms, settings and whole lists have no box: they stand on the window. A section starts with a heading bar:

	local head = Widget.AddSectionHeading(frame, "Attached", "3 items")   -- across the frame's top (Heading.lua)
	head:SetText("Attached", "4 items")
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Card = Widget.Register("Card")

-- The one padding: content sits this far inside a box or a heading bar's section.
Widget.CARD_PAD = Widget.SPACE.s12

function Widget.AddCard(frame)
	if frame.cardRing then
		return frame
	end
	frame.cardFill = Widget.AddRound(frame, "BACKGROUND", -6, Widget.RADIUS)
	Widget.PaintSlices(frame.cardFill, COLORS.card, COLORS.cardDeep, true)
	frame.cardRing = Widget.AddFrame(frame, "BORDER", -2, Widget.RADIUS, COLORS.cardBorder)
	return frame
end

function Card:Init()
	Widget.AddCard(self)
end

local function ApplyItemCard(frame, colors)
	Widget.PaintSlices(frame.itemFill, colors.left, colors.right, true)
	Widget.PaintSlices(frame.itemRing, colors.edge)
end

function Widget.PaintItemCard(frame)
	local left, right, edge = COLORS.rowLight, COLORS.rowLightDeep, COLORS.buttonBorder
	if frame.selected then
		left, right, edge = COLORS.selected, COLORS.selectedDeep, COLORS.accent
	elseif frame.hovered then
		left, right, edge = Widget.Lit(left), Widget.Lit(right), COLORS.cardBorder
	end
	Widget.FadeColors(frame, { left = left, right = right, edge = edge }, ApplyItemCard)
end

function Widget.AddItemCard(frame)
	frame.itemFill = Widget.AddRound(frame, "BACKGROUND", -4, Widget.RADIUS)
	frame.itemRing = Widget.CreateOutline(frame, "BORDER", -2, frame, Widget.RADIUS)
	Widget.PaintItemCard(frame)
end

function Widget.ShowItemCard(frame, shown)
	Widget.ShowSlices(frame.itemFill, shown)
	Widget.ShowSlices(frame.itemRing, shown)
end

-- A section's heading bar across the top of `frame`.
function Widget.AddSectionHeading(frame, title, note)
	local head = Widget.Heading:New(frame)
	head:SetPoint("TOPLEFT")
	head:SetPoint("TOPRIGHT")
	head:SetText(title, note)
	return head
end
