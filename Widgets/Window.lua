-- A copy of Quartermaster's Widgets/Window.lua, made by tools/sync_widgets.py: change it there.
--[[
Window: every Quartermaster window (Part U). A 1 px Accent Deep outline, no drop shadow (Brad), Fill to Fill Deep
inside (UI-62), fully opaque, a faint picture of its own at the top right (opts.art), the header (Title Bar) lit from its top with the logo badge before the title,
a footer on the same Chrome (a status bar: context left, a passing message right; no buttons) and the content area between them. Windows follow the game's UI scale (UI-57). It fades in and out, sits in the row of open windows at the left of the screen, can be dragged, closes
on Escape, and hides when combat starts unless told to stay.

	local window = Widget.Window:New(UIParent, {
		name = "QuartermasterBagsWindow",            -- the global frame name the game needs (Escape closes it)
		title = "Bags", width = 624, height = 672,
		tabs = { { key = "buy", label = "Buy" }, ... }, onTab = function(key) ... end,   -- header tabs, at the right
		buttons = { { icon = "sort", tooltip = "Sort", onClick = fn }, ... },          -- icon buttons before swap
		swap = function() ... end,         -- the swap button: switch to the game's own window (A5.3)
		footerLeft = 144,                  -- every window has a status footer (34, text only; footer = false: none); beside a side
		                                   -- menu it starts footerLeft in from the window's edge
		contentPad = 6,                    -- room over and under the content (CONTENT_PAD, 12, when nil)
		art = "Bags",                      -- its picture: Media/Art<name>.tga
		pad = 24,                          -- from the window's sides to its header, content and footer (PAD when nil)
		left = 96,                         -- a column at the left (a menu): the header and content start after it
		position = "stack",                -- "stack" (default, UI-51), "center", "right", or a dock: { dock = "Bank" }
		stayInCombat = true,               -- stays open in combat (the bags); others hide when combat starts
	})
	window:SetTitle("Mailbox")
	window:SetTabs(tabs, "buy")   window:SelectTab("buy")   -- shows window[key] (a TabPage), hiding the others
	window.content   -- the content area: 12 in from the sides, 12 under the header and 12 over the footer or bottom
	window.footer    -- a Footer (Footer.lua): footer:Add(widget, "LEFT" or "RIGHT")

Positioning (UI-51 to UI-54): stacked windows sit vertically centred at the left of the screen, the newest at the far
left, pushing the others right; closing one closes the gap. Every move slides. A dragged window leaves the row until
it is closed and opened again. Side windows (Dock.lua) are locked right after the window of their host: they
can't be dragged on their own, and their left arrow (in place of the X) slides them under it.
]]

local QM = select(2, ...).UI
local ipairs, type, getmetatable, tinsert, tremove = ipairs, type, getmetatable, table.insert, table.remove
local Widget = QM.Widget
local Anim = QM.Anim
local COLORS = Widget.COLORS
local Window = Widget.Register("Window")

local SCREEN_MARGIN = Widget.SPACE.s32 -- from the screen's left edge to the first window
local WINDOW_GAP = Widget.SPACE.s16 -- between windows in the row, and from a window to its side window (Dock.lua)
Widget.WINDOW_GAP = WINDOW_GAP
local ART_WIDTH, ART_HEIGHT = 512, 384 -- Figma "Window Art"
local HEADER_ROW = -24 -- the middle of the header's 32 row (8 padding + 16), from the window's top
local BADGE_SIZE = Widget.SPACE.s24 -- the logo badge before a window's title

local windows = {} -- every window, to hide them when combat starts

---------------------------------------------------------------------------------------------------------------------
-- The row of windows at the left of the screen
---------------------------------------------------------------------------------------------------------------------

local Stack = {}
Widget.WindowStack = Stack
local row = {} -- the windows in the row, left to right

local function IndexOf(window)
	for i, frame in ipairs(row) do
		if frame == window then
			return i
		end
	end
end

-- Puts every window in the row in its place: a window that is already somewhere slides there, a new one appears there.
function Stack.Layout()
	local x = SCREEN_MARGIN
	for _, window in ipairs(row) do
		if window.placedInRow then
			Anim.Move(window, x, 0)
		else
			window:ClearAllPoints()
			window:SetPoint("LEFT", UIParent, "LEFT", x, 0)
			window.placedInRow = true
		end
		x = x + window:GetWidth() + (window.dockExtra or 0) + WINDOW_GAP -- dockExtra: its side windows (Dock.lua)
	end
end

function Stack.Remove(window)
	local index = IndexOf(window)
	if index then
		tremove(row, index)
		window.placedInRow = nil
		Stack.Layout()
	end
end

