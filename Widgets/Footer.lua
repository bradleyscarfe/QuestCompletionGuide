-- A copy of Quartermaster's Widgets/Footer.lua, made by tools/sync_widgets.py: change it there.
--[[
Footer: the status bar at the bottom of every window, a little darker than it: STATUS_HEIGHT (34) tall with a 1 px
Header Line along its top. Text only: context at the left (gold, counts, the skill bar), a passing message at the
right; action buttons go in an ActionRow under the cards instead. Window makes it (opts.footer = false: none).

	local footer = window.footer
	footer.info = footer:AddText("LEFT")    -- footer texts join their parts with Widget.JoinDots
	footer.status = footer:AddText("RIGHT")
	footer:Layout()                         -- after showing or hiding an item

left (optional) starts the footer's band that far in from the window's left edge (its text a pad further in): in a
window with a side menu it runs only under the main side. pad (optional) is the window's side padding (PAD when nil).
]]

local QM = select(2, ...).UI
local ipairs = ipairs
local Widget = QM.Widget
local Footer = Widget.Register("Footer")

function Footer:Init(left, pad, height)
	local window = self:GetParent()
	pad = pad or Widget.PAD
	self:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", pad + (left or 0), 0)
	self:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -pad, 0)
	self:SetHeight(height or Widget.STATUS_HEIGHT)
	-- the status bar: from the window's edge (or the side menu's) to its other edge, round at the window's corners, with
	-- a 1 px line along its whole top
	local band = CreateFrame("Frame", nil, self)
	band:SetPoint("TOPLEFT", self, "TOPLEFT", -(pad - (left and 0 or Widget.OUTLINE)), 0)
	band:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", pad - Widget.OUTLINE, Widget.OUTLINE)
	Widget.PaintSlices(Widget.AddRound(self, "BACKGROUND", -1, Widget.RADIUS, { [7] = not left, [9] = true }, band),
		Widget.COLORS.footer)
	local rule = Widget.CreateTexture(self, "BORDER")
	rule:SetHeight(Widget.LINE)
	rule:SetPoint("TOPLEFT", band, "TOPLEFT")
	rule:SetPoint("TOPRIGHT", band, "TOPRIGHT")
	Widget.SetColor(rule, Widget.COLORS.headerLine)
	self.left, self.right = {}, {}
end

function Footer:Add(region, side)
	local list = side == "RIGHT" and self.right or self.left
	list[#list + 1] = region
	self:Layout()
	return region
end

-- A line of footer text (Body).
function Footer:AddText(side)
	return self:Add(Widget.CreateText(self, "TheQuestOneFontBody"), side)
end

-- Places the shown items: the left ones left to right, the right ones right to left, all centred on the 20 line
-- (8 above it, 6 below: its middle is FOOTER_ROW_Y from the footer's middle).
function Footer:Layout()
	for _, side in ipairs({ "LEFT", "RIGHT" }) do
		local previous
		for _, region in ipairs(side == "LEFT" and self.left or self.right) do
			if region:IsShown() then
				region:ClearAllPoints()
				if previous then
					region:SetPoint(side, previous, side == "LEFT" and "RIGHT" or "LEFT",
						side == "LEFT" and Widget.GAP or -Widget.GAP, 0)
				else
					region:SetPoint(side, self, side, 0, Widget.FOOTER_ROW_Y)
				end
				previous = region
			end
		end
	end
end
