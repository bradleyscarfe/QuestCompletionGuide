--[[ Quest giver pins on the world map. One pin per giver spawn; its tooltip lists every quest
that giver has for this character. ]]--
local _, QCG = ...
local F = QCG.QuestFields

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
    end
end)
