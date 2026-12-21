--[[ QuestCompletionGuide core: what the character has done, what each quest needs, and the
category toggles. The list (List.lua) and the map pins (Map.lua) read everything through here. ]]--
local ADDON, QCG = ...
_G.QuestCompletionGuide = QCG

local Quests, Npcs, Objects, Items = QCG.Quests, QCG.Npcs, QCG.Objects, QCG.Items
local F = QCG.QuestFields
local band = bit.band
local floor = math.floor

-- Quest flag bits, as tools/build_db.py writes them.
QCG.FLAG = {
    DUNGEON = 1, RAID = 2, CLASS = 4, PROFESSION = 8, SEASONAL = 16, PVP = 32, REPEATABLE = 64,
    UNAVAILABLE = 128, FOREVER_NEW = 256, BREADCRUMB = 512, NOT_IN_QUESTIE = 1024,
}
local FLAG = QCG.FLAG

-- The categories the player can turn on or off, in the order the filter menu shows them.
QCG.CATEGORIES = {
    { key = "dungeon", flag = FLAG.DUNGEON, label = "Dungeon quests" },
    { key = "raid", flag = FLAG.RAID, label = "Raid quests" },
    { key = "class", flag = FLAG.CLASS, label = "Class quests" },
    { key = "profession", flag = FLAG.PROFESSION, label = "Profession quests" },
    { key = "seasonal", flag = FLAG.SEASONAL, label = "Seasonal quests" },
    { key = "pvp", flag = FLAG.PVP, label = "PvP quests" },
    { key = "repeatable", flag = FLAG.REPEATABLE, label = "Repeatable quests" },
}

local DEFAULTS = {
    show = { dungeon = true, raid = true, class = true, profession = true, seasonal = false, pvp = false, repeatable = false },
    listDone = false,      -- list shows completed quests
    listLocked = true,     -- list shows quests whose prerequisites or level are not met yet
    listMissed = true,     -- list shows quests that can no longer be done (skipped breadcrumbs, other branch)
    mapPins = true,
    mapLocked = false,     -- map shows givers of locked quests too, greyed
}

-- Status values, best first. "other" is a quest this character can never take (wrong side,
-- race or class); "unavailable" is a quest that is not in the game.
QCG.STATUS_COLOR = {
    available = "ffffd100", active = "ff66bbff", locked = "ff9d9d9d", done = "ff40c040",
    missed = "ffff5050", other = "ff606060", unavailable = "ff606060", unknown = "ff606060",
}
QCG.STATUS_TEXT = {
    available = "Available", active = "In your quest log", locked = "Not yet", done = "Completed",
    missed = "Can no longer be done", other = "Not for this character", unavailable = "Not in the game",
    unknown = "Unknown quest",
}

-- QuestSort categories (negative zone values) by name.
local SORT_NAMES = {
    [-1] = "Epic", [-22] = "Seasonal", [-24] = "Herbalism", [-61] = "Warlock", [-81] = "Warrior",
    [-82] = "Shaman", [-101] = "Fishing", [-121] = "Blacksmithing", [-141] = "Paladin", [-161] = "Mage",
    [-162] = "Rogue", [-181] = "Alchemy", [-182] = "Leatherworking", [-201] = "Engineering",
    [-261] = "Hunter", [-262] = "Priest", [-263] = "Druid", [-264] = "Tailoring", [-284] = "Special",
    [-304] = "Cooking", [-324] = "First Aid", [-344] = "Legendary", [-364] = "Darkmoon Faire",
    [-365] = "Ahn'Qiraj War", [-366] = "Lunar Festival", [-367] = "Reputation", [-368] = "Invasion",
    [-369] = "Midsummer",
}

---------------------------------------------------------------------- player state
local completed = {}   -- questID -> true
local inLog = {}       -- questID -> true
local statusCache = {} -- questID -> status
local reasonCache = {} -- questID -> reason text or false
local player = {}

