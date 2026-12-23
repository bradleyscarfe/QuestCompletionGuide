-- A copy of Quartermaster's Widgets/ActionRow.lua, made by tools/sync_widgets.py: change it there.
--[[
ActionRow: a plain row of action buttons under a window's cards (not a card, not the footer). BUTTON_HEIGHT tall;
left items run left to right, right items right to left, GAP apart. The main button goes on the far right.

	local row = Widget.ActionRow:New(parent)
	row:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT")  -- usually Widget.PlaceActions(row, content)
	row:Add(Widget.Button:New(row, "Send", nil, nil, onClick):MakeMain(), "RIGHT")
	row:Layout()                                       -- after showing or hiding an item

Widget.ACTIONS_SPACE is the room a row takes at the bottom of a window's content: the row and CARD_GAP over it.
]]

local QM = select(2, ...).UI
local ipairs = ipairs
local Widget = QM.Widget
local ActionRow = Widget.Register("ActionRow")

Widget.ACTIONS_SPACE = Widget.BUTTON_HEIGHT + Widget.SPACE.s10

function ActionRow:Init()
	self:SetHeight(Widget.BUTTON_HEIGHT)
	self.left, self.right = {}, {}
end

function ActionRow:Add(region, side)
	local list = side == "RIGHT" and self.right or self.left
	list[#list + 1] = region
	self:Layout()
	return region
end

-- A line of Body text in the row (a count or a note beside the buttons).
function ActionRow:AddText(side)
	return self:Add(Widget.CreateText(self, "QuestCompletionGuideFontBody"), side)
end

function ActionRow:Layout()
	for _, side in ipairs({ "LEFT", "RIGHT" }) do
		local previous
		for _, region in ipairs(side == "LEFT" and self.left or self.right) do
			if region:IsShown() then
				region:ClearAllPoints()
				if previous then
					region:SetPoint(side, previous, side == "LEFT" and "RIGHT" or "LEFT",
						side == "LEFT" and Widget.GAP or -Widget.GAP, 0)
				else
					region:SetPoint(side, self, side, 0, 0)
				end
				previous = region
			end
		end
	end
end

-- Puts the row across the bottom of a content frame.
function Widget.PlaceActions(row, content)
	row:ClearAllPoints()
	row:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT")
	row:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT")
	return row
end
