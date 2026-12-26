--[[
Style: the shapes of the look, used by every widget: round fills, thin outlines, and colours that fade.

	local fill = Widget.AddRound(frame, "BACKGROUND", 0, 6)           -- over the whole frame, its corners 2, 4, 6, 8 or 16
	Widget.PaintSlices(fill, COLORS.surface)
	Widget.SetRoundCorners(fill, true, false)                         -- only the top two round, or only the bottom two
	local ring = Widget.CreateOutline(frame, "BORDER", 0, frame, 6)   -- 1 px, along the inside of the edge
	Widget.PaintSlices(ring, COLORS.outlineVariant)
	Widget.ShowSlices(ring, false)

What touches another thing is square on that side; what stands alone is round.

	Widget.FadeColors(frame, { fill = color, text = color }, apply)   -- to these colours in 0.12 s, calling
	                                                                  -- apply(frame, colors) at every step

The first time, and while the frame is hidden, the colours are set at once.
]]

local QM = select(2, ...).UI
local ipairs, pairs = ipairs, pairs
local Widget = QM.Widget
local COLORS = Widget.COLORS

---------------------------------------------------------------------------------------------------------------------
-- Shapes. Pieces: 1 2 3 / 4 5 6 / 7 8 9, left to right, top to bottom. A fill's middle (5) runs from top to bottom.
---------------------------------------------------------------------------------------------------------------------

-- Media/Corners.tga: a column of 64 for each radius, holding its top left corner at 3 pixels to a unit, 2 in; filled ones in
-- the first row, 1 px outlines in the second.
local CORNERS, WIDTH, HEIGHT, CELL, CLEAR, SCALE = Widget.MEDIA.."Corners", 512, 128, 64, 2, 3
local COLUMNS = { [2] = 0, [3] = 1, [4] = 2, [6] = 3, [8] = 4, [14] = 5, [16] = 6 }
local POINTS = { [1] = "TOPLEFT", [3] = "TOPRIGHT", [7] = "BOTTOMLEFT", [9] = "BOTTOMRIGHT" }

local function NewPiece(owner, layer, sublevel)
	return Widget.CreateTexture(owner, layer or "BORDER", sublevel)
end

-- One corner (index 1, 3, 7 or 9), turned to face its way. row: 0 filled, 1 outline.
local function SetCorner(piece, row, radius, index)
	local x, y = COLUMNS[radius] * CELL + CLEAR, row * CELL + CLEAR
	local left, right = x / WIDTH, (x + radius * SCALE) / WIDTH
	local top, bottom = y / HEIGHT, (y + radius * SCALE) / HEIGHT
	if index == 3 or index == 9 then
		left, right = right, left
	end
	if index >= 7 then
		top, bottom = bottom, top
	end
	piece:SetTexture(CORNERS)
	piece:SetTexCoord(left, right, top, bottom)
end

local function PlaceCorners(p, region, size, inset)
	for index, point in pairs(POINTS) do
		local piece = p[index]
		piece:ClearAllPoints()
		piece:SetSize(size, size)
		piece:SetPoint(point, region, point, (index == 1 or index == 7) and inset or -inset, index <= 3 and -inset or inset)
	end
end

-- Which corners of a fill are round: the top two, the bottom two, both (as it is made) or none.
-- left, right (optional): false squares the corners on that side.
function Widget.SetRoundCorners(slices, top, bottom, left, right)
	for index in pairs(POINTS) do
		local on = (index <= 3 and top) or (index >= 7 and bottom)
		if left == false and (index == 1 or index == 7) or right == false and (index == 3 or index == 9) then
			on = false
		end
		on = on and true or false
		if slices.round[index] ~= on then
			slices.round[index] = on
			if on then
				SetCorner(slices.pieces[index], 0, slices.radius, index)
			else
				slices.pieces[index]:SetTexture(Widget.WHITE)
				slices.pieces[index]:SetTexCoord(0, 1, 0, 1)
			end
		end
	end
	return slices
end

