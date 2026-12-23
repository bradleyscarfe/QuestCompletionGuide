-- A copy of Quartermaster's Widgets/EditBox.lua, made by tools/sync_widgets.py: change it there.
--[[
EditBox: a text field (UI-24): no border, the Button fill, muted placeholder text while it is empty and a 2 Accent
border while you type.

	local box = Widget.EditBox:New(parent, width, height, "Recipient", multiLine, function(text, typed) ... end)
	box.holder:SetPoint("TOPLEFT", 16, -64)   -- place the field by its holder
	box:GetText()   box:SetText("")   box:Focus()   box:SetFieldText(text)

The widget is the game's own text box (an EditBox), so every text box function works on it directly. It sits inside
box.holder, the field's fill and border, which is what you place and size. height defaults to FIELD_HEIGHT.
onChange(text, typed) runs every time the text changes; typed is true when the player typed it.
SearchBox and Field are built on it.
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS
local EditBox = Widget.Register("EditBox")

function EditBox:MakeFrame(parent, width, height)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(width, height or Widget.FIELD_HEIGHT)
	local box = CreateFrame("EditBox", nil, holder)
	box.holder = holder
	return box
end

local function FocusBox(holder)
	holder.box:SetFocus()
end

function EditBox:Init(_, _, placeholder, multiLine, onChange)
	local holder = self.holder
	holder.box = self
	Widget.AddWell(holder) -- the recessed field (UI-24); its edge turns Accent while typing
	self:SetPoint("TOPLEFT", Widget.SPACE.s10, multiLine and -6 or 0)
	self:SetPoint("BOTTOMRIGHT", -Widget.SPACE.s10, multiLine and 6 or 0)
	self:SetFontObject("QuestCompletionGuideFontBody")
	self:SetAutoFocus(false)
	self:SetMultiLine(multiLine or false)
	if multiLine then
		-- a click anywhere in a tall field types into it, not only on its lines of text
		self:SetJustifyV("TOP")
		holder:EnableMouse(true)
		holder:SetScript("OnMouseDown", FocusBox)
	else
		self:SetScript("OnEnterPressed", self.ClearFocus)
	end
	self.placeholder = Widget.CreateText(holder, "QuestCompletionGuideFontBody")
	self.placeholder:SetPoint(multiLine and "TOPLEFT" or "LEFT", self, multiLine and "TOPLEFT" or "LEFT", 0, 0)
	self.placeholder:SetText(placeholder or "")
	Widget.SetTextColor(self.placeholder, COLORS.textMuted)
	self:SetScript("OnEscapePressed", self.ClearFocus)
	self:SetScript("OnEditFocusGained", function() Widget.SetWellState(holder, "focus") end)
	self:SetScript("OnEditFocusLost", function() Widget.SetWellState(holder, "normal") end)
	self:SetScript("OnTextChanged", function(_, typed)
		local text = self:GetText()
		self.placeholder:SetShown(text == "")
		if self.clear then
			self.clear:SetShown(text ~= "")
		end
		if onChange then
			onChange(text, typed)
		end
	end)
end

-- Shows a saved value, unless the player is typing in the field right now.
function EditBox:SetFieldText(text)
	if not self:HasFocus() then
		self:SetText(text or "")
	end
end

-- Puts the cursor in the field with its text selected, so typing replaces it.
function EditBox:Focus()
	self:SetFocus()
	self:HighlightText()
end

-- A short error in the Danger colour directly under the field (UI-28); nil clears it. The field's own height does not
-- change: the error sits in the room under it.
function EditBox:SetError(text)
	if not self.error then
		self.error = Widget.CreateText(self.holder, "QuestCompletionGuideFontSmall")
		self.error:SetPoint("TOPLEFT", self.holder, "BOTTOMLEFT", 0, -Widget.SPACE.s2)
		Widget.SetTextColor(self.error, COLORS.danger)
	end
	self.error:SetText(text or "")
	self.error:SetShown(text ~= nil)
end

-- A field that takes an item dropped on it (STK-02, GRP-02): dragging an item from the bags onto it, or clicking it
-- while an item is on the cursor, puts the item's link in it. Shift-click is not used: in the bags it splits a stack.
local function OnItemDrop(self)
	local kind, _, link = GetCursorInfo()
	if kind == "item" and link then
		self:SetText(link)
		ClearCursor()
		self:SetFocus()
	end
end

function EditBox:AcceptItemDrops()
	self:SetScript("OnReceiveDrag", OnItemDrop)
	self:HookScript("OnMouseDown", function(box)
		if CursorHasItem() then
			OnItemDrop(box)
		end
	end)
end
