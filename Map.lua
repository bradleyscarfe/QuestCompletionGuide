--[[ What we draw on the maps: where the guide's step is done, on the world map and the minimap
(the area to search with an icon in it, or an icon where one person, mob or object is), an icon for every other
quest in the log on the world map, places to discover and rares there, and quest giver pins on the world map. There is one pin per giver spawn; its tooltip lists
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

-- The step you're on: { key, map, cont, sections, ... }, or nil. Its sections (QCG:StepPlaces) that are spread out
-- have `lines`, the outline of their area. `area` is it as the maps show it: nothing when that is turned off.
-- The radar goes by `step` either way.
local area, step
local AREA = { 0.1, 0.4, 0.92, 0.4 } -- blue, as the world map is tan itself; darker where areas lie over each other

-- The outline of a section's area. Kept by its mobs: it takes a moment to work out.
local outlines = {}
local function linesOf(section, map, width)
    local key = map .. " " .. section.id .. " " .. #section.spots
    outlines[key] = outlines[key] or outline(section.spots, width)
    return outlines[key]
end

local function isInside(lines, north, west)
    local inside = false
    for _, l in ipairs(lines) do
        -- Inside is where a line due west crosses the outline an odd number of times.
        if (l[1] > north) ~= (l[3] > north) and l[2] + (l[4] - l[2]) * (north - l[1]) / (l[3] - l[1]) > west then inside = not inside end
    end
    return inside
end

-- The middle of some places, a place itself.
local function middleOf(places)
    local m = { cont = places[1].cont, x = 0, y = 0, north = 0, west = 0 }
    for _, sp in ipairs(places) do
        for _, k in ipairs({ "x", "y", "north", "west" }) do m[k] = m[k] + sp[k] / #places end
    end
    return m
end
local function apartSq(a, b) return (a.north - b.north) ^ 2 + (a.west - b.west) ^ 2 end

-- Gives sections the place of their icon, `at`: inside the area, near the middle of its largest part, and not over
-- the icons in `taken`. `width`: the map's, in yards.
local middles = {} -- where each could go, the best first
local INSIDE = 45 -- yards: this near one of its places is in the area
local function placeIcons(sections, map, width, taken)
    local link, apart = 5 * math.max(50, math.min(100, width / 100)), width * 0.034
    for _, s in ipairs(sections) do
        if not s.spots then taken[#taken + 1] = s.at end -- these can't be anywhere else
    end
    for _, s in ipairs(sections) do
        if s.spots then
            local key = map .. " " .. s.id .. " " .. #s.spots
            local group = middles[key]
            if not group then
                local all, seen, off = {}, {}, {}
                for _, sp in ipairs(s.spots) do -- many in one spot count once
                    local same = math.floor(sp.north / link * 4) .. ":" .. math.floor(sp.west / link * 4)
                    if not seen[same] then
                        seen[same] = true
                        local on = sp.x > 1 and sp.x < 99 and sp.y > 1 and sp.y < 99 and all or off
                        on[#on + 1] = sp
                    end
                end
                if #all == 0 then all = off end
                local part = {}
                while #all > 0 do
                    local near, n = { table.remove(all) }, 1
                    while near[n] do
                        for k = #all, 1, -1 do
                            if apartSq(all[k], near[n]) <= link * link then near[#near + 1] = table.remove(all, k) end
                        end
                        n = n + 1
                    end
                    if #near > #part then part = near end
                end
                -- A place at the edge has the others around it to one side, so their middle is off it. The middle of
                -- some is only in the area when it is near a place.
                local middle, cost = middleOf(part), {}
                local function near(at, far)
                    local out = {}
                    for _, sp in ipairs(part) do if apartSq(sp, at) <= far * far then out[#out + 1] = sp end end
                    return out
                end
                group = {}
                local function try(at)
                    if #near(at, INSIDE) == 0 then return end
                    group[#group + 1] = at
                    cost[at] = math.sqrt(apartSq(at, middle)) + 2 * math.sqrt(apartSq(middleOf(near(at, link / 2)), at))
                end
                try(middle)
                for _, sp in ipairs(part) do
                    try(sp)
                    try(middleOf(near(sp, link / 2)))
                end
                table.sort(group, function(a, b) return cost[a] < cost[b] end)
                middles[key] = group
            end
            s.at = nil
            for _, sp in ipairs(group) do
                local free = true
                for _, t in ipairs(taken) do
                    free = free and apartSq(t, sp) >= apart * apart
                end
                if free then s.at = sp; break end
            end
            s.at = s.at or group[1]
            taken[#taken + 1] = s.at
        end
    end
end

-- Reads the step again. Whether what the maps show changed.
local readStep
local function readArea()
    local shown = area
    readStep()
    area = QCG.db and QCG.db.areas and step or nil
    return area ~= shown
end
function readStep()
    local key, map, sections
    if QCG.db and QCG.StepPlaces then key, map, sections = QCG:StepPlaces() end
    if key == (step and step.key) then return end
    step = nil
    if key then
        local _, top, left = QCG:WorldPos(map, 0, 0)
        local cont, bottom, right = QCG:WorldPos(map, 100, 100)
        if bottom then
            step = { key = key, map = map, cont = cont, top = top, left = left, height = top - bottom, width = left - right, sections = sections }
            for _, s in ipairs(sections) do s.lines = s.spots and linesOf(s, map, step.width) end
            placeIcons(sections, map, step.width, {})
        end
    end
end

-- Whether you are in the shape the maps have for the step you're on, or at one of its places without an area. Nil
-- when it has no area. `was`: you were a moment ago. Then it takes a few yards to be out, so the radar doesn't flicker.
-- Second value: the nearest place that is in it, { cont, north, west }, for the compass.
local LEAVE, AT_MARK = 15, 40 -- yards
function QCG:InShape(was)
    readStep()
    local first
    for _, s in ipairs(step and step.sections or {}) do first = first or s.lines and s.lines[1] end
    if not first then return nil end
    local cont, north, west = self:PlayerWorldPos()
    local inside, near = false, false
    if cont ~= step.cont then -- on another continent, or the game doesn't say where you are: the first one
        return false, { cont = step.cont, north = first[1], west = first[2] }
    end
    local best, bestN, bestW = math.huge, nil, nil
    for _, s in ipairs(step.sections) do
        for _, l in ipairs(s.lines or {}) do
            local away = (l[1] - north) ^ 2 + (l[2] - west) ^ 2
            if away < best then best, bestN, bestW = away, l[1], l[2] end
        end
        inside = inside or s.lines and isInside(s.lines, north, west) or false
    end
    if was and best < LEAVE * LEAVE then near = true end
    for _, s in ipairs(step.sections) do
        local m = s.at
        local away = not s.lines and m.cont == cont and (m.north - north) ^ 2 + (m.west - west) ^ 2 or math.huge
        if away < best then best, bestN, bestW = away, m.north, m.west end
        if away <= AT_MARK * AT_MARK then near = true end
    end
    return inside or near, { cont = cont, north = bestN, west = bestW }
end

-- The guide's icon in a color.
local function drawIcon(frame, icon, size, color)
    if not frame.icon then
        frame.icon = frame:CreateTexture(nil, "OVERLAY")
        frame.icon:SetPoint("CENTER")
    end
    frame.icon:SetSize(size, size)
    QCG.SetGuideIcon(frame.icon, icon)
    Widget.SetColor(frame.icon, color)
end

-- A flat disc with the guide's icon in it: brass with a navy rim for the step you're on, navy for the others.
local function drawBadge(frame, icon, size, now)
    local COLORS = Widget.COLORS
    if not frame.disc then
        frame.rim = frame:CreateTexture(nil, "BORDER")
        frame.rim:SetAllPoints()
        frame.disc = frame:CreateTexture(nil, "ARTWORK")
        frame.disc:SetPoint("TOPLEFT", 1.5, -1.5)
        frame.disc:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
        for _, tex in ipairs({ frame.rim, frame.disc }) do tex:SetTexture(Widget.MEDIA .. "Disc") end
    end
    frame:SetSize(size, size)
    Widget.SetColor(frame.rim, COLORS.fill)
    Widget.SetColor(frame.disc, now and COLORS.accent or COLORS.fill)
    drawIcon(frame, icon, size * 0.62, now and COLORS.fill or COLORS.accent)
end

-- A layer draws shapes with rows, and paths with lines.
local function newLayer(frame) return { frame = frame, rows = {}, lines = {}, usedRows = 0, usedLines = 0 } end

local function startLayer(layer) layer.usedRows, layer.usedLines = 0, 0 end

-- Hides what the last picture had and this one doesn't.
local function endLayer(layer)
    for i = layer.usedRows + 1, layer.shownRows or 0 do layer.rows[i]:Hide() end
    for i = layer.usedLines + 1, layer.shownLines or 0 do layer.lines[i]:Hide() end
    layer.shownRows, layer.shownLines = layer.usedRows, layer.usedLines
end

local function addRow(layer, color, point, x, y, width, height)
    local n = layer.usedRows + 1
    layer.usedRows = n
    local tex = layer.rows[n]
    if not tex then
        tex = layer.frame:CreateTexture(nil, "ARTWORK")
        layer.rows[n] = tex
    end
    tex:SetColorTexture(unpack(color))
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", layer.frame, point, x, y)
    tex:SetSize(width, height)
    tex:Show()
end

local function addLine(layer, color, point, x1, y1, x2, y2, thick)
    if not layer.frame.CreateLine then return end
    local n = layer.usedLines + 1
    layer.usedLines = n
    local line = layer.lines[n]
    if not line then
        line = layer.frame:CreateLine(nil, "OVERLAY")
        layer.lines[n] = line
    end
    line:SetThickness(thick)
    line:SetColorTexture(unpack(color))
    line:SetStartPoint(point, layer.frame, x1, y1)
    line:SetEndPoint(point, layer.frame, x2, y2)
    line:Show()
end

-- Draws one shape. `place` turns a world position into x, y from `point` of the frame (y up). `span` gives
-- the first and last x that show at a height, or nil.
local function drawShape(layer, lines, point, rowHeight, place, span)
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
    end
    for r = low or 1, high or 0 do
        local row = rows[r]
        local from, to = -math.huge, math.huge
        if span then from, to = span((r + 0.5) * rowHeight) end
        if row and from then
            table.sort(row)
            for i = 1, #row - 1, 2 do
                local x1, x2 = math.max(row[i], from), math.min(row[i + 1], to)
                if x2 > x1 then addRow(layer, AREA, point, x1, (r + 1) * rowHeight, x2 - x1, rowHeight) end
            end
        end
    end
end

-- On the world map the areas are one pin as large as the map, under the other pins. What you point at has a
-- second one, so its area shows, or stands out from the others.
QuestCompletionGuideAreaPinMixin = CreateFromMixins(MapCanvasPinMixin)
local AreaPin = QuestCompletionGuideAreaPinMixin
local AREA_TEMPLATE, HOVER_TEMPLATE = "QuestCompletionGuideAreaPinTemplate", "QuestCompletionGuideHoverPinTemplate"

function AreaPin:CheckMouseButtonPassthrough() end -- it takes no mouse

-- `shown`: a map as `step` has it. `sections`: those to draw.
function AreaPin:OnAcquired(shown, sections)
    if not pcall(self.UseFrameLevelType, self, "PIN_FRAME_LEVEL_QUEST_BLOB") then
        self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    end
    if self.SetIgnoreGlobalPinScale then self:SetIgnoreGlobalPinScale(true) end -- it is as large as the map
    local canvas = self:GetMap():GetCanvas()
    local width, height = canvas:GetSize()
    self:SetSize(width, height)
    self:SetPosition(0.5, 0.5)
    self.layer = self.layer or newLayer(self)
    startLayer(self.layer)
    local function place(north, west)
        return (shown.left - west) / shown.width * width, (north - shown.top) / shown.height * height
    end
    local function span(y) if y < 0 and y > -height then return 0, width end end
    for _, s in ipairs(sections) do
        if s.lines then drawShape(self.layer, s.lines, "TOPLEFT", height / 330, place, span) end
    end
    endLayer(self.layer)
end

-- Each section has an icon, over the quest givers: { id, icon, steps, at, spots } from QCG:StepPlaces or
-- QCG:LogPlaces.
QuestCompletionGuideStepPinMixin = CreateFromMixins(MapCanvasPinMixin)
local StepPin = QuestCompletionGuideStepPinMixin
local STEP_TEMPLATE = "QuestCompletionGuideStepPinTemplate"
local BADGE = 24

function StepPin:CheckMouseButtonPassthrough(...)
    if InCombatLockdown() then return end
    MapCanvasPinMixin.CheckMouseButtonPassthrough(self, ...)
end

-- `on`: the map it is on, as `step` has it. `now`: a section of the step you're on.
function StepPin:OnAcquired(section, on, now)
    self.section, self.on = section, on
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI", now and 2 or 1)
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetPosition(section.at.x / 100, section.at.y / 100)
    drawBadge(self, section.icon, BADGE, now)
end

function StepPin:OnMouseEnter()
    local s, map = self.section, self:GetMap()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    self.title = QCG:SectionTooltip(GameTooltip, s)
    GameTooltip:AddLine("Click: waypoint here", 0.5, 0.5, 0.5)
    GameTooltip:Show()
    if s.spots then
        s.lines = s.lines or linesOf(s, self.on.map, self.on.width)
        map:AcquirePin(HOVER_TEMPLATE, self.on, { s })
    end
end

function StepPin:OnMouseLeave()
    GameTooltip:Hide()
    if self:GetMap() then self:GetMap():RemoveAllPinsByTemplate(HOVER_TEMPLATE) end
end

function StepPin:OnMouseClickAction(button)
    if button ~= "LeftButton" then return end
    QCG:SetWaypoint(self.on.map, self.section.at.x, self.section.at.y, self.title)
end

local AreaProvider = CreateFromMixins(MapCanvasDataProviderMixin)
function AreaProvider:RemoveAllData()
    if not self:GetMap() then return end
    for _, template in ipairs({ HOVER_TEMPLATE, AREA_TEMPLATE, STEP_TEMPLATE }) do self:GetMap():RemoveAllPinsByTemplate(template) end
end
function AreaProvider:RefreshAllData()
    if not self:GetMap() then return end
    self:RemoveAllData()
    readArea()
    if not (QCG.db and QCG.db.areas and QCG.LogPlaces and Widget) then return end
    local map = self:GetMap():GetMapID()
    local on, taken = area and area.map == map and area or nil, {}
    if on then self:GetMap():AcquirePin(AREA_TEMPLATE, on, on.sections) end
    for i, s in ipairs(on and on.sections or {}) do taken[i] = s.at end
    if not on then
        local _, top, left = QCG:WorldPos(map, 0, 0)
        local _, bottom, right = QCG:WorldPos(map, 100, 100)
        if not (top and bottom) then return end -- a map of a continent, or of a city's floor
        on = { map = map, top = top, left = left, height = top - bottom, width = left - right }
    end
    local later = QCG:LogPlaces(map, on.sections)
    placeIcons(later, map, on.width, taken)
    for i, sections in ipairs({ later, on.sections or {} }) do
        for _, s in ipairs(sections) do
            if s.at.x >= 0 and s.at.x <= 100 and s.at.y >= 0 and s.at.y <= 100 then
                for _, x in ipairs(s.steps) do x.spot = x.spot or s.at end
                self:GetMap():AcquirePin(STEP_TEMPLATE, s, on, i == 2)
            end
        end
    end
end
if WorldMapFrame and WorldMapFrame.AddDataProvider then WorldMapFrame:AddDataProvider(AreaProvider) end
QCG.AreaProviderForTest = AreaProvider -- for tools/test

---------------------------------------------------------------------- places to discover, and rares
-- On the world map whatever the step is, until they are done (QCG:WorldMarks in World.lua). A rare has one icon,
-- and a line along the way it patrols. Where else it can be shows, smaller, while you point at the icon.
-- A place is dark like the ink of the map, so it isn't taken for a part of the step.
local COLOR = { place = { 0.1, 0.11, 0.18, 1 }, rare = { 0.8, 0.12, 0.1, 1 } }
local WORLD_ICON, WORLD_SPOT = 17, 11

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
    self.layer = self.layer or newLayer(self)
    startLayer(self.layer)
    local thick = height / 300
    for _, mark in ipairs(marks) do
        for _, path in ipairs(mark.paths or {}) do
            for i = 1, #path - 3, 2 do
                local x1, y1 = path[i] / 100 * width, -path[i + 1] / 100 * height
                local x2, y2 = path[i + 2] / 100 * width, -path[i + 3] / 100 * height
                addLine(self.layer, COLOR.rare, "TOPLEFT", x1, y1, x2, y2, thick)
            end
        end
    end
    endLayer(self.layer)
end

QuestCompletionGuideWorldPinMixin = CreateFromMixins(MapCanvasPinMixin)
local WorldPin = QuestCompletionGuideWorldPinMixin
local WORLD_TEMPLATE = "QuestCompletionGuideWorldPinTemplate"
WorldPin.CheckMouseButtonPassthrough = StepPin.CheckMouseButtonPassthrough

function WorldPin:OnAcquired(mark)
    self.mark = mark
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetPosition(mark.x / 100, mark.y / 100)
    self:SetSize(WORLD_ICON, WORLD_ICON)
    drawIcon(self, mark.kind, WORLD_ICON, COLOR[mark.kind])
end

-- One of the other places the rare you point at can be.
QuestCompletionGuideSpotPinMixin = CreateFromMixins(MapCanvasPinMixin)
local SpotPin = QuestCompletionGuideSpotPinMixin
local SPOT_TEMPLATE = "QuestCompletionGuideSpotPinTemplate"

function SpotPin:CheckMouseButtonPassthrough() end -- it takes no mouse

function SpotPin:OnAcquired(spot)
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetPosition(spot.x / 100, spot.y / 100)
    self:SetSize(WORLD_SPOT, WORLD_SPOT)
    drawIcon(self, "rare", WORLD_SPOT, COLOR.rare)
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
    for _, spot in ipairs(self.mark.spots or {}) do self:GetMap():AcquirePin(SPOT_TEMPLATE, spot) end
end

function WorldPin:OnMouseLeave()
    GameTooltip:Hide()
    if self:GetMap() then self:GetMap():RemoveAllPinsByTemplate(SPOT_TEMPLATE) end
end

function WorldPin:OnMouseClickAction(button)
    if button ~= "LeftButton" then return end
    QCG:SetWaypoint(self:GetMap():GetMapID(), self.mark.x, self.mark.y, QCG:ErrandName(self.mark.id))
end

local WorldProvider = CreateFromMixins(MapCanvasDataProviderMixin)
function WorldProvider:RemoveAllData()
    if not self:GetMap() then return end
    self:GetMap():RemoveAllPinsByTemplate(PATH_TEMPLATE)
    self:GetMap():RemoveAllPinsByTemplate(WORLD_TEMPLATE)
    self:GetMap():RemoveAllPinsByTemplate(SPOT_TEMPLATE)
end
function WorldProvider:RefreshAllData()
    if not self:GetMap() then return end
    self:RemoveAllData()
    if not (QCG.db and QCG.WorldMarks and Widget) then return end
    local marks, patrol = QCG:WorldMarks(self:GetMap():GetMapID()), false
    for _, mark in ipairs(marks) do patrol = patrol or mark.paths ~= nil end
    if patrol then self:GetMap():AcquirePin(PATH_TEMPLATE, marks) end
    for _, mark in ipairs(marks) do self:GetMap():AcquirePin(WORLD_TEMPLATE, mark) end
end
if WorldMapFrame and WorldMapFrame.AddDataProvider then WorldMapFrame:AddDataProvider(WorldProvider) end
QCG.WorldProviderForTest = WorldProvider -- for tools/test

-- On the minimap it moves with you, cut to the minimap's own shape.
local ROW = 2
local YARDS = { -- across the minimap at each zoom, for a client that doesn't say
    outdoor = { [0] = 466.7, 400, 333.3, 266.7, 200, 133.3 },
    indoor = { [0] = 300, 240, 180, 120, 80, 50 },
}
local mini -- its layer
local was = {} -- what the picture was made for
local minis, MINI = {}, 18 -- the icons' frames, and their size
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
    startLayer(mini)
    for _, s in ipairs(area.sections) do
        if s.lines then drawShape(mini, s.lines, "CENTER", ROW, place, span) end
    end
    endLayer(mini)
    for i = 1, math.max(#area.sections, #minis) do
        local s, f = area.sections[i], minis[i]
        local m = s and s.at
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
            drawBadge(f, s.icon, MINI, true)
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
            mini = newLayer(frame)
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
        if AreaProvider:GetMap() then AreaProvider:RefreshAllData() end
    end
end)
