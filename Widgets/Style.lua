-- A copy of Quartermaster's Widgets/Style.lua, made by tools/sync_widgets.py: change it there.
--[[
Style: the drawing pieces of the look, used by every widget. Nothing here is a widget of its own.

The Item One draws everything from a few white images in TheItemOne/Media, tinted in game:
	Corners      quarter circles and quarter rings, one per radius: the round corners of every fill and outline
	Gold         the thin gold pieces: window corners, the diamonds, a gold button's ends, a tick (tools/make_look.py)
	Glow         a soft blur: drop shadows
	Disc         a filled circle
	White        a plain white square: any flat colour, line or gradient

A round fill or outline is its corners, at a fixed size, and plain pieces between them, so it stays sharp however big
the frame:

	local fill = Widget.CreateRound(frame, "BACKGROUND", 0, 6)        -- a radius of 2, 3, 4 or 6
	Widget.PlaceSlices(fill, frame)                                   -- over the frame (inset optional)
	Widget.PaintSlices(fill, first, last, horizontal)                 -- a gradient (top to bottom, or left to right), or one colour
	local ring = Widget.CreateOutline(frame, "BORDER", 0, frame, 6)   -- a 1 px outline; no radius: square
	Widget.PaintSlices(ring, color)
	Widget.ShowSlices(ring, false)

Colour fades: Widget.FadeColors(frame, colors, apply) moves frame's colours to `colors` (a table of
name -> COLORS entry) over 0.12 s, calling apply(frame, current) every step. A hidden frame is set at once.
]]

local QM = select(2, ...).UI
local ipairs, pairs, min = ipairs, pairs, math.min
local Widget = QM.Widget
local MEDIA = Widget.MEDIA

Widget.OUTLINE = 1 -- the outline itself: content starts this far in

---------------------------------------------------------------------------------------------------------------------
-- Round fills and outlines. Pieces: 1 2 3 / 4 5 6 / 7 8 9, left to right, top to bottom.
---------------------------------------------------------------------------------------------------------------------

-- Media/Corners.tga: a cell of 32 for each kind and radius, holding its top left corner at 3 pixels to a unit, 2 in.
local CORNERS, CELL, CLEAR, SCALE = MEDIA.."Corners", 32, 2, 3
local CORNERS_WIDTH = 8 * CELL
local CORNER_CELLS = {
	disc = { [2] = 0, [3] = 1, [4] = 2, [6] = 3 },
	ring = { [3] = 4, [4] = 5, [6] = 6, [7] = 7 },
}
local POINTS = { [1] = "TOPLEFT", [3] = "TOPRIGHT", [7] = "BOTTOMLEFT", [9] = "BOTTOMRIGHT" }

local function NewPiece(owner, layer, sublevel)
	local piece = owner:CreateTexture(nil, layer or "BORDER", nil, sublevel or 0)
	piece:SetTexture(Widget.WHITE)
	return piece
end

-- One corner (index 1, 3, 7 or 9): its cell, turned to face its way.
local function SetCorner(piece, kind, radius, index)
	local cell = CORNER_CELLS[kind][radius]
	local left, right = (cell * CELL + CLEAR) / CORNERS_WIDTH, (cell * CELL + CLEAR + radius * SCALE) / CORNERS_WIDTH
	local top, bottom = CLEAR / CELL, (CLEAR + radius * SCALE) / CELL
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
		if piece then
			piece:ClearAllPoints()
			piece:SetSize(size, size)
			piece:SetPoint(point, region, point, (index == 1 or index == 7) and inset or -inset, index <= 3 and -inset or inset)
		end
	end
end

-- Which corners of a round fill are round: corners as CreateRound takes them (all when nil).
function Widget.SetRoundCorners(slices, corners)
	for index in pairs(POINTS) do
		local piece = slices.pieces[index]
		if not corners or corners[index] then
			SetCorner(piece, "disc", slices.radius, index)
		else
			piece:SetTexture(Widget.WHITE)
			piece:SetTexCoord(0, 1, 0, 1)
		end
	end