local function hasBit(mask, bitIndex)
    -- Masks go past 32 bits (Forever's added races), so no bit library here.
    return floor(mask / 2 ^ bitIndex) % 2 == 1
end

local function readPlayer()
    player.faction = UnitFactionGroup("player")
    player.race = select(3, UnitRace("player"))
    player.class = select(3, UnitClass("player"))
    player.level = UnitLevel("player")
end

local function readCompleted()
    wipe(completed)
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs() or {}) do
            completed[id] = true
        end
    elseif GetQuestsCompleted then
        for id in pairs(GetQuestsCompleted() or {}) do
            completed[id] = true
        end
    end
end

local function readLog()
    wipe(inLog)
    for i = 1, GetNumQuestLogEntries() do
        local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
        if not isHeader and questID and questID > 0 then
            inLog[questID] = true
        end
    end
end

function QCG:IsCompleted(qid) return completed[qid] == true end
function QCG:IsInLog(qid) return inLog[qid] == true end

---------------------------------------------------------------------- quest access
function QCG:Get(qid, field) local q = Quests[qid]; return q and q[F[field]] end
function QCG:Name(qid) return (Quests[qid] and Quests[qid][F.name]) or ("Quest " .. qid) end
function QCG:Flags(qid) return (Quests[qid] and Quests[qid][F.flags]) or 0 end
function QCG:HasFlag(qid, flag) return band(self:Flags(qid), flag) ~= 0 end

function QCG:ItemName(id)
    local name = GetItemInfo and GetItemInfo(id)
    return name or (Items[id] and Items[id][1]) or ("Item " .. id)
end
function QCG:NpcName(id) return (Npcs[id] and Npcs[id][1]) or ("NPC " .. id) end
function QCG:ObjectName(id) return (Objects[id] and Objects[id][1]) or ("Object " .. id) end

-- The name of a quest's zone value: an AreaID, or a negative QuestSort category.
function QCG:ZoneName(zone)
    if not zone or zone == 0 then return "Other" end
    if zone < 0 then return SORT_NAMES[zone] or ("Category " .. -zone) end
    local map = QCG.AreaToMap[zone]
    local info = map and C_Map.GetMapInfo(map)
    if info and info.name then return info.name end
    local area = C_Map.GetAreaInfo and C_Map.GetAreaInfo(zone)
    return area or ("Area " .. zone)
end

-- The list's group for a quest: the world map that shows its zone, or the zone itself.
function QCG:ZoneKey(qid)
    local zone = self:Get(qid, "zone") or 0
    if zone > 0 and QCG.AreaToMap[zone] then return "m" .. QCG.AreaToMap[zone] end
    return "z" .. zone
end

-- Whether the category toggles let a quest show at all.
function QCG:CategoryShown(qid)
    local flags = self:Flags(qid)
    for _, cat in ipairs(QCG.CATEGORIES) do
        if band(flags, cat.flag) ~= 0 and not self.db.show[cat.key] then
            return false
        end
    end
    return true
end

---------------------------------------------------------------------- availability
local function anyDoneOrActive(list)
    if not list then return nil end
    if type(list) == "number" then list = { list } end
    for _, id in ipairs(list) do
        if completed[id] or inLog[id] then return id end
    end
end

