--[[
Dropdown: a field that shows what is chosen, and opens a menu to choose from.

	local dropdown = Widget.Dropdown:New(parent, { width = 160, maxRows = 13, onPick = function(value) ... end,
		getItems = function() return { ... } end })      -- what the menu has when it opens (Menu.lua)
	-- side = "BOTTOMRIGHT": the menu's right edge under the field's, for a field at the right of a window
	dropdown:SetText("Stranglethorn Vale", "Here")     -- and a small quiet word after it
	dropdown.menu
]]

local QM = select(2, ...).UI
local ceil, min = math.ceil, math.min
local Widget = QM.Widget
local Dropdown = Widget.Register("Dropdown")
Dropdown.frameType = "Button"

local PAD, GAP = Widget.SPACE.s12, Widget.SPACE.s8

function Dropdown:Init(opts)
	self:SetSize(opts.width, Widget.CONTROL_HEIGHT)
	Widget.AddField(self)
	self.clickable, self.Paint = true, self.PaintField
	self.chevron = Widget.CreateIcon(self, "down")
	self.chevron:SetPoint("RIGHT", -PAD, 0)
	self.label = Widget.CreateText(self)
	self.label:SetPoint("LEFT", PAD, 0)
	self.label:SetPoint("RIGHT", self.chevron, "LEFT", -GAP, 0)
	self.note = Widget.CreateText(self, "TheQuestOneFontSmall", "LEFT", Widget.COLORS.onSurfaceVariant)
	self.room = opts.width - 2 * PAD - Widget.ICON_SIZE - GAP
	self.menu = Widget.Menu:New(self, opts.menuWidth or opts.width, { keep = { self }, maxRows = opts.maxRows })
	self.menu:SetScript("OnShow", function() self:SetActive(true) end)
	self.menu:SetScript("OnHide", function() self:SetActive(false) end)
	Widget.PaintOnStateChange(self)
	self:SetScript("OnClick", function()
		self.menu:Toggle(self, opts.side or "BOTTOMLEFT", opts.getItems())
	end)
	self:HookScript("OnHide", function() self.menu:Hide() end)
	self:Paint()
end

function Dropdown:SetActive(active)
	self.active = active
	Widget.SetIcon(self.chevron, active and "up" or "down")
	self:Paint()
end

function Dropdown:SetText(text, note)
	self.label:SetText(text)
	self.note:SetText(note or "")
	self.note:SetPoint("LEFT", PAD + min(ceil(self.label:GetStringWidth()), self.room) + GAP, 0)
end