end

-- A filled shape with round corners of `radius` (2, 3, 4 or 6). corners (optional) says which are round: { [1] = true,
-- [3] = true } for the top two only (1 top left, 3 top right, 7 bottom left, 9 bottom right).
function Widget.CreateRound(owner, layer, sublevel, radius, corners)
	local slices = { radius = radius, whole = true, pieces = {} }
	for _, index in ipairs({ 1, 3, 4, 5, 6, 7, 9 }) do
		slices.pieces[index] = NewPiece(owner, layer, sublevel)
	end
	Widget.SetRoundCorners(slices, corners)
	return slices
end

-- Puts a round fill over `region` (a frame or texture), `inset` in on every side (negative: outside it), and
-- remembers the region for gradients.
function Widget.PlaceSlices(slices, region, inset)
	inset = inset or 0
	local size, p = slices.radius, slices.pieces
	slices.region, slices.size = region, size
	PlaceCorners(p, region, size, inset)
	for _, index in ipairs({ 4, 5, 6 }) do
		p[index]:ClearAllPoints()
	end
	-- the sides between their corners, and the middle from top to bottom
	p[4]:SetPoint("TOPLEFT", p[1], "BOTTOMLEFT")
	p[4]:SetPoint("BOTTOMRIGHT", p[7], "TOPRIGHT")
	p[6]:SetPoint("TOPLEFT", p[3], "BOTTOMLEFT")
	p[6]:SetPoint("BOTTOMRIGHT", p[9], "TOPRIGHT")
	p[5]:SetPoint("TOPLEFT", p[1], "TOPRIGHT")
	p[5]:SetPoint("BOTTOMRIGHT", p[9], "BOTTOMLEFT")
	return slices
end

-- A round fill over a whole frame, painted again when the frame's size changes (its gradient runs over the size).
-- region (optional): another frame it covers, so it can lie among the owner's own layers.
function Widget.AddRound(owner, layer, sublevel, radius, corners, region)
	region = region or owner
	local fill = Widget.PlaceSlices(Widget.CreateRound(owner, layer, sublevel, radius, corners), region)
	region:HookScript("OnSizeChanged", function() Widget.RepaintSlices(fill) end)
	return fill
end

-- A crisp 1 px outline round `region`: four plain lines the game snaps to whole pixels (a stretched ring image
-- shimmers into dots at small UI scales), and with a radius (3, 4, 6 or 7) four small corner pictures between them.
-- outset (optional) puts it that far outside the region.
function Widget.CreateOutline(owner, layer, sublevel, region, radius, outset)
	local w, size, out = Widget.OUTLINE, radius or 0, outset or 0
	local p = {}
	if radius then
		for index in pairs(POINTS) do
			p[index] = NewPiece(owner, layer, sublevel)
			SetCorner(p[index], "ring", radius, index)
		end
		PlaceCorners(p, region, size, -out)
	end
	for _, index in ipairs({ 2, 4, 6, 8 }) do
		p[index] = NewPiece(owner, layer, sublevel)
	end
	local along = size - out -- how far in from the region's corner a line starts
	p[2]:SetPoint("TOPLEFT", region, "TOPLEFT", along, out)
	p[2]:SetPoint("TOPRIGHT", region, "TOPRIGHT", -along, out)
	p[2]:SetHeight(w)
	p[8]:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", along, -out)
	p[8]:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -along, -out)
	p[8]:SetHeight(w)
	local down = radius and along or w - out -- square: the sides run between the top and bottom lines
	p[4]:SetPoint("TOPLEFT", region, "TOPLEFT", -out, -down)
	p[4]:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", -out, down)
	p[4]:SetWidth(w)
	p[6]:SetPoint("TOPRIGHT", region, "TOPRIGHT", out, -down)
	p[6]:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", out, down)
	p[6]:SetWidth(w)
	return { region = region, size = size, pieces = p }
