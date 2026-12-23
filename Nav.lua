--[[ Our own waypoint, and the way to it. The waypoint is a marker on the world map; the compass at the
top of the screen (Compass.lua) points to it. The guide sets it to its next step; a click on a quest in
the list or on a map pin sets it there instead. ]]--
local ADDON, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget = QCG.UI.Widget
local COLORS = Widget.COLORS

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local ARRIVED_YARDS = 10
local atan2, sqrt, pi = math.atan2, math.sqrt, math.pi

local target -- { map, x, y (percent), title, sub }

---------------------------------------------------------------------- positions
-- World position in yards (north, west) and the continent, from a map position in percent.
local worldCache = {}
function QCG:WorldPos(map, x, y)
    if not (map and x and y and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local key = map .. ":" .. x .. ":" .. y
    local c = worldCache[key]
    if not c then
        if x < 0 or x > 100 or y < 0 or y > 100 then -- off the map's edge: carried on from two spots on it
            local cont, n1, w1 = self:WorldPos(map, 0, 0)
            local _, n2, w2 = self:WorldPos(map, 50, 50)
            if not n2 then return end
            c = { cont, n1 + (n2 - n1) * y / 50, w1 + (w2 - w1) * x / 50 }
        else
            local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
            if not (ok and cont and pos) then return end -- asked again next time: it may not be loaded yet
            local north, west = pos:GetXY()
            c = { cont, north, west }
        end
        worldCache[key] = c
    end
    return c[1], c[2], c[3]
end

-- What the map of the world covers of each continent, in yards: { width, height, its left edge (west),
-- its top edge (north) }. The game gives no world positions for that map itself.
local AZEROTH = 947
local ON_AZEROTH = {
    [0] = { 44688.53, 29795.12, 32601.03, 9894.93 }, -- Eastern Kingdoms, the right half
    [1] = { 44878.66, 29916.10, 8723.96, 14824.53 }, -- Kalimdor, the left half
}

-- Places on the map of a continent or the world (QCG.WideAreas), which no zone's map shows, become
-- places of the nearest zone, off its map's edge where they are outside it. So the rest of the addon
-- only knows places in zones. Done once, after login.
function QCG:SettleWideAreas()
    local zones = {}
    for area, map in pairs(self.AreaToMap) do
        local z = zones[map]
        if z then
            z.area = math.min(z.area, area)
        else
            local cont, top, left = self:WorldPos(map, 0, 0)
            local _, bottom, right = self:WorldPos(map, 100, 100)
            if bottom and top ~= bottom and left ~= right then
                zones[map] = { area = area, cont = cont, top = top, left = left, bottom = bottom, right = right }
            end
        end
    end
    local function settle(map, x, y)
        local cont, north, west
        if map == AZEROTH then
            cont = x < 50 and 1 or 0
            local c = ON_AZEROTH[cont]
            north, west = c[4] - c[2] * y / 100, c[3] - c[1] * x / 100
        else
            cont, north, west = self:WorldPos(map, x, y)
        end
        local best, bestOff, bestX, bestY
        for _, z in pairs(cont and zones or {}) do
            if z.cont == cont then
                local zx, zy = (z.left - west) / (z.left - z.right) * 100, (z.top - north) / (z.top - z.bottom) * 100
                -- Yards outside its map; inside several, the one it is most in the middle of.
                local out = sqrt((math.max(0, -zx, zx - 100) / 100 * (z.left - z.right)) ^ 2
                    + (math.max(0, -zy, zy - 100) / 100 * (z.top - z.bottom)) ^ 2)
                local off = out > 0 and out or math.max(math.abs(zx - 50), math.abs(zy - 50)) / 50 - 1
                if not best or off < bestOff or off == bestOff and z.area < best.area then best, bestOff, bestX, bestY = z, off, zx, zy end
            end
        end
        return best and best.area, bestX, bestY
    end
    for _, list in ipairs({ { self.Npcs, 3 }, { self.Objects, 2 } }) do
        for _, rec in pairs(list[1]) do
            local spawns = rec[list[2]]
            for wide, map in pairs(spawns and self.WideAreas or {}) do
                local points = spawns[wide]
                for i = 1, #(points or {}) - 1, 2 do
                    local area, x, y = settle(map, points[i], points[i + 1])
                    if area then
                        spawns[wide] = nil
                        spawns[area] = spawns[area] or {}
                        table.insert(spawns[area], x)
                        table.insert(spawns[area], y)
                    end
                end
            end
        end
    end
end

-- The player's world position, or nil inside instances and where the map has no position.
function QCG:PlayerWorldPos()
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    local px, py
    if pos then px, py = pos:GetXY() end
    if px and not (px == 0 and py == 0) then
        local ok, cont, w = pcall(C_Map.GetWorldPosFromMapPos, map, pos)
        if ok and cont and w then
            local north, west = w:GetXY()
            return cont, north, west
        end
    end
    -- Off the edge of every zone's map, such as on an island nothing shows.
    if UnitPosition and IsInInstance and not IsInInstance() then
        local north, west, _, cont = UnitPosition("player")
        if north and cont and not (north == 0 and west == 0) then return cont, north, west end
    end
end

-- Yards between two world positions; nil when they are on different continents.
function QCG:Yards(c1, n1, w1, c2, n2, w2)
    if not (c1 and c2) or c1 ~= c2 then return end
    local dn, dw = n2 - n1, w2 - w1
    return sqrt(dn * dn + dw * dw)
end

---------------------------------------------------------------------- the way there
local inArea = false -- inside the area of the guide's step
local edge -- the nearest place of that area, to walk to while you're outside

-- Whether you are where the guide's step is done: inside the area the maps show for it, to the yard (Map.lua).
-- A step in one place has no area, and then it is near that place (Guide.lua).
function QCG:LookForArea()
    local is = false
    edge = nil
    if target and target.source == "guide" and target.area then
        is, edge = self:InShape(inArea)
        if is == nil then is = self:InStepArea(target.area, inArea) end
    end
    inArea = is
end

-- What the compass (Compass.lua) shows now: "compass" with the yards to go, the way there from north
-- (anticlockwise; nil when the game can't say; to its nearest side when the step is done in an area) and words instead of the yards; or "radar" where you search
-- for what the step wants; or nothing, once you are there or where the game gives no position.
local looked = 0
function QCG:Heading()
    if not (target and self.db.arrow) then return end
    local pc, pn, pw = self:PlayerWorldPos()
    if not pc then return end
    if GetTime() - looked >= 0.25 then
        looked = GetTime()
        self:LookForArea()
    end
    if inArea then return "radar" end
    local tc, tn, tw = self:WorldPos(target.map, target.x, target.y)
    if edge then tc, tn, tw = edge.cont, edge.north, edge.west end -- to the area, not to one place in it
    local yards = self:Yards(pc, pn, pw, tc, tn, tw)
    local name = target.source ~= "guide" and target.title or nil
    if not yards then return "compass", nil, nil, tc and "On another continent" or "Not known where", name end
    if yards <= ARRIVED_YARDS and not edge then
        if name then -- your own waypoint has done its work
            self:ClearTarget()
            self:UpdateGuideTarget()
        end
        return
    end
    return "compass", yards, atan2(tw - pw, tn - pn), nil, name
end

---------------------------------------------------------------------- the target
-- Points the compass and the map marker at a place. source "guide" targets follow the guide;
-- any other target stays until the guide's next step changes or it is cleared. `area`: what is done
-- there (an objective of the guide), when it is spread over an area.
function QCG:SetTarget(map, x, y, title, sub, source, area)
    if not (map and x and y) then return false end
    target = { map = map, x = x, y = y, title = title or "", sub = sub or "", source = source, area = area }
    self:LookForArea()
    self:RefreshTargetPin()
    return true
end

function QCG:ClearTarget()
    target = nil
    self:RefreshTargetPin()
end

function QCG:GetTarget() return target end

-- The list and the map pins used to set the game's own waypoint; they now set ours.
function QCG:SetWaypoint(map, x, y, title, sub)
    return self:SetTarget(map, x, y, title, sub, "manual")
end

function QCG:ToggleCompass()
    self.db.arrow = not self.db.arrow
    if self.db.arrow then self:UpdateGuideTarget() end
    print("|cffffd100QuestCompletionGuide|r compass " .. (self.db.arrow and "on" or "off"))
end

---------------------------------------------------------------------- the map marker
QuestCompletionGuideTargetPinMixin = CreateFromMixins(MapCanvasPinMixin)
local TargetPin = QuestCompletionGuideTargetPinMixin

function TargetPin:CheckMouseButtonPassthrough(...)
    if InCombatLockdown() then return end
    MapCanvasPinMixin.CheckMouseButtonPassthrough(self, ...)
end

function TargetPin:OnAcquired(t)
    self.target = t
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI", 1)
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetSize(26, 26)
    self:SetPosition(t.x / 100, t.y / 100)
    self.Texture:SetTexture(MEDIA .. "Waypoint")
    Widget.SetColor(self.Texture, COLORS.accent)
end

function TargetPin:OnMouseEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.target.title, 1, 1, 1)
    if self.target.sub ~= "" then GameTooltip:AddLine(self.target.sub, 1, 0.82, 0) end
    if self.target.source ~= "guide" then GameTooltip:AddLine("Click to drop this waypoint", 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

function TargetPin:OnMouseLeave() GameTooltip:Hide() end

function TargetPin:OnMouseClickAction(button)
    if button ~= "LeftButton" or self.target.source == "guide" then return end
    GameTooltip:Hide()
    QCG:ClearTarget()
    QCG:UpdateGuideTarget()
end

local TargetProvider = CreateFromMixins(MapCanvasDataProviderMixin)
local TARGET_TEMPLATE = "QuestCompletionGuideTargetPinTemplate"

function TargetProvider:RemoveAllData()
    if self:GetMap() then self:GetMap():RemoveAllPinsByTemplate(TARGET_TEMPLATE) end
end

function TargetProvider:RefreshAllData()
    if not self:GetMap() then return end
    self:RemoveAllData()
    -- The guide's own step has its icon on the map instead (Map.lua).
    if not target or target.source == "guide" and QCG.db.areas then return end
    local map = self:GetMap():GetMapID()
    if map == target.map and target.x >= 0 and target.x <= 100 and target.y >= 0 and target.y <= 100 then
        self:GetMap():AcquirePin(TARGET_TEMPLATE, target)
    end
end

if WorldMapFrame and WorldMapFrame.AddDataProvider then
    WorldMapFrame:AddDataProvider(TargetProvider)
end

function QCG:RefreshTargetPin()
    if WorldMapFrame and WorldMapFrame:IsShown() and TargetProvider:GetMap() then
        TargetProvider:RefreshAllData()
    end
end
