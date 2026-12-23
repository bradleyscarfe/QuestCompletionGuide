-- A copy of Quartermaster's Widgets/Card.lua, made by tools/sync_widgets.py: change it there.
--[[
Card: everything in a window sits in cards (Figma "Card · ..."): a faint blue light, stronger at its top, inside a 1 px Rule, no
padding of its own drawn. A card that starts with a heading has the heading as its first row. Its padding (card.pad) is an option: content cards (forms, controls, grids of icons) keep CARD_PAD (12); list cards
pass 0 and their rows (List Items, tiles, table rows) run edge to edge with the same 12 inside each row.

	local card = Widget.Card:New(parent)           -- a content card: card.pad = CARD_PAD; the caller places and sizes it
	local list = Widget.Card:New(parent, 0)        -- a list card: no padding, its rows pad themselves
	Widget.AddCard(frame)                          -- the same look on a frame that exists (a list)
	local head = Widget.AddCardHeading(card, "Crafting")   -- a 36 heading row with a Rule under it (Body Medium)
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Card = Widget.Register("Card")

Widget.CARD_GAP = Widget.SPACE.s10 -- between cards, and from a toolbar row to the card under it
Widget.CARD_HEADING_HEIGHT = 36 -- Figma "List Heading"
-- The one padding (Brad, 2026-12-13): content sits this far inside a content card, and a list row's content this far
-- inside its row, so both line up.
Widget.CARD_PAD = Widget.SPACE.s12
Widget.CARD_BODY_PAD = Widget.CARD_PAD

function Widget.AddCard(frame)
	if frame.cardFill then
		return frame
	end
	frame.cardFill = Widget.CreateTexture(frame, "BACKGROUND", -6)
	frame.cardFill:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	frame.cardFill:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
	Widget.SetGradient(frame.cardFill, COLORS.card, COLORS.cardDeep)
	frame.cardRing = Widget.CreateOutline(frame, "BORDER", -2, frame)
	Widget.PaintSlices(frame.cardRing, COLORS.rule)
	return frame
end

function Card:Init(pad)
	Widget.AddCard(self)
	self.pad = pad or Widget.CARD_PAD
end

-- A card's heading row: Body Medium title, a Caption note after it, an optional value at the right, a Rule under.
function Widget.AddCardHeading(card, title, note)
	local head = CreateFrame("Frame", nil, card)
	head:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	head:SetPoint("TOPRIGHT", -Widget.OUTLINE, -Widget.OUTLINE)
	head:SetHeight(Widget.CARD_HEADING_HEIGHT - Widget.OUTLINE)
	head.title = Widget.CreateText(head, "QuestCompletionGuideFontH1")
	head.title:SetPoint("LEFT", Widget.SPACE.s12, 0)
	head.note = Widget.CreateText(head, "QuestCompletionGuideFontSmall")
	head.note:SetPoint("LEFT", head.title, "RIGHT", Widget.SPACE.s6, 0)
	head.value = Widget.CreateText(head, "QuestCompletionGuideFontBody", "RIGHT")
	head.value:SetPoint("RIGHT", -Widget.SPACE.s10, 0)
	head.rule = Widget.Line(head, "BORDER", 0, "BOTTOM", 0, COLORS.rule)
	function head:SetText(text, noteText, valueText)
		self.title:SetText(text or "")
		self.note:SetText(noteText or "")
		self.value:SetText(valueText or "")
	end
	head:SetText(title, note)
	card.heading = head
	return head
end