end

local function Mix(a, b, t)
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t,
		(a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * t }
end
Widget.MixColors = Mix

-- The game's two-colour gradient on one texture. Vertical: `top` at the top; horizontal: `top` at the left.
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
local ACROSS = { { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 } }
local DOWN = { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 } }

local function PaintPiece(piece, first, last, horizontal)
	if piece then
		piece:SetVertexColor(1, 1, 1, 1)
		SetGradient(piece, first, last, horizontal)
	end
end

function Widget.PaintSlices(slices, first, last, horizontal)
	slices.colors = { first, last, horizontal }
	local p = slices.pieces
	if not last then
		for _, piece in pairs(p) do
			PaintPiece(piece, first)
		end
		return
	end
	local length = slices.region and (horizontal and slices.region:GetWidth() or slices.region:GetHeight()) or 0
	local share = length > 0 and min((slices.size or 0) / length, 0.5) or 0
	local a, b = Mix(first, last, share), Mix(first, last, 1 - share)
	-- bands of pieces along the gradient: the first band, the middle, the last
	local stops = { { first, a }, { a, b }, { b, last } }
	for band, indexes in ipairs(horizontal and ACROSS or DOWN) do
		for _, index in ipairs(indexes) do
			PaintPiece(p[index], stops[band][1], stops[band][2], horizontal)
		end
	end
	if slices.whole and not horizontal then
		PaintPiece(p[5], first, last) -- a fill's middle runs from top to bottom by itself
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
-- Frames: the borders and backgrounds of windows, popups, tables, headings and icons.
---------------------------------------------------------------------------------------------------------------------

-- A 1 px outline round `frame` in one colour (Border unless given), round with a radius. Returns it.
function Widget.AddFrame(frame, layer, sublevel, radius, color)
	local ring = Widget.CreateOutline(frame, layer or "BORDER", sublevel or 0, frame, radius)
	Widget.PaintSlices(ring, color or Widget.COLORS.border)
	return ring
end

-- The background of windows and dialogs: Fill Light at the top left to Fill Deep at the bottom right. The game has no
-- slanted gradient: a left-to-right one with a top-to-bottom one at half strength over it adds up to exactly that.
-- Takes two sublevels: sublevel and the next.
function Widget.AddBackdrop(frame, sublevel, radius)
	local light, deep = Widget.COLORS.fillLight, Widget.COLORS.fillDeep
	Widget.PaintSlices(Widget.AddRound(frame, "BACKGROUND", sublevel, radius), light, deep, true)
	Widget.PaintSlices(Widget.AddRound(frame, "BACKGROUND", sublevel + 1, radius), { light[1], light[2], light[3], 0.5 },
		{ deep[1], deep[2], deep[3], 0.5 })
end

-- The popup look: Fill inside a round 1 px Card Border, with a soft shadow.
function Widget.SetPopup(frame, color)
	Widget.PaintSlices(Widget.AddRound(frame, "BACKGROUND", -7, Widget.RADIUS), color or Widget.COLORS.fill)
	Widget.AddFrame(frame, "BACKGROUND", -5, Widget.RADIUS, Widget.COLORS.cardBorder)
	Widget.AddShadow(frame, "popup")
end

-- A heading bar's look: Group, left to right, inside a round 1 px Button Border.
function Widget.AddBar(frame)
	Widget.PaintSlices(Widget.AddRound(frame, "BACKGROUND", -4, Widget.RADIUS), Widget.COLORS.group,
		Widget.COLORS.groupDeep, true)
	Widget.AddFrame(frame, "BORDER", -2, Widget.RADIUS, Widget.COLORS.buttonBorder)
end