-- A new window goes at the far left; `after` puts it right after that window instead (a docked card).
function Stack.Add(window, after)
	if IndexOf(window) then
		tremove(row, IndexOf(window))
	end
	local index = after and IndexOf(after)
	tinsert(row, index and index + 1 or 1, window)
	Stack.Layout()
end

function Stack.Contains(window)
	return IndexOf(window) ~= nil
end

---------------------------------------------------------------------------------------------------------------------
-- The header
---------------------------------------------------------------------------------------------------------------------

-- The right side, right to left: close, swap, the icon buttons, then the tabs.
function Window:LayoutRight()
	local previous
	local function Place(region, gap)
		region:ClearAllPoints()
		if previous then
			region:SetPoint("RIGHT", previous, "LEFT", -(gap or Widget.GAP), 0)
		else
			region:SetPoint("RIGHT", self.header, "TOPRIGHT", 0, HEADER_ROW)
		end
		previous = region
	end
	for i = #self.rightButtons, 1, -1 do
		if self.rightButtons[i]:IsShown() then
			Place(self.rightButtons[i], Widget.SPACE.s4)
		end
	end
	for i = #self.tabButtons, 1, -1 do
		local tab = self.tabButtons[i]
		if tab:IsShown() then
			Place(tab)
		end
	end
end