local function compute(qid)
    local q = Quests[qid]
    if not q then return "unknown" end
    if completed[qid] then return "done" end
    if inLog[qid] then return "active" end
    local flags = q[F.flags] or 0
    if band(flags, FLAG.UNAVAILABLE) ~= 0 then return "unavailable" end

    local side = q[F.side]
    if (side == 1 and player.faction ~= "Alliance") or (side == 2 and player.faction ~= "Horde") then
        return "other", (side == 1 and "Alliance only" or "Horde only")
    end
    local races = q[F.races]
    if races and races > 0 and player.race and not hasBit(races, player.race - 1) then
        return "other", "Not for your race"
    end
    local classes = q[F.classes]
    if classes and classes > 0 and player.class and not hasBit(classes, player.class - 1) then
        return "other", "Not for your class"
    end

    -- Another quest that closes this one has been taken or done.
    local closer = anyDoneOrActive(q[F.excl])
    if closer then return "missed", "Closed by " .. QCG:Name(closer) end
    local lock = q[F.lock_by]
    if lock then
        for _, id in ipairs(lock) do
            if completed[id] then return "missed", "Locked out by " .. QCG:Name(id) end
        end
    end
    -- A breadcrumb is gone once the quest it leads to is taken.
    local target = anyDoneOrActive(q[F.bc_for])
    if target then return "missed", "Skipped: breadcrumb to " .. QCG:Name(target) end

    local all = q[F.pre_all]
    if all then
        for _, id in ipairs(all) do
            if not completed[id] then return "locked", "Needs " .. QCG:Name(id) end
        end
    end
    local any = q[F.pre_any]
    if any and #any > 0 then
        local ok = false
        for _, id in ipairs(any) do
            if completed[id] then ok = true; break end
        end
        if not ok then
            return "locked", "Needs " .. QCG:Name(any[1]) .. (#any > 1 and " (or another)" or "")
        end
    end
    local req = q[F.req]
    if req and player.level and player.level < req then
        return "locked", "Requires level " .. req
    end
    return "available"
end

-- A quest's status for this character, and why when it is not available.
function QCG:Status(qid)
    local s = statusCache[qid]
    if not s then
        local reason
        s, reason = compute(qid)
        statusCache[qid], reasonCache[qid] = s, reason or false
    end
    return s, reasonCache[qid] or nil
end

function QCG:Color(status) return "|c" .. (QCG.STATUS_COLOR[status] or "ffffffff") end

---------------------------------------------------------------------- locations
-- The first spawn of an NPC or object: uiMapID, x, y (percent), and the area it is in.
function QCG:SpawnOf(kind, id)
    local rec = (kind == "npc" and Npcs or Objects)[id]
    local spawns = rec and rec[kind == "npc" and 3 or 2]
    if not spawns then return end
    local fallback
    for area, points in pairs(spawns) do -- points are flat: x1, y1, x2, y2, ...
        local map = QCG.AreaToMap[area]
        if points[1] then
            if map then return map, points[1], points[2], area end
            fallback = fallback or area
        end
    end
    return nil, nil, nil, fallback
end

-- Where to go to pick a quest up: a waypoint-able spot and a text for it.
function QCG:StarterOf(qid)
    local q = Quests[qid]
    if not q then return end
    for _, id in ipairs(q[F.st_npc] or {}) do
        local map, x, y, area = self:SpawnOf("npc", id)
        if map or area then return "npc", id, map, x, y, area end
    end
    for _, id in ipairs(q[F.st_obj] or {}) do
        local map, x, y, area = self:SpawnOf("obj", id)
        if map or area then return "obj", id, map, x, y, area end
    end
    local npc = q[F.st_npc] and q[F.st_npc][1]
    if npc then return "npc", npc end
    local obj = q[F.st_obj] and q[F.st_obj][1]
    if obj then return "obj", obj end
    local item = q[F.st_item] and q[F.st_item][1]
    if item then return "item", item end
end

function QCG:SetWaypoint(map, x, y, title)
    if not (map and x and y) then return false end
    if TomTom and TomTom.AddWaypoint then
        TomTom:AddWaypoint(map, x / 100, y / 100, { title = title })
        return true
    end
    if C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map) and UiMapPoint then
        local ok = pcall(function()
            C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100))
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                C_SuperTrack.SetSuperTrackedUserWaypoint(true)
            end
        end)
        return ok
    end
    return false
end