-- An icon frame around `region`: square. Painted with Widget.SetIconQuality.
function Widget.AddIconFrame(owner, region, layer)
	local ring = Widget.CreateOutline(owner, layer or "BORDER", 1, region)
	Widget.SetIconQuality(ring, nil)
	return ring
end

-- The outline in the item's quality colour; no quality (or an unknown one) is Border.
function Widget.SetIconQuality(ring, quality)
	Widget.PaintSlices(ring, quality and Widget.QUALITY_COLORS[quality] or Widget.COLORS.border)
end

-- Every icon is cropped 8% on each side.
function Widget.CropIcon(texture)
	texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

---------------------------------------------------------------------------------------------------------------------
-- Gold: the thin gold pieces laid over a few edges: a window's corners, the line under its title, a dialog's top edge
-- and a gold button's ends.
---------------------------------------------------------------------------------------------------------------------

-- Media/Gold.tga (256 square, 3 pixels to a unit): name -> left, top, width, height in pixels
local GOLD_SIZE = 256
local GOLD = {
	corner = { 0, 0, 96, 96 }, -- a window's top left corner: 32 square, the window's own corner 4 in
	cornerPlain = { 100, 0, 96, 96 }, -- the same without its short inner line
	mark = { 200, 0, 48, 48 }, -- the diamond under a title: 16 square, its middle in the middle
	markFill = { 200, 52, 48, 48 },
	edge = { 200, 104, 48, 48 }, -- a dialog's diamond
	dot = { 200, 156, 18, 18 }, -- the small diamond at a line's end: 6 square
	buttonEnd = { 0, 112, 60, 108 }, -- a gold button's left end: 20 x 36, the button's corner 8 in and 4 down
	buttonEndFill = { 64, 112, 60, 108 }, -- the dark shape behind its diamond
	tick = { 128, 112, 48, 48 }, -- a check box's tick, on its 16 square
}

-- One of the pieces as a texture at its own size. right, bottom: turned to face that way.
function Widget.CreateGold(owner, layer, sublevel, name, right, bottom)
	local cell = GOLD[name]
	local piece = Widget.CreateTexture(owner, layer, sublevel, MEDIA.."Gold")
	piece:SetSize(cell[3] / SCALE, cell[4] / SCALE)
	local left, across = cell[1] / GOLD_SIZE, (cell[1] + cell[3]) / GOLD_SIZE
	local top, down = cell[2] / GOLD_SIZE, (cell[2] + cell[4]) / GOLD_SIZE
	if right then
		left, across = across, left
	end
	if bottom then
		top, down = down, top
	end
	piece:SetTexCoord(left, across, top, down)
	Widget.SetColor(piece, Widget.COLORS.accent)
	return piece
end

-- The four corners of a window. plain leaves out the short inner lines.
function Widget.AddGoldCorners(frame, layer, sublevel, plain)
	for index, point in pairs(POINTS) do
		local right, bottom = index == 3 or index == 9, index >= 7
		local piece = Widget.CreateGold(frame, layer, sublevel, plain and "cornerPlain" or "corner", right, bottom)
		piece:SetPoint(point, frame, point, right and 4 or -4, bottom and -4 or 4)
	end
end

