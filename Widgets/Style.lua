-- A copy of Quartermaster's Widgets/Style.lua, made by tools/sync_widgets.py: change it there.
--[[
Style: the drawing pieces of the v2 look (Part U7), used by every widget. Nothing here is a widget of its own.

Quartermaster draws everything from a few white images in Quartermaster/Media, tinted in game (UI-74a):
	FrameWindow, FrameR3                     outline rings: a 1 unit white line (tinted) round a clear middle,
	                                         rounded corners (drawn by qm-tools/art/frames.py)
	Disc                                     a filled circle: the ends of rounded fills
	Glow                                     a soft blur: drop shadows
	White                                    a plain white square: any flat colour or gradient

Each image is drawn as nine pieces (corners, edges, middle), so its corners keep their size however big the frame:

	local ring = Widget.CreateSlices(button, "BORDER", 0, "button")   -- one of the KINDS below
	Widget.PlaceSlices(ring, button)                                  -- fills the frame (inset optional)
	Widget.PaintSlices(ring, topColor, bottomColor)                   -- a top-to-bottom gradient, or one colour
	Widget.ShowSlices(ring, false)

Colour fades (UI-55a): Widget.FadeColors(frame, colors, apply) moves frame's colours to `colors` (a table of
name -> COLORS entry) over 0.12 s, calling apply(frame, current) every step. A hidden frame is set at once.
]]

local QM = select(2, ...).UI
local ipairs, pairs, min, max = ipairs, pairs, math.min, math.max
local Widget = QM.Widget
local MEDIA = Widget.MEDIA

-- name -> image, corner size in units, the corner's share of the image, no middle piece
local KINDS = {
	window = { file = MEDIA.."FrameWindow", corner = 6, coord = 6 / 16, hollow = true },
	button = { file = MEDIA.."FrameR3", corner = 4, coord = 4 / 16, hollow = true }, -- buttons, popups, Medium icons
	glow = { file = MEDIA.."Glow", coord = 0.5 },
}

-- Rounded fills: a Disc cut in four for corners of `radius`.
local function RoundKind(radius)
	return { file = MEDIA.."Disc", corner = radius, coord = 0.5 }
end

-- The frame border of each kind: everything inside it is the face or content.
Widget.OUTLINE = 1 -- the outline itself: fills and faces start this far in

local function Coords(index, coord)
	if index == 1 then
		return 0, coord
	elseif index == 2 then
		-- a middle stripe; a 0.5 corner (a disc) has none, so take a sliver from the middle
		return min(coord, 0.49), max(1 - coord, 0.51)
	end
	return 1 - coord, 1
end

--[[ Nine textures on `owner` showing one image kind (a KINDS name, or { file, corner, coord } from RoundKind).
Pieces: 1 2 3 / 4 5 6 / 7 8 9, left to right, top to bottom. ]]
function Widget.CreateSlices(owner, layer, sublevel, kind)
	local info = type(kind) == "table" and kind or KINDS[kind]
	local slices = { info = info, pieces = {} }
	for row = 1, 3 do
		for col = 1, 3 do
			local index = (row - 1) * 3 + col
			if not (info.hollow and index == 5) then
				local piece = owner:CreateTexture(nil, layer or "BORDER", nil, sublevel or 0)
				piece:SetTexture(info.file)
				local left, right = Coords(col, info.coord)
				local top, bottom = Coords(row, info.coord)
				piece:SetTexCoord(left, right, top, bottom)
				slices.pieces[index] = piece
			end
		end
	end
	return slices
end

