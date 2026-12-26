--[[
SearchBox: a field to type in, with a magnifier before it and an X behind it once there is something to clear.

	local search = Widget.SearchBox:New(parent, width, "Quest name", function(text) ... end)
	search.holder:SetPoint("TOPLEFT", 16, -48)   -- placed by its field
	search:GetText()   search:SetText("")

The widget is the game's own text box, so all of its functions work on it. The function runs whenever the text changes.
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local SearchBox = Widget.Register("SearchBox")

local PAD, GAP = Widget.SPACE.s12, Widget.SPACE.s8

function SearchBox:MakeFrame(parent, width)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(width, Widget.CONTROL_HEIGHT)
	local box = CreateFrame("EditBox", nil, holder)
	box.holder = holder
	return box
end

function SearchBox:Init(_, hint, onChange)
	local holder = self.holder
	Widget.AddField(holder)
	holder:PaintField()
	holder.icon = Widget.CreateIcon(holder, "search")
	holder.icon:SetPoint("LEFT", PAD, 0)
	self:SetPoint("TOPLEFT", PAD + Widget.ICON_SIZE + GAP, 0)
	self:SetPoint("BOTTOMRIGHT", -Widget.CONTROL_HEIGHT, 0)
	self:SetFontObject("TheQuestOneFontBody")
	self:SetAutoFocus(false)
	self.hint = Widget.CreateText(holder, "TheQuestOneFontBody", "LEFT", COLORS.onSurfaceVariant)
	self.hint:SetPoint("LEFT", self, "LEFT")
	self.hint:SetText(hint)
	self.clear = Widget.IconButton:New(holder, "close", function()
		self:SetText("")
		self:ClearFocus()
	end)
	self.clear:SetPoint("RIGHT")
	self.clear:Hide()
	self:SetScript("OnEnterPressed", self.ClearFocus)
	self:SetScript("OnEscapePressed", self.ClearFocus)
	local function SetActive(active)
		return function()
			holder.active = active
			holder:PaintField()
		end
	end
	self:SetScript("OnEditFocusGained", SetActive(true))
	self:SetScript("OnEditFocusLost", SetActive(false))
	self:SetScript("OnTextChanged", function()
		local text = self:GetText()
		self.hint:SetShown(text == "")
		self.clear:SetShown(text ~= "")
		onChange(text)
	end)
end