local function AddHeaderButton(window, icon, tooltip, onClick)
	local button = Widget.IconButton:New(window.header, icon, onClick, tooltip):MakeAccent()
	window.rightButtons[#window.rightButtons + 1] = button
	return button
end

local function CreateHeader(window, opts)
	local header = CreateFrame("Frame", nil, window)
	local pad = opts.pad or Widget.PAD
	header:SetPoint("TOPLEFT", pad + (opts.left or 0), 0)
	header:SetPoint("TOPRIGHT", -pad, 0)
	header:SetHeight(Widget.TITLE_HEIGHT)
	window.header = header
	-- the logo badge before the title (not in a window with a side menu: that menu shows the logo)
	window.titleX = 0
	if not opts.left then
		window.badge = Widget.CreateTexture(header, "ARTWORK", 0, Widget.MEDIA.."Badge")
		window.badge:SetSize(BADGE_SIZE, BADGE_SIZE)
		window.badge:SetPoint("LEFT", header, "TOPLEFT", 0, HEADER_ROW)
		window.titleX = BADGE_SIZE + Widget.SPACE.s6
	end
	window.title = Widget.CreateText(header, "QuestCompletionGuideFontTitle")
	window.title:SetPoint("LEFT", header, "TOPLEFT", window.titleX, HEADER_ROW)
	window.title:SetText(opts.title or "")
	window.rightButtons, window.tabButtons = {}, {}
	-- buttons in the order they show, left to right: the module's, swap, close
	for _, info in ipairs(opts.buttons or {}) do
		info.button = AddHeaderButton(window, info.icon, info.tooltip, info.onClick)
	end
	if opts.swap then
		window.swap = AddHeaderButton(window, "swap", "Use the game's window", opts.swap)
	end
	if type(opts.position) == "table" then
		-- a side window: the left arrow slides it under its host's window (Dock.lua; Figma "Docked windows")
		window.close = Widget.IconButton:New(header, Widget.CHEVRON, function() QM.Dock.Hide(window) end, "Hide")
			:SetIconSize(12):MakeAccent()
		Widget.PointChevron(window.close.icon, "left")
	else
		window.close = Widget.IconButton:New(header, Widget.CLOSE, function() window:Hide() end)
			:SetIconSize(18):MakeAccent()
	end
	window.rightButtons[#window.rightButtons + 1] = window.close
end

function Window:SetTitle(text)
	self.title:SetText(text)
end

---------------------------------------------------------------------------------------------------------------------
-- Tabs (UI-02, UI-56)
---------------------------------------------------------------------------------------------------------------------

-- tabs: { { key, label, spell = "Tailoring" (optional: the tab casts it when clicked, see SecureCover) }, ... }
function Window:SetTabs(tabs, selectedKey)
	self.tabs = tabs
	for i, info in ipairs(tabs) do
		local tab = self.tabButtons[i]
		if not tab then
			tab = Widget.Tab:New(self.header, "", function(clicked)
				if self.onTab then
					self.onTab(clicked.key, clicked.info)
				end
			end)
			self.tabButtons[i] = tab
		end
		tab.key, tab.info = info.key, info
		tab:SetLabel(info.label)
		Widget.SetSecureSpell(tab, info.spell and info.key ~= selectedKey and info.spell or nil)
		tab:Show()
	end
	for i = #tabs + 1, #self.tabButtons do
		self.tabButtons[i]:Hide()
		Widget.SetSecureSpell(self.tabButtons[i], nil)
	end
	self:LayoutRight()
	if selectedKey then
		self:SelectTab(selectedKey)
	end
end

-- Marks the tab and shows its page (window[key]), fading it in; the other tabs' pages hide.
function Window:SelectTab(key)
	for _, tab in ipairs(self.tabButtons) do
		if tab:IsShown() then
			tab:SetSelected(tab.key == key)
			local page = self[tab.key]
			if page and page ~= self.content then
				if tab.key == key then
					if not page:IsShown() then
						page:SetAlpha(0)
						page:Show()
						Anim.Fade(page, 1)
					end
				else
					page:Hide()
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Showing, hiding and moving (UI-50 to UI-54)
---------------------------------------------------------------------------------------------------------------------

local function Place(window)
	local position = window.position
	if position == "center" then
		window:ClearAllPoints()
		window:SetPoint("CENTER")
	elseif position == "right" then
		window:ClearAllPoints()
		window:SetPoint("RIGHT", UIParent, "RIGHT", -SCREEN_MARGIN, 0)
	elseif type(position) == "table" then
		QM.Dock.Place(position.dock)
	elseif not window.dragged then
		Stack.Add(window)
	end
end

function Window:Show()
	if type(self.position) == "table" then
		-- a side window: shown only while the player has not hidden it beside its host's window, and left alone mid-slide
		self.dockWanted = true
		if QM.Dock.IsHidden(self) then
			if self:IsShown() and not self.sliding and not self.closing then
				QM.Dock.HideSoon(self) -- it emptied while showing: its empty message shows, then it slides under
			else
				QM.Dock.Place(self.position.dock)
			end
			return
		elseif self.sliding == "in" then
			QM.Dock.Show(self) -- refilled while sliding under: it slides back out (else it would vanish with no tab)
			return
		elseif self.sliding then
			return
		end
	end
	self.closing = nil
	Anim.Stop(self, "fade")
	if not self:IsShown() then
		self:SetAlpha(0)
		self.FrameShow(self)
		Place(self)
	end
	Anim.Fade(self, 1)
end

function Window:Hide()
	local docked = type(self.position) == "table"
	if docked then
		self.dockWanted, self.dockShownEmpty = nil, nil
	end
	if not self:IsShown() or self.closing then
		if docked then
			QM.Dock.Place(self.position.dock) -- its tab goes too
		end
		return
	end
	-- marked closing before the dock is placed again, so a side window whose host is gone never joins the window row
	self.closing = true
	if docked then
		QM.Dock.StopSlide(self) -- a slide out would keep setting its alpha against the fade
		QM.Dock.Place(self.position.dock)
	else
		QM.Dock.HostHiding(self) -- its side windows close with it (Escape closes both)
	end
	Anim.Fade(self, 0, nil, function()
		self.closing = nil
		self.FrameHide(self)
	end)
end

-- Whether Escape closes the window (named windows do unless told not to).
function Window:SetEscapeCloses(on)
	local name = self:GetName()
	if not name then
		return
	end
	for i = #UISpecialFrames, 1, -1 do
		if UISpecialFrames[i] == name then
			tremove(UISpecialFrames, i)
		end
	end
	if on then
		UISpecialFrames[#UISpecialFrames + 1] = name
	end
end

-- Shows the window, or hides it while it is showing (a slash command or a button that opens and closes it).
function Window:Toggle()
	if self:IsShown() and not self.closing then
		self:Hide()
	else
		self:Show()
	end
end

-- Hides at once, without fading (a window that must be gone this frame).
function Window:HideNow()
	Anim.Stop(self, "fade")
	self.closing = nil
	self.FrameHide(self)
end

local function OnHide(self)
	self.dragged = nil
	Stack.Remove(self)
	if type(self.position) == "table" then
		QM.Dock.OnHide(self)
	end
end

-- A dragged window leaves the row until it is closed and opened again. A side window drags its host's window instead
-- (only Quartermaster's: the game places its own); its side windows follow, anchored to it.
local function OnDragStart(self)
	if type(self.position) == "table" then
		local host = self.dockHost
		if host and host.isQMWindow and host:IsMovable() then
			self.dragTarget = host
			OnDragStart(host)
		end
		return
	end
	if not self.dragged and Stack.Contains(self) then
		self.dragged = true
		Stack.Remove(self)
	end
	self.dragged = true
	Anim.Stop(self, "move")
	self:StartMoving()
end

local function OnDragStop(self)
	if self.dragTarget then
		local host = self.dragTarget
		self.dragTarget = nil
		OnDragStop(host)
		return
	end
	self:StopMovingOrSizing()
	self:SetUserPlaced(false)
	Widget.SnapToPixels(self)
end

---------------------------------------------------------------------------------------------------------------------

function Window:MakeFrame(parent, opts)
	return CreateFrame("Frame", opts.name, parent)
end

-- The picture behind a window (Figma "Window Art"), top right, behind the title bar and the cards; it fades out to the
-- left and the bottom by itself. A window narrower than the picture shows its right part.
local function AddArt(window, name, room)
	local width = math.min(ART_WIDTH, room)
	local art = Widget.CreateTexture(window, "BACKGROUND", -6, Widget.MEDIA.."Art"..name)
	art:SetPoint("TOPRIGHT", -Widget.OUTLINE, -Widget.OUTLINE)
	art:SetSize(width, ART_HEIGHT)
	art:SetTexCoord(1 - width / ART_WIDTH, 1, 0, 1)
	art:SetAlpha(QM.Config.opacity.windowArt)
	window.art = art
end

function Window:Init(opts)
	-- the game's own Show and Hide, which the fading ones above call in the end
	local frameMethods = getmetatable(self).__index
	self.FrameShow, self.FrameHide = frameMethods.Show, frameMethods.Hide
	self:SetSize(opts.width, opts.height)
	self.position = opts.position or "stack"
	self.isQMWindow = true
	self.dockName = opts.title -- a side window's tab: "Show Queue"
	self:SetFrameStrata("HIGH")
	self:SetToplevel(true)
	self:SetClampedToScreen(true)
	self:EnableMouse(true)
	self:SetMovable(true)
	self:RegisterForDrag("LeftButton")
	self:SetScript("OnDragStart", OnDragStart)
	self:SetScript("OnDragStop", OnDragStop)
	self:HookScript("OnHide", OnHide)
	self.stayInCombat = opts.stayInCombat
	Widget.PaintSlices(Widget.AddFrame(self, "BACKGROUND", -5), COLORS.accentDeep)
	Widget.SetFlat(self, COLORS.window, -7)
	self.flatFill:ClearAllPoints()
	self.flatFill:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	self.flatFill:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
	Widget.SetGradient(self.flatFill, COLORS.window, COLORS.windowDeep)
	if opts.art then
		AddArt(self, opts.art, opts.width - 2 * Widget.OUTLINE)
	end
	-- the title bar: a light that fades down across the whole top, with a Border line under it
	self.titleBar = Widget.CreateTexture(self, "BACKGROUND", -5)
	self.titleBar:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	self.titleBar:SetPoint("TOPRIGHT", -Widget.OUTLINE, -Widget.OUTLINE)
	self.titleBar:SetHeight(Widget.TITLE_HEIGHT - Widget.OUTLINE)
	Widget.SetGradient(self.titleBar, COLORS.headerGlow, COLORS.headerGlowEnd)
	local titleRule = Widget.CreateTexture(self, "BACKGROUND", -4)
	titleRule:SetPoint("BOTTOMLEFT", self.titleBar, "BOTTOMLEFT")
	titleRule:SetPoint("BOTTOMRIGHT", self.titleBar, "BOTTOMRIGHT")
	titleRule:SetHeight(Widget.LINE)
	Widget.SetColor(titleRule, COLORS.border)
	CreateHeader(self, opts)
	-- every window has a footer: a status bar of text only (context on the left, a passing message on the right);
	-- action buttons go in an ActionRow under the cards. opts.footer = false leaves it out.
	local footerHeight = opts.footer ~= false and Widget.STATUS_HEIGHT or 0
	if opts.footer ~= false then
		self.footer = Widget.Footer:New(self, opts.footerLeft, opts.pad, footerHeight)
	end
	local pad = opts.pad or Widget.PAD
	local contentPad = opts.contentPad or Widget.CONTENT_PAD
	self.content = Widget.Container:New(self)
	self.content:SetPoint("TOPLEFT", pad + (opts.left or 0), -(Widget.TITLE_HEIGHT + contentPad))
	self.content:SetPoint("BOTTOMRIGHT", -pad, footerHeight + contentPad)
	self.onTab = opts.onTab
	if opts.tabs then
		self:SetTabs(opts.tabs)
	end
	self:LayoutRight()
	-- Escape closes named windows; a side window goes with its host's window instead
	if opts.name and type(self.position) ~= "table" then
		UISpecialFrames[#UISpecialFrames + 1] = opts.name
	end
	windows[#windows + 1] = self
	self.FrameHide(self)
end

-- At once, not faded: combat lockdown starts right after this event, and a window holding a secure button can only
-- be hidden before it.
QM.RegisterEvent("PLAYER_REGEN_DISABLED", function()
	for _, window in ipairs(windows) do
		if not window.stayInCombat and window:IsShown() then
			window:HideNow()
		end
	end
end)

