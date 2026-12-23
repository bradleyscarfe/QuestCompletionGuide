-- A copy of Quartermaster's Widgets/Dropdown.lua, made by tools/sync_widgets.py: change it there.
--[[
Dropdown: a field-like button (UI-27: 200 wide in a form) showing the chosen option, that opens a Menu listing them all
(scrolling past maxRows). The list is as wide as the field, 2 under it; the chosen option has a tan tick, the one under
the mouse a faint tint.

	local dropdown = Widget.Dropdown:New(parent, { width = 160, maxRows = 8, onPick = function(value) ... end })
	dropdown:SetOptions({ { value = 12, text = "12 Hours" }, ... })
	dropdown:SetValue(12)   dropdown.value

The first option is chosen when the value is not one of them.
]]

local QM = select(2, ...).UI
local ipairs, min, max = ipairs, math.min, math.max
local Widget = QM.Widget
local COLORS = Widget.COLORS
local Dropdown = Widget.Register("Dropdown")
Dropdown.frameType = "Button"

local function OnClick(self)
	local menu = self.menu
	if menu:IsShown() then
		menu:Hide()
		return
	end
	Widget.SetWellState(self, "focus")
	Widget.PointChevron(self.chevron, "up")
	-- open scrolled so the chosen option shows
	local rows = #menu.rows
	for index, option in ipairs(self.options) do
		if option.value == self.value then
			menu.offset = min(max(index - rows, 0), max(#self.options - rows, 0))
		end
	end
	self:UpdateMenu()
	menu:Show()
end

local function OnEnable(self)
	Widget.SetTextColor(self.label, COLORS.text)
	Widget.SetColor(self.chevron, COLORS.textMuted)
	Widget.SetWellState(self, "normal")
end

local function OnDisable(self)
	Widget.SetTextColor(self.label, COLORS.textDisabled)
	Widget.SetColor(self.chevron, COLORS.textDisabled)
	Widget.SetWellState(self, "disabled")
	self.menu:Hide()
end

local OPTION_ROW = Widget.MENU_ROW
local LIST_PAD = Widget.MENU_PAD -- the options sit this far inside the list's 1 px outline
local MENU_GAP = Widget.SPACE.s2 -- between the field and its open list

function Dropdown:Init(opts)
	self:SetSize(opts.width, Widget.FIELD_HEIGHT)
	Widget.AddWell(self) -- the field style (UI-24b)
	self.label = Widget.CreateText(self, "QuestCompletionGuideFontBody")
	self.label:SetPoint("LEFT", Widget.SPACE.s10, 0)
	self.label:SetPoint("RIGHT", -28, 0)
	self.chevron = Widget.CreateChevron(self)
	self.chevron:SetPoint("RIGHT", -Widget.SPACE.s10, 0)
	self.options = {}
	local menu = Widget.Menu:New(self, opts.width, { self })
	-- exactly as wide as the field, just under it
	menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -MENU_GAP)
	menu:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -MENU_GAP)
	menu:HookScript("OnHide", function()
		if self:IsEnabled() then
			Widget.SetWellState(self, "normal")
		end
		Widget.PointChevron(self.chevron, "down")
	end)
	menu.offset, menu.rows = 0, {}
	for i = 1, opts.maxRows or 8 do
		local row = Widget.CreateMenuItem(menu) -- the shared Menu Item: Hover under the mouse, a tick on the chosen one
		row:SetPoint("TOPLEFT", LIST_PAD, -LIST_PAD - (i - 1) * OPTION_ROW)
		row:SetPoint("RIGHT", menu, "RIGHT", -LIST_PAD, 0)
		row:SetScript("OnClick", function(clicked)
			menu:Hide()
			self:SetValue(clicked.option.value)
			if opts.onPick then
				opts.onPick(self.value)
			end
		end)
		menu.rows[i] = row
	end
	menu:EnableMouseWheel(true)
	menu:SetScript("OnMouseWheel", function(_, delta)
		menu.offset = min(max(menu.offset - delta, 0), max(#self.options - #menu.rows, 0))
		self:UpdateMenu()
	end)
	self.menu = menu
	self:SetScript("OnClick", OnClick)
	self:SetScript("OnEnable", OnEnable)
	self:SetScript("OnDisable", OnDisable)
	self:SetScript("OnHide", function() menu:Hide() end)
end

function Dropdown:SetOptions(options)
	self.options = options
	self.menu.offset = 0
	self:SetValue(self.value)
end

function Dropdown:SetValue(value)
	local chosen = self.options[1]
	for _, option in ipairs(self.options) do
		if option.value == value then
			chosen = option
		end
	end
	self.value = chosen and chosen.value
	self.label:SetText(chosen and chosen.text or "")
end

function Dropdown:UpdateMenu()
	local menu = self.menu
	for i, row in ipairs(menu.rows) do
		local option = self.options[menu.offset + i]
		row.option = option
		if option then
			local chosen = option.value == self.value
			row.text:SetText(option.text)
			row.tick:SetShown(chosen) -- only hover tints a row; the tick marks the chosen one
			row.hovered = false
			row:Paint()
		end
		row:SetShown(option ~= nil)
	end
	menu:SetHeight(min(#self.options, #menu.rows) * OPTION_ROW + 2 * LIST_PAD)
end