---------------------------------------------------------------------- tooltip
local function nameList(ids, namer, max)
    local out = {}
    for i, id in ipairs(ids) do
        if i > (max or 6) then out[#out + 1] = "..."; break end
        out[#out + 1] = namer(QCG, id)
    end
    return table.concat(out, ", ")
end

local function questNamer(self, id)
    local s = self:Status(id)
    return self:Color(s) .. self:Name(id) .. "|r"
end

function QCG:QuestTooltip(tt, qid)
    local q = Quests[qid]
    if not q then tt:AddLine("Quest " .. qid); return end
    local status, reason = self:Status(qid)
    tt:AddLine(self:Name(qid) .. "  |cffffffff[" .. (q[F.level] or "?") .. "]|r", 1, 0.82, 0)
    tt:AddLine(self:Color(status) .. QCG.STATUS_TEXT[status] .. "|r" .. (reason and ("  " .. reason) or ""))

    local tags = {}
    for _, cat in ipairs(QCG.CATEGORIES) do
        if band(q[F.flags] or 0, cat.flag) ~= 0 then tags[#tags + 1] = cat.label:gsub(" quests", "") end
    end
    if band(q[F.flags] or 0, FLAG.BREADCRUMB) ~= 0 then tags[#tags + 1] = "Breadcrumb" end
    if band(q[F.flags] or 0, FLAG.FOREVER_NEW) ~= 0 then tags[#tags + 1] = "Forever" end
    if #tags > 0 then tt:AddLine(table.concat(tags, ", "), 0.6, 0.6, 0.6) end
    tt:AddLine(" ")

    local kind, id, map, x, y, area = self:StarterOf(qid)
    if kind then
        local who = kind == "npc" and self:NpcName(id) or kind == "obj" and self:ObjectName(id) or self:ItemName(id)
        local where = ""
        if area then where = "  |cffaaaaaa" .. self:ZoneName(area) .. (x and string.format(" %.1f, %.1f", x, y) or "") .. "|r" end
        tt:AddLine("Starts: " .. (kind == "item" and "item " or "") .. "|cffffffff" .. who .. "|r" .. where, 1, 0.82, 0)
    end
    local ender = q[F.en_npc] and q[F.en_npc][1]
    if ender then tt:AddLine("Turn in: |cffffffff" .. self:NpcName(ender) .. "|r", 1, 0.82, 0)
    elseif q[F.en_obj] then tt:AddLine("Turn in: |cffffffff" .. self:ObjectName(q[F.en_obj][1]) .. "|r", 1, 0.82, 0) end

    if q[F.head] and q[F.head] ~= qid then
        tt:AddLine("Chain starts with: " .. questNamer(self, q[F.head]), 1, 0.82, 0)
    end
    if q[F.pre_all] then tt:AddLine("Needs: " .. nameList(q[F.pre_all], questNamer), 1, 0.82, 0, true) end
    if q[F.pre_any] then tt:AddLine("Needs one of: " .. nameList(q[F.pre_any], questNamer), 1, 0.82, 0, true) end
    if q[F.bc_for] then tt:AddLine("Breadcrumb to: " .. questNamer(self, q[F.bc_for]), 1, 0.82, 0, true) end
    if q[F.bcs] then tt:AddLine("Do these breadcrumbs first: " .. nameList(q[F.bcs], questNamer), 1, 0.5, 0.25, true) end
    if q[F.excl] then tt:AddLine("Closes: " .. nameList(q[F.excl], questNamer), 1, 0.5, 0.25, true) end
    if q[F.unlocks] then tt:AddLine("Leads to: " .. nameList(q[F.unlocks], questNamer), 1, 0.82, 0, true) end

    local text = q[F.obj_text] and q[F.obj_text][1]
    if text then tt:AddLine(" "); tt:AddLine(text, 1, 1, 1, true) end
    if q[F.qitems] then
        tt:AddLine(" ")
        tt:AddLine("Quest items (destroy after): |cffffffff" .. nameList(q[F.qitems], QCG.ItemName) .. "|r", 1, 0.82, 0, true)
    end
    if q[F.rew_fixed] or q[F.rew_choice] then tt:AddLine(" ") end
    if q[F.rew_fixed] then
        local ids, list = {}, q[F.rew_fixed] -- flat: itemID, count, itemID, count, ...
        for i = 1, #list, 2 do ids[#ids + 1] = list[i] end
        tt:AddLine("Rewards: |cffffffff" .. nameList(ids, QCG.ItemName) .. "|r", 1, 0.82, 0, true)
    end
    if q[F.rew_choice] then
        local ids, list = {}, q[F.rew_choice] -- flat: itemID, count, itemID, count, ...
        for i = 1, #list, 2 do ids[#ids + 1] = list[i] end
        tt:AddLine("Choose one: |cffffffff" .. nameList(ids, QCG.ItemName) .. "|r", 1, 0.82, 0, true)
    end
    tt:AddLine(" ")
    tt:AddLine("Click: waypoint to the quest giver", 0.5, 0.5, 0.5)
end

---------------------------------------------------------------------- refresh
local listeners = {}
function QCG:OnRefresh(fn) listeners[#listeners + 1] = fn end

local pending = false
function QCG:Invalidate()
    wipe(statusCache)
    wipe(reasonCache)
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        for _, fn in ipairs(listeners) do fn() end
    end)
end

---------------------------------------------------------------------- events
local ev = CreateFrame("Frame")
local function safeRegister(event) pcall(ev.RegisterEvent, ev, event) end
safeRegister("ADDON_LOADED")
safeRegister("PLAYER_LOGIN")

ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        QuestCompletionGuideDB = QuestCompletionGuideDB or {}
        local db = QuestCompletionGuideDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then
                if type(v) == "table" then
                    db[k] = {}
                    for k2, v2 in pairs(v) do db[k][k2] = v2 end
                else
                    db[k] = v
                end
            elseif type(v) == "table" then
                for k2, v2 in pairs(v) do if db[k][k2] == nil then db[k][k2] = v2 end end
            end
        end
        QCG.db = db
    elseif event == "PLAYER_LOGIN" then
        readPlayer(); readCompleted(); readLog()
        for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "PLAYER_LEVEL_UP" }) do
            safeRegister(e)
        end
        if QCG.OnLogin then QCG:OnLogin() end
        QCG:Invalidate()
    elseif event == "QUEST_TURNED_IN" then
        completed[arg1] = true
        inLog[arg1] = nil
        QCG:Invalidate()
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" then
        readLog()
        QCG:Invalidate()
    elseif event == "PLAYER_LEVEL_UP" then
        player.level = arg1 or UnitLevel("player")
        QCG:Invalidate()
    end
end)

-- After a turn-in the server's completed list can lag; read it again a little later.
function QCG:Resync()
    readCompleted(); readLog(); readPlayer()
    QCG:Invalidate()
end

SLASH_QUESTCOMPLETIONGUIDE1 = "/qcg"
SlashCmdList.QUESTCOMPLETIONGUIDE = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "map" then
        QCG.db.mapPins = not QCG.db.mapPins
        print("|cffffd100QuestCompletionGuide|r map pins " .. (QCG.db.mapPins and "on" or "off"))
        QCG:Invalidate()
    elseif msg == "guide" then
        if QCG.ToggleGuide then QCG:ToggleGuide() end
    elseif msg == "pins" then
        QCG:PinReport()
    elseif msg == "sync" then
        QCG:Resync()
        print("|cffffd100QuestCompletionGuide|r completed quests read again")
    elseif msg == "help" then
        print("|cffffd100QuestCompletionGuide|r /qcg: open the quest list. /qcg guide: open the guide. /qcg map: map pins on or off. /qcg sync: read completed quests again.")
    elseif QCG.ToggleList then
        QCG:ToggleList()
    end
end
