--[[ What we draw on the maps: where the guide's step is done, on the world map and the minimap
(the area to search, or an icon where one person, mob or object is), and quest giver pins on the world map. There is one pin per giver spawn; its tooltip lists
every quest that giver has for this character. ]]--
local _, QCG = ...
local F = QCG.QuestFields
local Widget = QCG.UI and QCG.UI.Widget

local PIN_TEMPLATE = "QuestCompletionGuidePinTemplate"
local byMap -- uiMapID -> { [giverKey] = { kind, id, x, y, quests = {ids} } }

local function addGiver(kind, id, qid)
    local rec = (kind == "npc" and QCG.Npcs or QCG.Objects)[id]
    local spawns = rec and rec[kind == "npc" and 3 or 2]
    if not spawns then return end
    for area, points in pairs(spawns) do
        local map = QCG.AreaToMap[area]
        if map then
            local pins = byMap[map]
            if not pins then pins = {}; byMap[map] = pins end
            for i = 1, #points - 1, 2 do -- flat: x1, y1, x2, y2, ...
                local x, y = points[i], points[i + 1]
                if x >= 0 and x <= 100 and y >= 0 and y <= 100 then
                    local key = kind .. id .. ":" .. x .. ":" .. y
                    local giver = pins[key]
                    if not giver then
                        giver = { kind = kind, id = id, x = x, y = y, quests = {} }
                        pins[key] = giver
                    end
                    giver.quests[#giver.quests + 1] = qid
                end
            end
        end
    end
end

local function buildIndex()
    byMap = {}
    for qid, q in pairs(QCG.Quests) do
        for _, id in ipairs(q[F.st_npc] or {}) do
            if QCG:CanMeet(id) then addGiver("npc", id, qid) end
        end
        for _, id in ipairs(q[F.st_obj] or {}) do addGiver("obj", id, qid) end
    end
end

-- Every quest giver on a map: { [key] = { kind, id, x, y, quests } }.
function QCG:GiversOnMap(map)
    if not byMap then buildIndex() end
    return byMap[map] or {}
end

-- The quests on a giver that should show, best status first, and the pin's look.
local function giverQuests(giver)
    local list, best = {}, nil
    for _, qid in ipairs(giver.quests) do
        local status = QCG:Status(qid)
        -- One given for an item is at the place of the item first, then at who gives it.
        local elsewhere = QCG:Fetch(qid) and (giver.kind == "obj") ~= QCG:FetchLeft(qid)
        if not elsewhere and (status == "available" or (status == "locked" and QCG.db.mapLocked)) and QCG:CategoryShown(qid)
            and not QCG:NameInLog(qid) then
            list[#list + 1] = qid
            if status == "available" then best = "available" elseif not best then best = "locked" end
        end
    end
    return list, best
end

---------------------------------------------------------------------- pins
QuestCompletionGuidePinMixin = CreateFromMixins(MapCanvasPinMixin)
local PinMixin = QuestCompletionGuidePinMixin

-- The template's OnLoad isn't wired up, so the pin is set up each time the map hands it out,
-- as QuestCompletist does on this client.
local FULL = { 0, 1, 0, 1 }

-- Setting pass-through buttons is protected in combat; keep the pin's old ones then.
function PinMixin:CheckMouseButtonPassthrough(...)
    if InCombatLockdown() then return end
    MapCanvasPinMixin.CheckMouseButtonPassthrough(self, ...)
end

function PinMixin:OnAcquired(giver, quests, best)
    self.giver, self.quests = giver, quests
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetSize(20, 20)
    self:SetPosition(giver.x / 100, giver.y / 100)
    local repeatable = true
    for _, qid in ipairs(quests) do
        if not QCG:HasFlag(qid, QCG.FLAG.REPEATABLE) then repeatable = false; break end
    end
    local tex = self.Texture
    tex:SetTexCoord(unpack(FULL))
    tex:SetAtlas(repeatable and "QuestDaily" or "QuestNormal", false, nil, true)
    tex:SetDesaturated(best ~= "available")
    local shade = best == "available" and 1 or 0.6
    tex:SetVertexColor(shade, shade, shade)
end

function PinMixin:OnMouseEnter()
    local tt = GameTooltip
    tt:SetOwner(self, "ANCHOR_RIGHT")
    local g = self.giver
    tt:AddLine(g.kind == "npc" and QCG:NpcName(g.id) or QCG:ObjectName(g.id), 1, 1, 1)
    for i, qid in ipairs(self.quests) do
        if i > 12 then tt:AddLine("... and " .. (#self.quests - 12) .. " more", 0.6, 0.6, 0.6); break end
        local status, reason = QCG:Status(qid)
        tt:AddDoubleLine(QCG:Color(status) .. QCG:Name(qid) .. "|r",
            "|cffaaaaaa" .. (reason or ("[" .. (QCG:Get(qid, "level") or "?") .. "]")) .. "|r")
    end
    if #self.quests == 1 then
        tt:AddLine(" ")
        QCG:QuestTooltip(tt, self.quests[1])
    else
        tt:AddLine(" ")
        tt:AddLine("Click: waypoint here", 0.5, 0.5, 0.5)
    end
    tt:Show()
end

function PinMixin:OnMouseLeave()
    GameTooltip:Hide()
end

function PinMixin:OnMouseClickAction(button)
    if button ~= "LeftButton" then return end
    local g = self.giver
    QCG:SetWaypoint(self:GetMap():GetMapID(), g.x, g.y, g.kind == "npc" and QCG:NpcName(g.id) or QCG:ObjectName(g.id))
end

---------------------------------------------------------------------- the current step
-- One shape around the places where the step's mobs or things are (QCG:StepPlaces): places near each
-- other flow into one, and what is far from the others gets a shape of its own. A shape is its outline, as
-- line pieces in world yards: { north, west, north, west }.
local ROWS = 100000 -- a square of the grid is one number: its row times this, plus its column

-- The line where a grid of numbers goes from under to over 0. Squares it doesn't have are far under.
local function contour(grid, step)
    local lines = {}
    for k, a in pairs(grid) do
        local i = math.floor(k / ROWS + 0.5)
        local j = k - i * ROWS
        local b, c, d = grid[k + ROWS] or -4, grid[k + ROWS + 1] or -4, grid[k + 1] or -4 -- around the square
        local cross = {} -- where it crosses the square's sides: two of them, or all four
        local function side(p, q, i1, j1, i2, j2)
            if (p > 0) ~= (q > 0) then
                local t = p / (p - q)
                cross[#cross + 1] = { (i1 + (i2 - i1) * t) * step, (j1 + (j2 - j1) * t) * step }
            end
        end
        side(a, b, i, j, i + 1, j)
        side(b, c, i + 1, j, i + 1, j + 1)
        side(c, d, i + 1, j + 1, i, j + 1)
        side(d, a, i, j + 1, i, j)
        for n = 1, #cross, 2 do
            local p, q = cross[n], cross[n + 1]
            lines[#lines + 1] = { p[1], p[2], q[1], q[2] }
        end
    end
    return lines
end

local function outline(places, mapWidth)
    local reach = math.max(50, math.min(100, mapWidth / 100)) -- yards around a place; more on a big map, to be seen
    local join = reach * 1.5 -- and this much more to find what belongs together, taken off again after
    local soft, step = reach * 0.3, reach / 3
    -- Calls fn(square, its distance) for the squares of the grid around a place.
    local function around(north, west, far, fn)
        local ci, cj, n = math.floor(north / step), math.floor(west / step), math.ceil(far / step)
        for i = ci - n, ci + n do
            for j = cj - n, cj + n do
                local dn, dw = i * step - north, j * step - west
                fn(i * ROWS + j, math.sqrt(dn * dn + dw * dw))
            end
        end
    end
    local seen, heat = {}, {}
    for _, sp in ipairs(places) do
        local same = math.floor(sp.north / reach * 2) * ROWS + math.floor(sp.west / reach * 2)
        if not seen[same] then -- many in one spot don't make it larger
            seen[same] = true
            around(sp.north, sp.west, reach + join + 4 * soft, function(k, away)
                heat[k] = (heat[k] or 0) + math.exp((reach + join - away) / soft)
            end)
        end
    end
    for k, v in pairs(heat) do heat[k] = math.max(-4, math.log(v)) end
    -- The wide shape has the gaps and holes closed. The real one is what is further than `join` inside it.
    local wide, inside = contour(heat, step), {}
    for k, v in pairs(heat) do inside[k] = v > 0 and 2 * step or -join - step end
    for _, l in ipairs(wide) do
        around((l[1] + l[3]) / 2, (l[2] + l[4]) / 2, join + 2 * step, function(k, away)
            if heat[k] and heat[k] > 0 then inside[k] = math.min(inside[k], away - join) end
        end)
    end
    return contour(inside, step)
end

-- The step's area: { key, map, cont, lines = the shape's outline or nil, marks }, or nil. `area` is it as the
-- maps show it: nothing when that is turned off. The radar goes by `step` either way.
local area, step
-- How a shape looks: the color of its inside, of its edge, and of the dark line behind the edge, if it has one.
-- The world map is tan itself, so there it is blue.
local TAN = Widget and Widget.COLORS.accent or { 1, 1, 1 }
local ON_MINIMAP = { fill = { TAN[1], TAN[2], TAN[3], 0.25 }, edge = { TAN[1], TAN[2], TAN[3], 0.9 } }
local ON_WORLD = { fill = { 0.1, 0.4, 0.92, 0.42 }, edge = { 1, 1, 1, 1 }, behind = { 0.05, 0.09, 0.19, 0.9 } }

-- Reads the step again. Whether what the maps show changed.
local readStep
local function readArea()
    local shown = area
    readStep()
    area = QCG.db and QCG.db.areas and step or nil
    return area ~= shown
end
function readStep()
    local key, map, places, marks
    if QCG.db and QCG.StepPlaces then key, map, places, marks = QCG:StepPlaces() end
    if key == (step and step.key) then return end
    step = nil
    if key then
        local _, top, left = QCG:WorldPos(map, 0, 0)
        local cont, bottom, right = QCG:WorldPos(map, 100, 100)
        if bottom then
            step = { key = key, map = map, cont = cont, top = top, left = left, height = top - bottom, width = left - right, marks = marks }
            if #places > 0 then step.lines = outline(places, step.width) end
        end
    end
end

-- Whether you are in the shape the maps have for the step you're on, or at one of its marks. Nil when it has
-- no shape. `was`: you were a moment ago. Then it takes a few yards to be out, so the radar doesn't flicker.
-- Second value: the nearest place that is in it, { cont, north, west }, for the compass.
local LEAVE, AT_MARK = 15, 40 -- yards
function QCG:InShape(was)
    readStep()
    if not (step and step.lines) then return nil end
    local cont, north, west = self:PlayerWorldPos()
    local inside, near = false, false
    if cont ~= step.cont then -- on another continent, or the game doesn't say where you are: the first one
        return false, { cont = step.cont, north = step.lines[1][1], west = step.lines[1][2] }
    end
    local best, bestN, bestW = math.huge, nil, nil
    for _, l in ipairs(step.lines) do
        local n1, w1, n2, w2 = l[1], l[2], l[3], l[4]
        -- Inside is where a line due west crosses the outline an odd number of times.
        if (n1 > north) ~= (n2 > north) and w1 + (w2 - w1) * (north - n1) / (n2 - n1) > west then inside = not inside end
        local away = (n1 - north) ^ 2 + (w1 - west) ^ 2
        if away < best then best, bestN, bestW = away, n1, w1 end
    end
    if was and best < LEAVE * LEAVE then near = true end
    for _, m in ipairs(step.marks) do
        local away = m.cont == cont and (m.north - north) ^ 2 + (m.west - west) ^ 2 or math.huge
        if away < best then best, bestN, bestW = away, m.north, m.west end
        if away <= AT_MARK * AT_MARK then near = true end
    end
    return inside or near, { cont = cont, north = bestN, west = bestW }
end

-- The guide's icon on a round plate with an edge, both tan or of `color`, for a mark on either map.
local function drawIcon(frame, icon, size, color)
    if not frame.icon then
        frame.edge = Widget.CreateTexture(frame, "BORDER", 0, Widget.MEDIA .. "Disc")
        frame.edge:SetAllPoints()
        frame.plate = Widget.CreateTexture(frame, "ARTWORK", 0, Widget.MEDIA .. "Disc")
        frame.plate:SetPoint("CENTER")
        Widget.SetColor(frame.plate, Widget.COLORS.fillDeep)
        frame.icon = frame:CreateTexture(nil, "OVERLAY")
        frame.icon:SetPoint("CENTER")
    end
    Widget.SetColor(frame.edge, color or Widget.COLORS.accent)
    Widget.SetColor(frame.icon, color or Widget.COLORS.accent)
    frame:SetSize(size, size)
    frame.plate:SetSize(size - 2.5, size - 2.5)
    frame.icon:SetSize(size * 0.62, size * 0.62)
    QCG.SetGuideIcon(frame.icon, icon)
end

-- A layer draws shapes with rows of plain color for the inside and lines for the edge.
local function newLayer(frame, look) return { frame = frame, look = look, rows = {}, edges = {}, usedRows = 0, usedEdges = 0 } end

local function startLayer(layer) layer.usedRows, layer.usedEdges = 0, 0 end

-- Hides what the last picture had and this one doesn't.
local function endLayer(layer)
    for i = layer.usedRows + 1, layer.shownRows or 0 do layer.rows[i]:Hide() end
    for i = layer.usedEdges + 1, layer.shownEdges or 0 do layer.edges[i]:Hide() end
    layer.shownRows, layer.shownEdges = layer.usedRows, layer.usedEdges
end

local function addRow(layer, point, x, y, width, height)
    local n = layer.usedRows + 1
    layer.usedRows = n
    local tex = layer.rows[n]
    if not tex then
        tex = layer.frame:CreateTexture(nil, "ARTWORK")
        layer.rows[n] = tex
    end
    tex:SetColorTexture(unpack(layer.look.fill))
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", layer.frame, point, x, y)
    tex:SetSize(width, height)
    tex:Show()
end

local function addEdge(layer, point, x1, y1, x2, y2, thick, color, level)
    if not layer.frame.CreateLine then return end
    local n = layer.usedEdges + 1
    layer.usedEdges = n
    local line = layer.edges[n]
    if not line then
        line = layer.frame:CreateLine(nil, "OVERLAY")
        layer.edges[n] = line
    end
    line:SetDrawLayer("OVERLAY", level)
    line:SetThickness(thick)
    line:SetColorTexture(unpack(color))
    line:SetStartPoint(point, layer.frame, x1, y1)
    line:SetEndPoint(point, layer.frame, x2, y2)
    line:Show()
end

-- Draws one shape. `place` turns a world position into x, y from `point` of the frame (y up). `span` gives
-- the first and last x that show at a height, or nil; `cut` cuts an edge to what shows, or returns nil.
local function drawShape(layer, lines, point, rowHeight, thick, place, span, cut)
    local rows, low, high = {}, nil, nil
    for _, l in ipairs(lines) do
        local x1, y1 = place(l[1], l[2])
        local x2, y2 = place(l[3], l[4])
        local bottom, top = math.min(y1, y2), math.max(y1, y2)
        -- Each row's middle is inside between every other crossing.
        for r = math.ceil(bottom / rowHeight - 0.5), math.ceil(top / rowHeight - 0.5) - 1 do
            local t = ((r + 0.5) * rowHeight - y1) / (y2 - y1)
            local row = rows[r]
            if not row then row = {}; rows[r] = row end
            row[#row + 1] = x1 + (x2 - x1) * t
            low, high = math.min(low or r, r), math.max(high or r, r)
        end
        if cut then x1, y1, x2, y2 = cut(x1, y1, x2, y2) end
        if x1 then
            local look = layer.look
            if look.behind then addEdge(layer, point, x1, y1, x2, y2, thick * 2, look.behind, 0) end
            addEdge(layer, point, x1, y1, x2, y2, thick, look.edge, 1)
        end
    end
    for r = low or 1, high or 0 do
        local row = rows[r]
        local from, to = -math.huge, math.huge
        if span then from, to = span((r + 0.5) * rowHeight) end
        if row and from then
            table.sort(row)
            for i = 1, #row - 1, 2 do
                local x1, x2 = math.max(row[i], from), math.min(row[i + 1], to)
                if x2 > x1 then addRow(layer, point, x1, (r + 1) * rowHeight, x2 - x1, rowHeight) end
            end
        end
    end
end

-- On the world map it is one pin as large as the map, under the other pins.
QuestCompletionGuideAreaPinMixin = CreateFromMixins(MapCanvasPinMixin)
local AreaPin = QuestCompletionGuideAreaPinMixin
local AREA_TEMPLATE = "QuestCompletionGuideAreaPinTemplate"

function AreaPin:CheckMouseButtonPassthrough() end -- it takes no mouse

function AreaPin:OnAcquired(shown)
    if not pcall(self.UseFrameLevelType, self, "PIN_FRAME_LEVEL_QUEST_BLOB") then
        self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    end
    if self.SetIgnoreGlobalPinScale then self:SetIgnoreGlobalPinScale(true) end -- it is as large as the map
    local canvas = self:GetMap():GetCanvas()
    local width, height = canvas:GetSize()
    self:SetSize(width, height)
    self:SetPosition(0.5, 0.5)
    self.layer = self.layer or newLayer(self, ON_WORLD)
    startLayer(self.layer)
    local function place(north, west)
        return (shown.left - west) / shown.width * width, (north - shown.top) / shown.height * height
    end
    local function span(y) if y < 0 and y > -height then return 0, width end end
    local function cut(x1, y1, x2, y2)
        if math.min(x1, x2) >= 0 and math.max(x1, x2) <= width and math.max(y1, y2) <= 0 and math.min(y1, y2) >= -height then
            return x1, y1, x2, y2
        end
    end
    drawShape(self.layer, shown.lines, "TOPLEFT", height / 330, height / 220, place, span, cut)
    endLayer(self.layer)
end

-- A mark is a pin of its own, over the quest givers.
QuestCompletionGuideStepPinMixin = CreateFromMixins(MapCanvasPinMixin)
local StepPin = QuestCompletionGuideStepPinMixin
local STEP_TEMPLATE = "QuestCompletionGuideStepPinTemplate"

function StepPin:CheckMouseButtonPassthrough(...)
    if InCombatLockdown() then return end
    MapCanvasPinMixin.CheckMouseButtonPassthrough(self, ...)
end

function StepPin:OnAcquired(mark)
    self.mark = mark
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI", 1)
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetPosition(mark.x / 100, mark.y / 100)
    drawIcon(self, mark.icon, 26)
end

function StepPin:OnMouseEnter()
    if not self.mark.title then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.mark.title, 1, 1, 1)
    GameTooltip:Show()
end

function StepPin:OnMouseLeave() GameTooltip:Hide() end

local AreaProvider = CreateFromMixins(MapCanvasDataProviderMixin)
function AreaProvider:RemoveAllData()
    if not self:GetMap() then return end
    self:GetMap():RemoveAllPinsByTemplate(AREA_TEMPLATE)
    self:GetMap():RemoveAllPinsByTemplate(STEP_TEMPLATE)
end
function AreaProvider:RefreshAllData()
    if not self:GetMap() then return end
    self:RemoveAllData()
    readArea()
    if not area or self:GetMap():GetMapID() ~= area.map then return end
    if area.lines then self:GetMap():AcquirePin(AREA_TEMPLATE, area) end
    for _, m in ipairs(area.marks) do
        if m.x >= 0 and m.x <= 100 and m.y >= 0 and m.y <= 100 then self:GetMap():AcquirePin(STEP_TEMPLATE, m) end
    end
end
if WorldMapFrame and WorldMapFrame.AddDataProvider then WorldMapFrame:AddDataProvider(AreaProvider) end

---------------------------------------------------------------------- places to discover, and rares
-- On the world map whatever the step is, until they are done (QCG:WorldMarks in World.lua). A rare has its icon where
-- it spawns, dots where else it can, and a line along the way it patrols.
local COLOR = { place = { 0.49, 0.83, 0.99 }, rare = { 1, 0.52, 0.36 } }
local ON_PATHS = { behind = { 0.05, 0.09, 0.19, 0.85 }, edge = { COLOR.rare[1], COLOR.rare[2], COLOR.rare[3], 1 } }
local WORLD_ICON, WORLD_DOT = 20, 9

QuestCompletionGuidePathPinMixin = CreateFromMixins(MapCanvasPinMixin)
local PathPin = QuestCompletionGuidePathPinMixin
local PATH_TEMPLATE = "QuestCompletionGuidePathPinTemplate"

function PathPin:CheckMouseButtonPassthrough() end -- it takes no mouse

function PathPin:OnAcquired(marks)
    if not pcall(self.UseFrameLevelType, self, "PIN_FRAME_LEVEL_QUEST_BLOB", 2) then
        self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    end
    if self.SetIgnoreGlobalPinScale then self:SetIgnoreGlobalPinScale(true) end -- it is as large as the map
    local width, height = self:GetMap():GetCanvas():GetSize()
    self:SetSize(width, height)
    self:SetPosition(0.5, 0.5)
    self.layer = self.layer or newLayer(self, ON_PATHS)
    startLayer(self.layer)
    local thick = height / 300
    for _, mark in ipairs(marks) do
        for _, path in ipairs(mark.paths or {}) do
            for i = 1, #path - 3, 2 do
                local x1, y1 = path[i] / 100 * width, -path[i + 1] / 100 * height
                local x2, y2 = path[i + 2] / 100 * width, -path[i + 3] / 100 * height
                addEdge(self.layer, "TOPLEFT", x1, y1, x2, y2, thick * 2.2, ON_PATHS.behind, 0)
                addEdge(self.layer, "TOPLEFT", x1, y1, x2, y2, thick, ON_PATHS.edge, 1)
            end
        end
    end
    endLayer(self.layer)
end

QuestCompletionGuideWorldPinMixin = CreateFromMixins(MapCanvasPinMixin)
local WorldPin = QuestCompletionGuideWorldPinMixin
local WORLD_TEMPLATE = "QuestCompletionGuideWorldPinTemplate"
WorldPin.CheckMouseButtonPassthrough = StepPin.CheckMouseButtonPassthrough

-- `spot`: one of the other places a rare can be; without it the mark's own.
function WorldPin:OnAcquired(mark, spot)
    self.mark, self.spot = mark, spot or mark
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetPosition(self.spot.x / 100, self.spot.y / 100)
    drawIcon(self, mark.kind, spot and WORLD_DOT or WORLD_ICON, COLOR[mark.kind])
    self.icon:SetShown(not spot)
    if spot then Widget.SetColor(self.edge, ON_PATHS.behind) end -- a dot is of its color with a dark edge
    Widget.SetColor(self.plate, spot and COLOR[mark.kind] or Widget.COLORS.fillDeep)
end

function WorldPin:OnMouseEnter()
    local tt = GameTooltip
    tt:SetOwner(self, "ANCHOR_RIGHT")
    QCG:ErrandTooltip(tt, self.mark.id)
    if self.mark.paths then
        tt:AddLine("Patrols along the line", 0.7, 0.7, 0.7)
    elseif self.mark.spots and #self.mark.spots > 0 then
        tt:AddLine("Can be in " .. #self.mark.spots + 1 .. " places", 0.7, 0.7, 0.7)
    end
    tt:AddLine("Click: waypoint here", 0.5, 0.5, 0.5)
    tt:Show()
end

function WorldPin:OnMouseLeave() GameTooltip:Hide() end

function WorldPin:OnMouseClickAction(button)
    if button ~= "LeftButton" then return end
    QCG:SetWaypoint(self:GetMap():GetMapID(), self.spot.x, self.spot.y, QCG:ErrandName(self.mark.id))
end

local WorldProvider = CreateFromMixins(MapCanvasDataProviderMixin)
function WorldProvider:RemoveAllData()
    if not self:GetMap() then return end
    self:GetMap():RemoveAllPinsByTemplate(PATH_TEMPLATE)
    self:GetMap():RemoveAllPinsByTemplate(WORLD_TEMPLATE)
end
function WorldProvider:RefreshAllData()
    if not self:GetMap() then return end
    self:RemoveAllData()
    if not (QCG.db and QCG.WorldMarks and Widget) then return end
    local marks, patrol = QCG:WorldMarks(self:GetMap():GetMapID()), false
    for _, mark in ipairs(marks) do patrol = patrol or mark.paths ~= nil end
    if patrol then self:GetMap():AcquirePin(PATH_TEMPLATE, marks) end
    for _, mark in ipairs(marks) do -- the icons over the dots
        for _, spot in ipairs(mark.spots or {}) do self:GetMap():AcquirePin(WORLD_TEMPLATE, mark, spot) end
    end
    for _, mark in ipairs(marks) do self:GetMap():AcquirePin(WORLD_TEMPLATE, mark) end
end
if WorldMapFrame and WorldMapFrame.AddDataProvider then WorldMapFrame:AddDataProvider(WorldProvider) end
QCG.WorldProviderForTest = WorldProvider -- for tools/test

-- On the minimap it moves with you, cut to the minimap's own shape.
local ROW, THICK = 2, 1.5
local YARDS = { -- across the minimap at each zoom, for a client that doesn't say
    outdoor = { [0] = 466.7, 400, 333.3, 266.7, 200, 133.3 },
    indoor = { [0] = 300, 240, 180, 120, 80, 50 },
}
local mini -- its layer
local was = {} -- what the picture was made for
local minis, MINI = {}, 20 -- the marks' frames, and their size
local onMini -- the area on the minimap now; a new one comes when the old one has faded out
local fading = false

local function minimapRadius()
    local ok, yards = pcall(function() return C_Minimap.GetViewRadius() end)
    if ok and type(yards) == "number" and yards > 0 then return yards end
    local sizes = IsIndoors and IsIndoors() and YARDS.indoor or YARDS.outdoor
    return (sizes[Minimap:GetZoom() or 0] or sizes[0]) / 2
end

local function drawMinimap()
    if area ~= onMini and not fading then
        fading = true
        QCG.UI.Anim.Fade(mini.frame, 0, onMini and 0.2 or 0.01, function(frame)
            fading, onMini = false, area
            QCG.UI.Anim.Fade(frame, 1, 0.2)
        end)
    end
    local area = onMini
    local cont, north, west
    if area and Minimap:IsVisible() then cont, north, west = QCG:PlayerWorldPos() end
    if cont ~= (area and area.cont) or not cont then
        if was.area then
            wipe(was); startLayer(mini); endLayer(mini)
            for _, f in ipairs(minis) do f:Hide() end
        end
        return
    end
    local getCVar = C_CVar and C_CVar.GetCVar or GetCVar
    local facing = getCVar and getCVar("rotateMinimap") == "1" and GetPlayerFacing() or 0
    local half, yards = Minimap:GetWidth() / 2, minimapRadius()
    if was.area == area and was.north == north and was.west == west and was.facing == facing and was.half == half and was.yards == yards then return end
    was.area, was.north, was.west, was.facing, was.half, was.yards = area, north, west, facing, half, yards

    local scale, cos, sin = half / yards, math.cos(facing), math.sin(facing)
    local function place(n, w)
        local east, up = (west - w) * scale, (n - north) * scale
        return east * cos + up * sin, up * cos - east * sin
    end
    local round = not GetMinimapShape or GetMinimapShape() == "ROUND"
    local top, bottom = half, -half
    if not round and Minimap.GetHitRectInsets then -- a minimap that isn't as high as it is wide leaves this out
        local _, _, t, b = Minimap:GetHitRectInsets()
        top, bottom = half - math.max(0, t or 0), -half + math.max(0, b or 0)
    end
    local function span(y)
        if round then
            local wide = half * half - y * y
            if wide <= 0 then return end
            wide = math.sqrt(wide)
            return -wide, wide
        end
        if y < top and y > bottom then return -half, half end
    end
    -- The part of an edge that is inside, from t0 to t1 along it.
    local function cut(x1, y1, x2, y2)
        local dx, dy, t0, t1 = x2 - x1, y2 - y1, 0, 1
        if round then
            local a, b, c = dx * dx + dy * dy, x1 * dx + y1 * dy, x1 * x1 + y1 * y1 - half * half
            local root = b * b - a * c
            if a == 0 or root <= 0 then return end
            root = math.sqrt(root)
            t0, t1 = math.max(0, (-b - root) / a), math.min(1, (-b + root) / a)
        else
            for _, s in ipairs({ { dx, half - x1 }, { -dx, half + x1 }, { dy, top - y1 }, { -dy, y1 - bottom } }) do
                if s[1] > 0 then t1 = math.min(t1, s[2] / s[1])
                elseif s[1] < 0 then t0 = math.max(t0, s[2] / s[1])
                elseif s[2] < 0 then return end
            end
        end
        if t1 > t0 then return x1 + dx * t0, y1 + dy * t0, x1 + dx * t1, y1 + dy * t1 end
    end
    startLayer(mini)
    if area.lines then drawShape(mini, area.lines, "CENTER", ROW, THICK, place, span, cut) end
    endLayer(mini)
    for i = 1, math.max(#area.marks, #minis) do
        local m, f = area.marks[i], minis[i]
        if m and not f then
            f = CreateFrame("Frame", nil, mini.frame)
            f:EnableMouse(false)
            minis[i] = f
        end
        local x, y, on
        if m then
            x, y = place(m.north, m.west)
            local from, to = span(y)
            on = from and x > from and x < to
        end
        f:SetShown(on or false)
        if on then
            f:ClearAllPoints()
            f:SetPoint("CENTER", mini.frame, "CENTER", x, y)
            drawIcon(f, m.icon, MINI)
        end
    end
end

local updater = CreateFrame("Frame")
local sinceRead, sinceDrawn, broken = 0, 0, false
updater:SetScript("OnUpdate", function(_, elapsed)
    if broken then return end
    sinceRead, sinceDrawn = sinceRead + elapsed, sinceDrawn + elapsed
    if sinceDrawn < 0.04 then return end
    sinceDrawn = 0
    local ok, err = pcall(function()
        if sinceRead >= 0.5 then
            sinceRead = 0
            if readArea() and WorldMapFrame and WorldMapFrame:IsShown() and AreaProvider:GetMap() then AreaProvider:RefreshAllData() end
        end
        if not Minimap then return end
        if not mini then
            local frame = CreateFrame("Frame", nil, Minimap)
            frame:SetAllPoints()
            frame:SetFrameLevel(Minimap:GetFrameLevel() + 1)
            frame:SetAlpha(0)
            mini = newLayer(frame, ON_MINIMAP)
        end
        drawMinimap()
    end)
    if not ok then -- told once, not on every frame
        broken = true
        if mini then startLayer(mini); endLayer(mini) end
        geterrorhandler()("QuestCompletionGuide, the current step on the maps: " .. tostring(err))
    end
end)
QCG.AreaForTest = function() readArea(); return area, mini, minis end -- for tools/test

---------------------------------------------------------------------- data provider
local Provider = CreateFromMixins(MapCanvasDataProviderMixin)

QCG.mapStats = { map = nil, givers = 0, pins = 0, refreshes = 0, err = nil }

function Provider:RemoveAllData()
    if self:GetMap() then self:GetMap():RemoveAllPinsByTemplate(PIN_TEMPLATE) end
end

local function refresh(self)
    local stats = QCG.mapStats
    stats.refreshes = stats.refreshes + 1
    self:RemoveAllData()
    if not (QCG.db and QCG.db.mapPins) then return end
    local map = self:GetMap():GetMapID()
    if not byMap then buildIndex() end
    stats.map, stats.givers, stats.pins = map, 0, 0
    for _, giver in pairs(byMap[map] or {}) do
        stats.givers = stats.givers + 1
        local quests, best = giverQuests(giver)
        if #quests > 0 then
            self:GetMap():AcquirePin(PIN_TEMPLATE, giver, quests, best)
            stats.pins = stats.pins + 1
        end
    end
end

function Provider:RefreshAllData()
    if not self:GetMap() then return end
    local ok, err = pcall(refresh, self)
    if not ok then
        QCG.mapStats.err = err
        geterrorhandler()(err)
    end
end

-- Added when the file loads, as QuestCompletist does: the world map is already there.
if WorldMapFrame and WorldMapFrame.AddDataProvider then
    WorldMapFrame:AddDataProvider(Provider)
    QCG.mapProviderAdded = true
end
function QCG:OnLogin()
    if not QCG.mapProviderAdded and WorldMapFrame and WorldMapFrame.AddDataProvider then
        WorldMapFrame:AddDataProvider(Provider)
        QCG.mapProviderAdded = true
    end
end

-- /qcg pins: what the map pins last did, to find out why none show.
function QCG:PinReport()
    local s = QCG.mapStats
    print(string.format("|cffffd100QuestCompletionGuide|r pins: provider %s, setting %s, last map %s, givers on it %d, pins placed %d, refreshes %d%s",
        QCG.mapProviderAdded and "added" or "NOT added", QCG.db.mapPins and "on" or "off", tostring(s.map), s.givers, s.pins,
        s.refreshes, s.err and ("|n error: " .. tostring(s.err)) or ""))
end

QCG:OnRefresh(function()
    if WorldMapFrame and WorldMapFrame:IsShown() and Provider:GetMap() then
        Provider:RefreshAllData()
        if WorldProvider:GetMap() then WorldProvider:RefreshAllData() end
    end
end)