-- A crisp 1 px outline round `region`: four plain lines the game snaps to whole pixels (a stretched ring image
-- shimmers into dots at small UI scales). Shaped like slices, so PaintSlices, RepaintSlices and ShowSlices work on it.
function Widget.CreateOutline(owner, layer, sublevel, region)
	local function Piece()
		local piece = owner:CreateTexture(nil, layer or "BORDER", nil, sublevel or 0)
		piece:SetTexture(Widget.WHITE)
		return piece
	end
	local top, bottom, left, right = Piece(), Piece(), Piece(), Piece()
	local w = Widget.OUTLINE
	top:SetPoint("TOPLEFT", region, "TOPLEFT")
	top:SetPoint("TOPRIGHT", region, "TOPRIGHT")
	top:SetHeight(w)
	bottom:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT")
	bottom:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
	bottom:SetHeight(w)
	left:SetPoint("TOPLEFT", region, "TOPLEFT", 0, -w)
	left:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", 0, w)
	left:SetWidth(w)
	right:SetPoint("TOPRIGHT", region, "TOPRIGHT", 0, -w)
	right:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 0, w)
	right:SetWidth(w)
	return { info = { corner = 0 }, region = region, size = 0, pieces = { [2] = top, [4] = left, [6] = right, [8] = bottom } }
end

-- A rounded fill of `radius` (a tile's hover, a bar, a scroll thumb).
function Widget.CreateRound(owner, layer, sublevel, radius)
	return Widget.CreateSlices(owner, layer, sublevel, RoundKind(radius))
end

-- Puts the pieces over `region` (a frame or texture), `inset` in on every side (negative: outside it), and
-- remembers the region for gradients. A corner of 0 (a rounded fill whose radius was not known) uses half the
-- region's height, for pills.
function Widget.PlaceSlices(slices, region, inset, corner)
	inset = inset or 0
	local size = corner or slices.info.corner
	slices.region, slices.size = region, size
	local p = slices.pieces
	local function Corner(piece, point, x, y)
		piece:ClearAllPoints()
		piece:SetSize(size, size)
		piece:SetPoint(point, region, point, x, y)
	end
	Corner(p[1], "TOPLEFT", inset, -inset)
	Corner(p[3], "TOPRIGHT", -inset, -inset)
	Corner(p[7], "BOTTOMLEFT", inset, inset)
	Corner(p[9], "BOTTOMRIGHT", -inset, inset)
	-- top and bottom edges between their corners; left and right edges between the top and bottom corners
	p[2]:ClearAllPoints()
	p[2]:SetPoint("TOPLEFT", p[1], "TOPRIGHT")
	p[2]:SetPoint("BOTTOMRIGHT", p[3], "BOTTOMLEFT")
	p[8]:ClearAllPoints()
	p[8]:SetPoint("TOPLEFT", p[7], "TOPRIGHT")
	p[8]:SetPoint("BOTTOMRIGHT", p[9], "BOTTOMLEFT")
	p[4]:ClearAllPoints()
	p[4]:SetPoint("TOPLEFT", p[1], "BOTTOMLEFT")
	p[4]:SetPoint("BOTTOMRIGHT", p[7], "TOPRIGHT")
	p[6]:ClearAllPoints()
	p[6]:SetPoint("TOPLEFT", p[3], "BOTTOMLEFT")
	p[6]:SetPoint("BOTTOMRIGHT", p[9], "TOPRIGHT")
	if p[5] then
		p[5]:ClearAllPoints()
		p[5]:SetPoint("TOPLEFT", p[1], "BOTTOMRIGHT")
		p[5]:SetPoint("BOTTOMRIGHT", p[9], "TOPLEFT")
	end
	slices.inset = inset
	return slices
end

local function Mix(a, b, t)
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t,
		(a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * t }
end
Widget.MixColors = Mix

-- The game's two-colour gradient on one texture (UI-74a). Vertical: `top` at the top; horizontal: `top` at the left.
function Widget.SetGradient(texture, top, bottom, horizontal)
	if not bottom then
		texture:SetGradient("VERTICAL", CreateColor(top[1], top[2], top[3], top[4] or 1),
			CreateColor(top[1], top[2], top[3], top[4] or 1))
	elseif horizontal then
		texture:SetGradient("HORIZONTAL", CreateColor(top[1], top[2], top[3], top[4] or 1),
			CreateColor(bottom[1], bottom[2], bottom[3], bottom[4] or 1))
	else
		texture:SetGradient("VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], bottom[4] or 1),
			CreateColor(top[1], top[2], top[3], top[4] or 1))
	end
end
local SetGradient = Widget.SetGradient

-- A left-to-right gradient on a frame's flat fill (Widget.SetFlat): a selected row's tan wash.
function Widget.SetFlatGradient(frame, left, right)
	SetGradient(frame.flatFill, left, right, true)
end

-- Colours the pieces: one colour, or a gradient from `first` to `last` over the whole region (top to bottom, or
-- left to right when horizontal), each row of pieces taking its share so the gradient runs on without steps.
function Widget.PaintSlices(slices, first, last, horizontal)
	slices.colors = { first, last, horizontal }
	local p = slices.pieces
	if not last then
		for _, piece in pairs(p) do
			piece:SetVertexColor(1, 1, 1, 1)
			SetGradient(piece, first)
		end
		return
	end
	local length = slices.region and (horizontal and slices.region:GetWidth() or slices.region:GetHeight()) or 0
	local share = length > 0 and min((slices.size or 0) / length, 0.5) or 0
	local a, b = Mix(first, last, share), Mix(first, last, 1 - share)
	-- bands of pieces along the gradient: the first band, the middle, the last
	local bands = horizontal and { { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 } } or { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 } }
	local stops = { { first, a }, { a, b }, { b, last } }
	for band, indexes in ipairs(bands) do
		for _, index in ipairs(indexes) do
			local piece = p[index]
			if piece then
				piece:SetVertexColor(1, 1, 1, 1)
				SetGradient(piece, stops[band][1], stops[band][2], horizontal)
			end
		end
	end
