--[[
Tooltip: the one tooltip of the addon, in its own look: up to 360 wide, over everything. The game's own is only for what
the game fills itself (an item).

	local tip = Widget.Tip
	tip:Start(button)                    -- under the button; tip:Start(window, "beside"): at the right of its top corner
	tip:Title("Re-plan")                 -- its name
	tip:Text("Works the route out again.")
	tip:Fact("Starts", "Donova Snowden") -- a name on the left, what it is on the right
	tip:Warn("For a group")              -- red
	tip:Hint("Click: waypoint here")     -- small, last
	tip:Show()
	Widget.HideTip()                     -- fits as an OnLeave script

tip.lines has its texts, for tests.
]]

local QM = select(2, ...).UI
local ceil, max, min, ipairs = math.ceil, math.max, math.min, ipairs
local Widget = QM.Widget
local COLORS = Widget.COLORS

local MAX_WIDTH, PAD, GAP = 360, 9, Widget.SPACE.s4 -- PAD: 8, and the outline
local FACT_X = 96 -- where a fact starts
local OFF = Widget.SPACE.s4 -- from what it is about

local Tip = CreateFrame("Frame", nil, UIParent)
Widget.Tip = Tip
Tip:SetFrameStrata("TOOLTIP")
Tip:SetClampedToScreen(true)
Tip:EnableMouse(false)
Tip:Hide()

local pool, used, hint = {}, 0, nil

function Tip:Start(owner, where)
	if not self.panelFill then
		Widget.AddPanel(self, Widget.RADIUS.list, COLORS.surfaceContainerHighest)
	end
	self.owner, self.lines, used, hint = owner, {}, 0, nil
	self:ClearAllPoints()
	if where == "beside" then
		self:SetPoint("TOPLEFT", owner, "TOPRIGHT", OFF, 0)
	elseif where == "over" then
		self:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, OFF)
	else
		self:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -OFF)
	end
end

local function AddLine(tip, text, font, color, name)
	used = used + 1
	local line = pool[used]
	if not line then
		line = { name = Widget.CreateText(tip), text = Widget.CreateText(tip) }
		pool[used] = line
	end
	line.fact = name ~= nil
	line.name:SetText(name or "")
	Widget.SetTextColor(line.name, COLORS.onSurfaceVariant)
	line.text:SetFontObject(font)
	Widget.Wrap(line.text, font)
	Widget.SetTextColor(line.text, color)
	line.text:SetText(text)
	tip.lines[used] = name and name..": "..text or text
end

function Tip:Title(text)
	AddLine(self, text, "TheQuestOneFontLabel", COLORS.onSurface)
end

function Tip:Text(text)
	AddLine(self, text, "TheQuestOneFontBody", COLORS.onSurfaceVariant)
end

function Tip:Fact(name, text)
	AddLine(self, text, "TheQuestOneFontBody", COLORS.onSurface, name)
end

function Tip:Warn(text)
	AddLine(self, text, "TheQuestOneFontBody", COLORS.error)
end

-- What clicking does. It goes last whenever it is said, and the last one said counts; nil takes it away.
function Tip:Hint(text)
	hint = text
end

local FrameShow = Tip.Show
function Tip:Show()
	if hint then
		AddLine(self, hint, "TheQuestOneFontSmall", COLORS.onSurfaceVariant)
		hint = nil
	end
	local room, wide = MAX_WIDTH - 2 * PAD, 0
	for i = 1, used do
		local line = pool[i]
		line.text:SetWidth(0)
		wide = max(wide, (line.fact and FACT_X or 0) + ceil(line.text:GetUnboundedStringWidth()) + 1)
	end
	wide = min(wide, room)
	local y = PAD
	for i, line in ipairs(pool) do
		local shown = i <= used
		line.name:SetShown(shown and line.fact)
		line.text:SetShown(shown)
		if shown then
			local x = PAD + (line.fact and FACT_X or 0)
			line.text:SetWidth(wide - (line.fact and FACT_X or 0))
			local top = y + line.text.slack / 2
			line.name:SetPoint("TOPLEFT", PAD, -top)
			line.text:SetPoint("TOPLEFT", x, -top)
			y = y + Widget.TextHeight(line.text) + GAP
		end
	end
	self:SetSize(wide + 2 * PAD, y - GAP + PAD)
	FrameShow(self)
end

function Widget.HideTip()
	Tip:Hide()
end
