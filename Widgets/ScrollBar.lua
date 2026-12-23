-- A copy of Quartermaster's Widgets/ScrollBar.lua, made by tools/sync_widgets.py: change it there.
--[[
ScrollBar: the thin scroll thumb at the right of a list. No track behind it, and it only shows while the mouse is
over the list.

	list.thumb = Widget.CreateThumb(list)
	Widget.UpdateThumb(list.thumb, list, trackTop, trackHeight, offset, maxOffset, visible, total, x)

UpdateThumb places it for the list's scroll position: offset of maxOffset, `visible` of `total` lines showing, the
track `trackHeight` tall from `trackTop` down, `x` out from the list's right edge.
Whether the mouse is over the list is checked on a small frame of its own, which only runs while the list can
scroll (hidden otherwise, so it costs nothing).
]]

local QM = select(2, ...).UI
local floor, max = math.floor, math.max
local Widget = QM.Widget

local CHECK_EVERY = 0.05 -- seconds between mouse-over checks
local WIDTH = 4

function Widget.CreateThumb(list)
	-- a slim tan pill, with no track (UI-33a)
	local thumb = CreateFrame("Frame", nil, list)
	thumb:SetFrameLevel(list:GetFrameLevel() + 20)
	local pill = Widget.CreateRound(thumb, "OVERLAY", 1, WIDTH / 2)
	Widget.PlaceSlices(pill, thumb)
	Widget.PaintSlices(pill, Widget.COLORS.scrollThumb, Widget.COLORS.scrollThumbDeep)
	thumb:SetWidth(WIDTH)
	thumb:Hide()
	local watcher = CreateFrame("Frame", nil, list)
	watcher:Hide()
	local waited = 0
	watcher:SetScript("OnUpdate", function(_, elapsed)
		waited = waited + elapsed
		if waited >= CHECK_EVERY then
			waited = 0
			thumb:SetShown(list:IsMouseOver())
		end
	end)
	thumb.watcher = watcher
	return thumb
end

function Widget.UpdateThumb(thumb, list, trackTop, trackHeight, offset, maxOffset, visible, total, x)
	thumb.watcher:SetShown(maxOffset > 0)
	if maxOffset <= 0 then
		thumb:Hide()
		return
	end
	local thumbHeight = max(floor(trackHeight * visible / total / 4) * 4, 16)
	local y = trackTop + floor((trackHeight - thumbHeight) * offset / maxOffset / 4) * 4
	thumb:ClearAllPoints()
	thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", x or 0, -y)
	thumb:SetHeight(thumbHeight)
	thumb:SetShown(list:IsMouseOver())
end