end

-- Paints again with the last colours (after the region's size changed).
function Widget.RepaintSlices(slices)
	if slices.colors then
		Widget.PaintSlices(slices, slices.colors[1], slices.colors[2], slices.colors[3])
	end
end

function Widget.ShowSlices(slices, shown)
	for _, piece in pairs(slices.pieces) do
		piece:SetShown(shown)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Frames (UI-60, UI-63): the bronze ring around windows, popups, cards, buttons and icons.
---------------------------------------------------------------------------------------------------------------------

-- A bronze ring filling `frame`. Returns the slices.
function Widget.AddFrame(frame, layer, sublevel)
	local ring = Widget.CreateOutline(frame, layer or "BORDER", sublevel or 0, frame)
	Widget.PaintSlices(ring, Widget.COLORS.border, Widget.COLORS.border)
	frame:HookScript("OnSizeChanged", function() Widget.RepaintSlices(ring) end)
	return ring
end

-- The popup look (UI-35, UI-63): Fill at full opacity inside a 2 band frame, with a soft shadow.
function Widget.SetPopup(frame, color)
	Widget.SetFlat(frame, color or Widget.COLORS.fill, -7)
	frame.flatFill:ClearAllPoints()
	frame.flatFill:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
	frame.flatFill:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
	Widget.AddFrame(frame, "BACKGROUND", -6)
	Widget.AddShadow(frame, "popup")
end

-- An icon frame (UI-65, UI-66) around `region`. Painted with Widget.SetIconQuality.
function Widget.AddIconFrame(owner, region, layer)
	local ring = Widget.CreateOutline(owner, layer or "BORDER", 1, region)
	Widget.SetIconQuality(ring, nil)
	return ring
end

-- The band in the item's quality colour, shaded light to dark; no quality (or an unknown one) is bronze.
function Widget.SetIconQuality(ring, quality)
	local color = quality and Widget.QUALITY_COLORS[quality]
	if color then
		Widget.PaintSlices(ring, color)
	else
		Widget.PaintSlices(ring, Widget.COLORS.border, Widget.COLORS.border)
	end
end

-- Every icon is cropped 8% on each side (UI-67).
function Widget.CropIcon(texture)
	texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

---------------------------------------------------------------------------------------------------------------------
-- Wells (UI-23, UI-24): the recessed field of inputs, dropdowns and checkboxes.
---------------------------------------------------------------------------------------------------------------------

-- Field colour inside a 1 dark edge with 3 corners (two rounded fills, so the edge can turn Accent), a soft inner
-- shadow along the top and a faint light lip below. Widget.SetWellState paints it.
function Widget.AddWell(frame)
	frame.wellEdge = Widget.CreateOutline(frame, "BACKGROUND", 1, frame)
	frame.well = Widget.CreateTexture(frame, "BACKGROUND", 0)
	frame.well:SetAllPoints(frame)
	Widget.SetColor(frame.well, Widget.COLORS.field)
	frame.wellShadow = Widget.CreateTexture(frame, "BACKGROUND", 2)
	frame.wellShadow:SetPoint("TOPLEFT", 2, -1)
	frame.wellShadow:SetPoint("TOPRIGHT", -2, -1)
	frame.wellShadow:SetHeight(3)
	SetGradient(frame.wellShadow, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }) -- flat look: no inner shadow
	frame.wellLip = Widget.CreateTexture(frame, "BACKGROUND", 0)
	frame.wellLip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 3, 0)
	frame.wellLip:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -3, 0)
	frame.wellLip:SetHeight(1)
	Widget.SetColor(frame.wellLip, { 1, 1, 1, 0 }) -- flat look: no lip
	Widget.SetWellState(frame, "normal")
