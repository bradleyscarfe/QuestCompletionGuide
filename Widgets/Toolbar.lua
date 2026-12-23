-- A copy of Quartermaster's Widgets/Toolbar.lua, made by tools/sync_widgets.py: change it there.
--[[
Toolbar: the controls above a card (Figma "Toolbar row"): filter tabs at the left, toolbar buttons (search, columns,
"...") at the right, 32 tall, no border, 10 above the card under it. Controls never sit inside cards.

	local bar = Widget.Toolbar:New(parent, width)
	bar:SetFilters({ { key = "all", text = "All" }, { key = "sold", text = "Sold" } }, "all", function(key) end)
	local search = bar:AddButton("search", "Search", function(button) end)   -- right to left, 6 apart
	bar:AddSearch(searchBox)    -- the search icon opens searchBox (made on the toolbar) across the row
	bar:SetFilter("sold")
	bar:SetToggles(filters, { mats = true }, function(key) end)   -- tabs that switch on and off on their own
	bar:SetActiveKeys({ mats = true, recipes = true })

Filter Tab: 24 tall, 8 padding; active = a tan wash and a Medium Accent label; inactive = no face, Muted label.
Toolbar Button: 24 square, the Button face in a 1 px Rule, a 16 Accent icon (Text under the mouse).
]]

local QM = select(2, ...).UI
local ipairs, ceil = ipairs, math.ceil
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Toolbar = Widget.Register("Toolbar")

Widget.TOOLBAR_HEIGHT = Widget.SPACE.s32
local CONTROL = Widget.SPACE.s24
Widget.TOOLBAR_CONTROL = CONTROL -- a toolbar button (square) and a filter tab's height
local TAB_PAD = Widget.SPACE.s8
local GAP = Widget.SPACE.s6

local function PaintFilter(tab)
	local active = tab.active
	tab.face:SetShown(active)
	tab.label:SetFontObject(active and "QuestCompletionGuideFontBodyMedium" or "QuestCompletionGuideFontBody")
	Widget.SetTextColor(tab.label, active and COLORS.accent or tab.hovered and COLORS.text or COLORS.textMuted)
end

function Toolbar:Init(width)
	self:SetSize(width, Widget.TOOLBAR_HEIGHT)
	self.filters, self.buttons = {}, {}
	self.right = 0
end

-- The filter tabs, left to right; onPick(key) when one is clicked.
function Toolbar:SetFilters(filters, selected, onPick)
	self.onFilter = onPick
	local x = 0
	for i, info in ipairs(filters) do
		local tab = self.filters[i]
		if not tab then
			tab = CreateFrame("Button", nil, self)
			tab:SetHeight(CONTROL)
			tab.face = Widget.CreateRound(tab, "BACKGROUND", 0, 4)
			Widget.PlaceSlices(tab.face, tab)
			Widget.PaintSlices(tab.face, COLORS.accentWash, COLORS.selected)
			function tab.face:SetShown(shown) Widget.ShowSlices(self, shown) end
			tab.label = Widget.CreateText(tab, "QuestCompletionGuideFontBody", "CENTER")
			tab.label:SetPoint("CENTER")
			tab:SetScript("OnEnter", function(t) t.hovered = true PaintFilter(t) end)
			tab:SetScript("OnLeave", function(t) t.hovered = false PaintFilter(t) end)
			tab:SetScript("OnClick", function(t)
				if not self.toggles then
					self:SetFilter(t.key)
				end
				if self.onFilter then
					self.onFilter(t.key)
				end
			end)
			self.filters[i] = tab
		end
		tab.key = info.key
		tab.label:SetFontObject("QuestCompletionGuideFontBodyMedium") -- measured at the active weight, so tabs never move
		tab.label:SetText(info.text)
		tab:SetWidth(ceil(tab.label:GetStringWidth()) + 2 * TAB_PAD)
		tab:ClearAllPoints()
		tab:SetPoint("LEFT", x, 0)
		tab:Show()
		x = x + tab:GetWidth() + GAP
	end
	for i = #filters + 1, #self.filters do
		self.filters[i]:Hide()
	end
	self:SetFilter(selected)
end

-- Filter tabs that each switch on and off (several can be on): onToggle(key) on a click; the caller then passes the
-- keys that are on to SetActiveKeys.
function Toolbar:SetToggles(filters, active, onToggle)
	self.toggles = true
	self:SetFilters(filters, nil, onToggle)
	self:SetActiveKeys(active)
end

function Toolbar:SetActiveKeys(active)
	for _, tab in ipairs(self.filters) do
		tab.active = active[tab.key] and true or false
		PaintFilter(tab)
	end
end

function Toolbar:SetFilter(key)
	self.filter = key
	for _, tab in ipairs(self.filters) do
		tab.active = tab.key == key
		PaintFilter(tab)
	end
end

local function PaintButton(button)
	Widget.SetFlatColor(button, button.hovered and COLORS.buttonHover or COLORS.button)
	Widget.SetColor(button.icon, (button.hovered or button.on) and COLORS.text or COLORS.accent)
end

-- A toolbar button, placed right to left from the toolbar's right edge. icon: a Media/Icons name.
function Toolbar:AddButton(icon, tooltip, onClick)
	local button = CreateFrame("Button", nil, self)
	button:SetSize(CONTROL, CONTROL)
	button:SetPoint("RIGHT", -self.right, 0)
	self.right = self.right + CONTROL + GAP
	Widget.SetFlat(button, COLORS.button, -7)
	button.flatFill:ClearAllPoints()
	button.flatFill:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	button.flatFill:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
	button.ring = Widget.CreateOutline(button, "BORDER", 0, button)
	Widget.PaintSlices(button.ring, COLORS.rule)
	button.icon = Widget.CreateTexture(button, "ARTWORK")
	button.icon:SetSize(16, 16)
	button.icon:SetPoint("CENTER")
	Widget.SetIcon(button.icon, icon)
	button.tooltip = tooltip
	button.Paint = PaintButton
	button:SetScript("OnEnter", function(b)
		b.hovered = true
		b:Paint()
		if b.tooltip then
			GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
			GameTooltip:SetText(b.tooltip, 1, 1, 1)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", function(b)
		b.hovered = false
		b:Paint()
		GameTooltip:Hide()
	end)
	button:SetScript("OnClick", onClick)
	button:Paint()
	self.buttons[#self.buttons + 1] = button
	return button
end

-- The search icon: opens `box` (a SearchBox made on the toolbar) across the row, over the filter tabs, and focuses it;
-- clicking again with the box empty closes it. The box stays open while it holds text.
function Toolbar:AddSearch(box)
	local holder = box.holder or box
	local function ShowSearch(shown)
		holder:SetShown(shown)
		for _, tab in ipairs(self.filters) do
			tab:SetAlpha(shown and 0 or 1)
			tab:EnableMouse(not shown)
		end
		self.searchButton.on = shown
		self.searchButton:Paint()
	end
	local button = self:AddButton("search", "Search", function()
		if holder:IsShown() and box:GetText() == "" then
			ShowSearch(false)
		else
			holder:ClearAllPoints()
			holder:SetPoint("LEFT", self, "LEFT", 0, 0)
			holder:SetPoint("RIGHT", self, "RIGHT", -self.right, 0)
			ShowSearch(true)
			box:SetFocus()
		end
	end)
	self.searchButton = button
	holder:Hide()
	box:HookScript("OnEditFocusLost", function()
		if box:GetText() == "" then
			ShowSearch(false)
		end
	end)
	return button
end