-- A diamond in the middle of a gold line, with a shorter fine line under each half. `y` is the line's middle, from the
-- frame's top; `x` its middle from the frame's. style "mark" (under a title) or "edge" (on a dialog's top edge).
local MARKS = {
	mark = { diamond = "mark", from = 6, to = 94, dots = 96.5, fineFrom = 9, fineTo = 36, line = 1, fill = 1 },
	edge = { diamond = "edge", from = 5, to = 27, fineFrom = 6, fineTo = 16, line = 1, fill = 4.2 / 5.5 },
}

function Widget.AddGoldMark(frame, layer, sublevel, style, x, y)
	local info, COLORS = MARKS[style], Widget.COLORS
	local function Line(from, to, top, color)
		local line = Widget.CreateTexture(frame, layer, sublevel)
		line:SetPoint("TOPLEFT", frame, "TOP", x + from, top)
		line:SetSize(to - from, Widget.LINE)
		Widget.SetColor(line, color)
	end
	local top = y + Widget.LINE / 2
	for _, side in ipairs({ -1, 1 }) do
		local left = side < 0
		Line(left and -info.to or info.from, left and -info.from or info.to, top, COLORS.accent)
		Line(left and -info.fineTo or info.fineFrom, left and -info.fineFrom or info.fineTo, top - 4, COLORS.fineLine)
		if info.dots then
			Widget.CreateGold(frame, layer, sublevel, "dot"):SetPoint("CENTER", frame, "TOP", x + side * info.dots, y)
		end
	end
	local fill = Widget.CreateGold(frame, layer, sublevel, "markFill")
	fill:SetSize(16 * info.fill, 16 * info.fill)
	fill:SetPoint("CENTER", frame, "TOP", x, y)
	Widget.SetColor(fill, COLORS.fill)
	Widget.CreateGold(frame, layer, sublevel + 1, info.diamond):SetPoint("CENTER", frame, "TOP", x, y)
end

-- The thin lines and diamonds at both ends of a gold button (28 tall). Returns their textures, to show and hide.
function Widget.AddGoldEnds(button, layer, sublevel)
	local pieces = {}
	for _, right in ipairs({ false, true }) do
		local point, x = right and "TOPRIGHT" or "TOPLEFT", right and 8 or -8
		local fill = Widget.CreateGold(button, layer, sublevel, "buttonEndFill", right)
		Widget.SetColor(fill, Widget.COLORS.fillDeep)
		fill:SetPoint(point, x, 4)
		local line = Widget.CreateGold(button, layer, sublevel + 1, "buttonEnd", right)
		line:SetPoint(point, x, 4)
		pieces[#pieces + 1], pieces[#pieces + 2] = fill, line
	end
	return pieces
end

---------------------------------------------------------------------------------------------------------------------
-- Wells: the field of inputs, dropdowns and checkboxes.
---------------------------------------------------------------------------------------------------------------------

-- Field colour inside a round 1 px outline that turns Accent while typing. Widget.SetWellState paints it.
function Widget.AddWell(frame, radius)
	radius = radius or Widget.SMALL_RADIUS
	Widget.PaintSlices(Widget.AddRound(frame, "BACKGROUND", 0, radius), Widget.COLORS.field)
	frame.wellEdge = Widget.CreateOutline(frame, "BACKGROUND", 4, frame, radius)
	Widget.SetWellState(frame, "normal")
end

-- state: "normal", "focus" (Accent edge) or "disabled".
function Widget.SetWellState(frame, state)
	Widget.PaintSlices(frame.wellEdge, state == "focus" and Widget.COLORS.accent or Widget.COLORS.border)
end

---------------------------------------------------------------------------------------------------------------------
-- Shadows: a soft blur round the frame, shifted down. kind = "popup" (windows have none). Returns the slices.
---------------------------------------------------------------------------------------------------------------------

local SHADOWS = {
	popup = { blur = 12, y = -4, color = { 0, 0, 0, 0.4 } },
}

function Widget.AddShadow(frame, kind)
	local info = SHADOWS[kind]
	local shadow = { pieces = {} }
	local p = shadow.pieces
	-- the soft circle in nine: its corners, and a sliver of its middle stretched between them
	local from, to = { 0, 0.49, 0.5 }, { 0.5, 0.51, 1 }
	for index = 1, 9 do
		local col, row = (index - 1) % 3 + 1, math.floor((index - 1) / 3) + 1
		p[index] = NewPiece(frame, "BACKGROUND", -8)
		p[index]:SetTexture(MEDIA.."Glow")
		p[index]:SetTexCoord(from[col], to[col], from[row], to[row])
	end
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
-- Colour fades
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