end

-- state: "normal", "focus" (Accent edge, UI-24) or "disabled" (no inner shadow, UI-24a).
function Widget.SetWellState(frame, state)
	frame.wellShadow:SetShown(state ~= "disabled")
	Widget.PaintSlices(frame.wellEdge, state == "focus" and Widget.COLORS.accent or Widget.COLORS.border)
end

---------------------------------------------------------------------------------------------------------------------
-- Shadows (UI-61): a soft blur round the frame, shifted down. kind = "popup" (windows have none). Returns the slices.
---------------------------------------------------------------------------------------------------------------------

local SHADOWS = {
	popup = { blur = 12, y = -4, color = { 0, 0, 0, 0.4 } },
}

function Widget.AddShadow(frame, kind)
	local info = SHADOWS[kind]
	local shadow = Widget.CreateSlices(frame, "BACKGROUND", -8, "glow")
	local p = shadow.pieces
	-- the blur reaches `blur` outside the frame; the image's soft half sits outside, its solid middle under the frame
	local reach = info.blur
	for _, index in ipairs({ 1, 3, 7, 9 }) do
		p[index]:SetSize(2 * reach, 2 * reach)
	end
	p[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", -reach, reach + info.y)
	p[3]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", reach, reach + info.y)
	p[7]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -reach, -reach + info.y)
	p[9]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", reach, -reach + info.y)
	p[2]:SetPoint("TOPLEFT", p[1], "TOPRIGHT")
	p[2]:SetPoint("BOTTOMRIGHT", p[3], "BOTTOMLEFT")
	p[8]:SetPoint("TOPLEFT", p[7], "TOPRIGHT")
	p[8]:SetPoint("BOTTOMRIGHT", p[9], "BOTTOMLEFT")
	p[4]:SetPoint("TOPLEFT", p[1], "BOTTOMLEFT")
	p[4]:SetPoint("BOTTOMRIGHT", p[7], "TOPRIGHT")
	p[6]:SetPoint("TOPLEFT", p[3], "BOTTOMLEFT")
	p[6]:SetPoint("BOTTOMRIGHT", p[9], "TOPRIGHT")
	p[5]:SetPoint("TOPLEFT", p[1], "BOTTOMRIGHT")
	p[5]:SetPoint("BOTTOMRIGHT", p[9], "TOPLEFT")
	for _, piece in pairs(p) do
		Widget.SetColor(piece, info.color)
	end
	return shadow
end

---------------------------------------------------------------------------------------------------------------------
-- Colour fades (UI-55a)
---------------------------------------------------------------------------------------------------------------------

Widget.COLOR_FADE = 0.12 -- seconds

local function MixAll(from, to, t)
	local now = {}
	for key, color in pairs(to) do
		local start = from[key]
		now[key] = start and Mix(start, color, t) or color
	end
	return now
end

-- Moves frame's painted colours to `colors` and calls apply(frame, colors) as they change. The first paint, and any
-- paint while the frame is hidden, is immediate.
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
