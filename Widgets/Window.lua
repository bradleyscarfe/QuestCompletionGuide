--[[
Window: a header with the window's name and its icon buttons, and under it what it is for. It opens in the middle of the
screen, stays where it is dragged, fades in and out, and closes on Escape.

	local window = Widget.Window:New(UIParent, {
		name = "TheQuestOneSettings",             -- the global frame name the game needs (Escape closes it)
		title = "Settings", width = Widget.LARGE_WIDTH, height = Widget.WINDOW_HEIGHT,
		buttons = { { icon = "route", tooltip = "Guide setup", onClick = fn }, ... },    -- before the X; info.button is made
		rail = true,                              -- a menu down its left side: window.rail, 160 wide, over the whole height
		header = 96,                              -- how tall the header is (HEADER_HEIGHT when nil)
	})
	window:SetTitle("Compass")
	window.header     -- from the rail to the right side
	window.content    -- under it, 16 in from every side
	window:AddActions()                           -- a bottom section, under a line: the content ends over it
	window.actions:Add(button, "LEFT")            -- the first at the left, the others beside it on the right, 12 apart
	window.actions.note:SetText("12 of 36 quests done")
]]

local QM = select(2, ...).UI
local ipairs, getmetatable = ipairs, getmetatable
local Widget = QM.Widget
local Anim = QM.Anim
local COLORS = Widget.COLORS
local Window = Widget.Register("Window")

local PAD, LINE = Widget.PAD, Widget.LINE
Widget.RAIL_WIDTH, Widget.RAIL_PAD = 160, Widget.SPACE.s12
local ACTION_GAP = Widget.SPACE.s12

function Window:MakeFrame(parent, opts)
	return CreateFrame("Frame", opts.name, parent)
end

---------------------------------------------------------------------------------------------------------------------
-- What it is made of
---------------------------------------------------------------------------------------------------------------------

local function CreateHeader(window, opts)
	local header = CreateFrame("Frame", nil, window)
	header:SetPoint("TOPLEFT", LINE + (opts.rail and Widget.RAIL_WIDTH or 0), -LINE)
	header:SetPoint("TOPRIGHT", -LINE, -LINE)
	header:SetHeight(opts.header or Widget.HEADER_HEIGHT)
	window.header = header
	local whole = CreateFrame("Frame", nil, window) -- the header, with the window's outline
	whole:SetPoint("TOPLEFT", header, "TOPLEFT", opts.rail and 0 or -LINE, LINE)
	whole:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", LINE, 0)
	local fill = Widget.AddRound(window, "BACKGROUND", -6, Widget.RADIUS.window, whole)
	Widget.SetRoundCorners(fill, true, false, not opts.rail)
	Widget.PaintSlices(fill, COLORS.surface)
	header.fill = fill
	-- the buttons, from the right: the X, then the window's own
	window.close = Widget.IconButton:New(header, "close", function() window:Hide() end)
	window.close:SetPoint("RIGHT", -PAD, 0)
	local last = window.close
	for i = #(opts.buttons or {}), 1, -1 do
		local info = opts.buttons[i]
		info.button = Widget.IconButton:New(header, info.icon, info.onClick, info.tooltip)
		info.button:SetPoint("RIGHT", last, "LEFT", -Widget.ICON_BUTTON_GAP, 0)
		last = info.button
	end
	window.title = Widget.CreateText(header, "TheQuestOneFontHeadline")
	window.title:SetPoint("LEFT", PAD, 0)
	window.title:SetPoint("RIGHT", last, "LEFT", -PAD, 0)
	window.title:SetText(opts.title or "")
end

local function CreateRail(window)
	local rail = CreateFrame("Frame", nil, window)
	rail:SetPoint("TOPLEFT")
	rail:SetPoint("BOTTOMLEFT")
	rail:SetWidth(Widget.RAIL_WIDTH + LINE)
	local fill = Widget.AddRound(window, "BACKGROUND", -6, Widget.RADIUS.window, rail)
	Widget.SetRoundCorners(fill, true, true, true, false)
	Widget.PaintSlices(fill, COLORS.surface)
	window.rail = rail
