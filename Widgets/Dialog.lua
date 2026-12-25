--[[
Dialog: one question over everything, the rest of the screen dimmed behind it. Escape, or a click beside it, is Cancel.

	Widget.Ask({ title = "Change to light?", text = "The interface reloads, which takes a moment.", action = "Reload",
		onAccept = function() ... end })
]]

local QM = select(2, ...).UI
local Widget = QM.Widget
local COLORS = Widget.COLORS

local WIDTH, PAD, NAME = 360, Widget.SPACE.s24, "TheQuestOneDialog"
local TITLE, BODY_GAP, BUTTONS_GAP, BUTTON_GAP = 32, Widget.SPACE.s16, Widget.SPACE.s24, Widget.SPACE.s12
local scrim, dialog

local function Create()
	scrim = CreateFrame("Button", NAME, UIParent) -- over the screen: a click on it cancels
	scrim:SetFrameStrata("FULLSCREEN_DIALOG")
	scrim:SetAllPoints(UIParent)
	Widget.SetFlat(scrim, COLORS.scrim)
	scrim:SetScript("OnClick", scrim.Hide)
	scrim:Hide()
	UISpecialFrames[#UISpecialFrames + 1] = NAME
	dialog = CreateFrame("Frame", nil, scrim)
	dialog:EnableMouse(true)
	dialog:SetPoint("CENTER")
	Widget.AddPanel(dialog, Widget.RADIUS.window, COLORS.surfaceContainer)
	dialog.title = Widget.CreateText(dialog, "TheQuestOneFontHeadline")
	dialog.title:SetPoint("TOPLEFT", PAD, -(PAD + 4))
	dialog.title:SetWidth(WIDTH - 2 * PAD)
	dialog.text = Widget.Wrap(Widget.CreateText(dialog, "TheQuestOneFontBody", "LEFT", COLORS.onSurfaceVariant), "TheQuestOneFontBody")
	dialog.text:SetPoint("TOPLEFT", PAD, -(PAD + TITLE + BODY_GAP + 3))
	dialog.text:SetWidth(WIDTH - 2 * PAD)
	dialog.accept = Widget.Button:New(dialog, { label = "", kind = "filled", onClick = function()
		scrim:Hide()
		dialog.onAccept()
	end })
	dialog.accept:SetPoint("BOTTOMRIGHT", -PAD, PAD)
	dialog.cancel = Widget.Button:New(dialog, { label = "Cancel", onClick = function() scrim:Hide() end })
	dialog.cancel:SetPoint("RIGHT", dialog.accept, "LEFT", -BUTTON_GAP, 0)
	scrim.dialog = dialog
end

function Widget.Ask(opts)
	if not scrim then
		Create()
	end
	dialog.title:SetText(opts.title)
	dialog.text:SetText(opts.text)
	dialog.accept:SetLabel(opts.action)
	dialog.onAccept = opts.onAccept
	dialog:SetSize(WIDTH, 2 * PAD + TITLE + BODY_GAP + Widget.TextHeight(dialog.text) + BUTTONS_GAP + Widget.CONTROL_HEIGHT)
	scrim:Show()
	return scrim
end