-- A round fill, over `region` (the owner itself unless given), `inset` in on every side.
function Widget.AddRound(owner, layer, sublevel, radius, region, inset)
	region, inset = region or owner, inset or 0
	local p = {}
	for _, index in ipairs({ 1, 3, 4, 5, 6, 7, 9 }) do
		p[index] = NewPiece(owner, layer or "BACKGROUND", sublevel)
	end
	PlaceCorners(p, region, radius, inset)
	-- the sides between their corners, and the middle from top to bottom
	p[4]:SetPoint("TOPLEFT", p[1], "BOTTOMLEFT")
	p[4]:SetPoint("BOTTOMRIGHT", p[7], "TOPRIGHT")
	p[6]:SetPoint("TOPLEFT", p[3], "BOTTOMLEFT")
	p[6]:SetPoint("BOTTOMRIGHT", p[9], "TOPRIGHT")
	p[5]:SetPoint("TOPLEFT", p[1], "TOPRIGHT")
	p[5]:SetPoint("BOTTOMRIGHT", p[9], "BOTTOMLEFT")
	return Widget.SetRoundCorners({ radius = radius, pieces = p, round = {} }, true, true)
end

-- A crisp 1 px outline along the inside of `region`'s edge: four plain lines the game snaps to whole pixels (a stretched
-- picture shimmers at small UI scales) with four small corner pictures between them.
function Widget.CreateOutline(owner, layer, sublevel, region, radius)
	local p = {}
	for index in pairs(POINTS) do
		p[index] = NewPiece(owner, layer, sublevel)
		SetCorner(p[index], 1, radius, index)
	end
	PlaceCorners(p, region, radius, 0)
	for _, index in ipairs({ 2, 4, 6, 8 }) do
		p[index] = NewPiece(owner, layer, sublevel)
	end
	p[2]:SetPoint("TOPLEFT", region, "TOPLEFT", radius, 0)
	p[2]:SetPoint("TOPRIGHT", region, "TOPRIGHT", -radius, 0)
	p[2]:SetHeight(Widget.LINE)
	p[8]:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", radius, 0)
	p[8]:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -radius, 0)
	p[8]:SetHeight(Widget.LINE)
	p[4]:SetPoint("TOPLEFT", region, "TOPLEFT", 0, -radius)
	p[4]:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", 0, radius)
	p[4]:SetWidth(Widget.LINE)
	p[6]:SetPoint("TOPRIGHT", region, "TOPRIGHT", 0, -radius)
	p[6]:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 0, radius)
	p[6]:SetWidth(Widget.LINE)
	return { radius = radius, pieces = p }
end

function Widget.PaintSlices(slices, color)
	for _, piece in pairs(slices.pieces) do
		Widget.SetColor(piece, color)
	end
end

function Widget.ShowSlices(slices, shown)
	for _, piece in pairs(slices.pieces) do
		piece:SetShown(shown and true or false)
	end
end

-- The look of a window, a menu, a dialog or a tooltip: a fill in a thin outline. They are on sublevels -8 and -5: what is
-- drawn between those stays inside the outline.
function Widget.AddPanel(frame, radius, color)
	frame.panelFill = Widget.AddRound(frame, "BACKGROUND", -8, radius)
	Widget.PaintSlices(frame.panelFill, color or COLORS.surfaceContainer)
	frame.panelEdge = Widget.CreateOutline(frame, "BACKGROUND", -5, frame, radius)
	Widget.PaintSlices(frame.panelEdge, COLORS.outlineVariant)
end

---------------------------------------------------------------------------------------------------------------------
-- Colour fades
---------------------------------------------------------------------------------------------------------------------

Widget.COLOR_FADE = 0.12 -- seconds

local function MixAll(from, to, t)
	local now = {}
	for key, color in pairs(to) do
		local start = from[key]
		now[key] = start and Widget.MixColors(start, color, t) or color
	end
	return now
end

local function SameColors(a, b)
	for key, color in pairs(b) do
		local other = a[key]
		if not other or other[1] ~= color[1] or other[2] ~= color[2] or other[3] ~= color[3]
			or (other[4] or 1) ~= (color[4] or 1) then
			return false
		end
	end
	return true
end

function Widget.FadeColors(frame, colors, apply)
	if frame.paintTarget and SameColors(frame.paintTarget, colors) then
		return
	end
	local from = frame.paintedColors
	frame.paintTarget = colors
	if not from or not frame:IsVisible() then
		frame.paintedColors = colors
		QM.Anim.Stop(frame, "paint")
		apply(frame, colors)
		return
	end
	QM.Anim.Tween(frame, "paint", Widget.COLOR_FADE, function(_, t)
		frame.paintedColors = MixAll(from, colors, t)
		apply(frame, frame.paintedColors)
	end)
end

-- For a frame that is about to show another thing (a row of a list): its next colours are set at once.
function Widget.ForgetColors(frame)
	frame.paintTarget, frame.paintedColors = nil, nil
	QM.Anim.Stop(frame, "paint")
end