end

function Window:SetTitle(text)
	self.title:SetText(text)
end

local function AddAction(actions, button, side)
	button:SetParent(actions)
	if side == "LEFT" then
		-- its words start where the window's other text does
		button:SetPoint("LEFT", -Widget.BUTTON_PAD, 0)
	else
		button:SetPoint("RIGHT", actions.last or actions, actions.last and "LEFT" or "RIGHT", actions.last and -ACTION_GAP or 0, 0)
		actions.last = button
	end
	return button
end

function Window:AddActions()
	self.content:SetPoint("BOTTOMRIGHT", -(PAD + LINE), Widget.ACTIONS_HEIGHT + LINE)
	local actions = CreateFrame("Frame", nil, self)
	actions:SetHeight(Widget.CONTROL_HEIGHT)
	actions:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", self.left, PAD + LINE)
	actions:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(PAD + LINE), PAD + LINE)
	actions.line = Widget.CreateTexture(actions, "ARTWORK")
	Widget.SetColor(actions.line, COLORS.outlineVariant)
	actions.line:SetHeight(LINE)
	actions.line:SetPoint("TOPLEFT", 0, PAD)
	actions.line:SetPoint("TOPRIGHT", 0, PAD)
	actions.note = Widget.CreateText(actions, "TheQuestOneFontBody", "LEFT", COLORS.onSurfaceVariant)
	actions.note:SetPoint("LEFT")
	actions.Add = AddAction
	self.actions = actions
	return actions
end

---------------------------------------------------------------------------------------------------------------------
-- Showing, hiding and moving
---------------------------------------------------------------------------------------------------------------------

function Window:Show()
	self.closing = nil
	if not self:IsShown() then
		self:SetAlpha(0)
		self:FrameShow()
	end
	Anim.Fade(self, 1)
end

function Window:Hide()
	if not self:IsShown() or self.closing then
		return
	end
	self.closing = true
	Anim.Fade(self, 0, nil, self.HideNow)
end

-- Hides at once, without fading.
function Window:HideNow()
	Anim.Stop(self, "fade")
	self.closing = nil
	self:FrameHide()
end

-- Shows the window, or hides it while it is showing.
function Window:Toggle()
	if self:IsShown() and not self.closing then
		self:Hide()
	else
		self:Show()
	end
end

local function OnDragStop(self)
	self:StopMovingOrSizing()
	self:SetUserPlaced(false)
	Widget.SnapToPixels(self)
end

function Window:Init(opts)
	-- the game's own Show and Hide, which the fading ones above call in the end
	local frameMethods = getmetatable(self).__index
	self.FrameShow, self.FrameHide = frameMethods.Show, frameMethods.Hide
	self:SetSize(opts.width, opts.height)
	self:SetPoint("CENTER")
	self:SetFrameStrata("HIGH")
	self:SetToplevel(true)
	self:SetClampedToScreen(true)
	self:EnableMouse(true)
	self:SetMovable(true)
	self:RegisterForDrag("LeftButton")
	self:SetScript("OnDragStart", self.StartMoving)
	self:SetScript("OnDragStop", OnDragStop)
	Widget.AddPanel(self, Widget.RADIUS.window, COLORS.surfaceContainer)
	if opts.rail then
		CreateRail(self)
	end
	CreateHeader(self, opts)
	self.left = PAD + LINE + (opts.rail and Widget.RAIL_WIDTH or 0)
	self.content = CreateFrame("Frame", nil, self)
	self.content:SetPoint("TOPLEFT", self.left, -(LINE + self.header:GetHeight() + PAD))
	self.content:SetPoint("BOTTOMRIGHT", -(PAD + LINE), PAD + LINE)
	UISpecialFrames[#UISpecialFrames + 1] = opts.name
	self:FrameHide()
end
