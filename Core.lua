--[[ The Quest One core: what the character has done, what each quest needs, and the
category toggles. The list (List.lua) and the map pins (Map.lua) read everything through here. ]]--
local ADDON, QCG = ...
_G.TheQuestOne = QCG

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

-- The kinds of quests the player can turn on or off, in the order the windows show them.
QCG.CATEGORIES = {
    { key = "dungeon", flag = FLAG.DUNGEON, label = "Dungeon quests" },
    { key = "raid", flag = FLAG.RAID, label = "Raid quests" },
    { key = "class", flag = FLAG.CLASS, label = "Class quests" },
    { key = "profession", flag = FLAG.PROFESSION, label = "Profession quests" },
    { key = "seasonal", flag = FLAG.SEASONAL, label = "Seasonal quests" },
    { key = "pvp", flag = FLAG.PVP, label = "PvP quests" },
    { key = "repeatable", flag = FLAG.REPEATABLE, label = "Repeatable quests" },
    { key = "elite", label = "Elite and group quests" }, -- outside dungeons and raids: see GroupKind
}

-- What a guide does and takes in besides its own quests, chosen when it is set up (Setup.lua) for each kind of guide.
QCG.OPTIONS = {
    { key = "elite", label = "Elite and group quests", tip = "Quests that ask for more than one player. Those that lead to another quest of the guide stay in." },
    { key = "auction", label = "Use the auction house", tip = "Buys what quests ask for first, where it can be sold between players." },
    { key = "skipLow", label = "Skip quests you have outlevelled", tip = "Leaves out quests that are grey to you, unless another quest needs them." },
    { key = "rares", label = "Rares in the guide", tip = "Checking for rare mobs of your level becomes a step of the guide.",
        setup = "Looks for rare mobs of your level on the way." },
    { key = "places", label = "Explore the zone", tip = "Uncovers the parts of the map you haven't been to." },
}

local DEFAULTS = {
    show = { dungeon = true, raid = true, class = true, profession = true, seasonal = false, pvp = false, repeatable = false }, -- the guide and the maps
    options = {
        complete = { elite = true, auction = true, skipLow = false, rares = true, places = true },
        dungeon = { elite = false, auction = true, skipLow = false, rares = false, places = false },
        level = { elite = false, auction = false, skipLow = false, rares = false, places = false },
    },
    -- the quest list, which is only for looking: the kinds of quests, and how far you are with them
    listShow = { dungeon = true, raid = true, class = true, profession = true, seasonal = true, pvp = true, repeatable = true, elite = true },
    listDone = true,
    listLocked = true,     -- waiting on another quest
    listCantTake = true,   -- level too low, no profession, holiday not on
    listMissed = false,    -- can no longer be done (skipped breadcrumbs, other branch)
    mapPins = true,
    areas = true,          -- the world map and the minimap show the current step: its icon, and the area to search
    arrow = true,          -- the compass to the guide's next step, and the radar where it is done
    radarPlates = true,    -- enemy nameplates are always on, as far as they reach, as mobs are found by them
    radarRares = true,     -- a rare near you is listed at the top of the screen, whatever the step is
    auto = { accept = true, turnin = true, reward = false, gossip = true, flight = true }, -- Automation.lua; a reward can't be changed
    guideOpen = true,      -- the guide window stays open until its close button is pressed
    mapLocked = false,     -- map shows givers of locked quests too, greyed
    theme = "dark",        -- the colours of every window: "dark" or "light"
}

-- Status values, best first. "other" is a quest this character can never take (wrong side,
-- race or class); "unavailable" is a quest that is not in the game.
QCG.STATUS_TEXT = {
    available = "Available", active = "In your quest log", locked = "Waiting on another quest", done = "Completed",
    missed = "Can no longer be done", lowlevel = "Your level is too low", noskill = "Needs a profession you don't have",
    needs = "Asks for something you don't have yet",
    offseason = "Holiday not running", other = "Not for this character", unavailable = "Not in the game",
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

-- Statuses for quests the character cannot take right now: hidden unless asked for.
QCG.CANT_TAKE = { lowlevel = true, noskill = true, needs = true, offseason = true }

-- Profession QuestSort categories and their skill lines.
local SORT_SKILL = { [-24] = 182, [-101] = 356, [-121] = 164, [-181] = 171, [-182] = 165, [-201] = 202,
    [-264] = 197, [-304] = 185, [-324] = 129 }
local SKILL_NAMES = { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting",
    [202] = "Engineering", [129] = "First Aid", [356] = "Fishing", [182] = "Herbalism", [165] = "Leatherworking",
    [186] = "Mining", [393] = "Skinning", [197] = "Tailoring" }

-- Holiday bits of the quest data's holiday field (QuestCompletist's), with the calendar event IDs of each.
local HOLIDAY_EVENTS = {
    [1] = { 372 }, [2] = { 201 }, [4] = { 409 }, [8] = { 141 }, [16] = { 324, 1405 }, [32] = { 321 },
    [64] = { 423, 335 }, [128] = { 327 }, [256] = { 341 }, [512] = { 181 }, [1024] = { 404 }, [2048] = { 398 },
    [4096] = { 691 }, [8192] = { 479, 263, 264 }, [65536] = { 301 }, [131072] = { 694 },
    [262144] = { 1462, 1578 }, [524288] = { 1808 }, [1048576] = { 1395, 1400, 1407, 1429 },
    [2097152] = { 1599, 1673, 1689 }, [4194304] = { 696 }, [8388608] = { 638 }, [16777216] = { 1793 },
}
local HOLIDAY_BY_EVENT = {}
for flag, ids in pairs(HOLIDAY_EVENTS) do for _, id in ipairs(ids) do HOLIDAY_BY_EVENT[id] = flag end end

---------------------------------------------------------------------- player state
local completed = {}   -- questID -> true
local inLog = {}       -- questID -> true, but not for one that has failed
local failed = {}      -- questID -> true for one still in the log that has failed: it has to be taken again
local logNames = {}    -- quest title -> true, for variants of a quest under another ID
local logComplete = {} -- questID -> true when its objectives are done
local statusCache = {} -- questID -> status
local reasonCache = {} -- questID -> reason text or false
local aside = { status = {}, reason = {} } -- the same for another kind of guide (AsMode)
local player = {}
local skillRanks = {}  -- skill line -> rank (0 = not learned)
local activeHolidays = 0

local function skillRank(line)
    local r = skillRanks[line]
    if r then return r end
    r = 0
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        local info = C_SkillInfo.GetSkillLineInfoByID(line)
        r = info and ((info.rank or 0) + (info.modifier or 0)) or 0
    elseif GetNumSkillLines then
        local want = SKILL_NAMES[line]
        for i = 1, GetNumSkillLines() do
            local name, isHeader, _, rank = GetSkillLineInfo(i)
            if not isHeader and name == want then r = rank or 0 end
        end
    end
    skillRanks[line] = r
    return r
end

-- Today's holidays from the game's calendar, as holiday bits. The calendar must be asked for its
-- events first (C_Calendar.OpenCalendar) and set to this month while its window is closed.
local function readHolidays()
    activeHolidays = 0
    if not (C_Calendar and C_Calendar.GetNumDayEvents and C_DateAndTime) then return end
    pcall(function()
        local now = C_DateAndTime.GetCurrentCalendarTime()
        local shown = C_Calendar.GetMonthInfo(0)
        if shown.month ~= now.month or shown.year ~= now.year then
            if CalendarFrame and CalendarFrame:IsShown() then return end
            C_Calendar.SetAbsMonth(now.month, now.year)
        end
        for i = 1, C_Calendar.GetNumDayEvents(0, now.monthDay) do
            local e = C_Calendar.GetDayEvent(0, now.monthDay, i)
            local flag = e and HOLIDAY_BY_EVENT[e.eventID]
            if flag and bit.band(activeHolidays, flag) == 0 then activeHolidays = activeHolidays + flag end
        end
    end)
end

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

-- Whether a quest in the log has failed, as the game has it.
local function hasFailed(qid)
    local L = C_QuestLog
    return L and L.IsFailed and L.IsOnQuest and L.IsOnQuest(qid) and L.IsFailed(qid) and true or false
end

local function readLog()
    local before = {}
    for qid in pairs(inLog) do before[qid] = true end
    wipe(inLog); wipe(failed); wipe(logNames); wipe(logComplete)
    -- The log's lines leave out quests under a collapsed zone header, so ask about each quest too.
    local isOn = C_QuestLog and C_QuestLog.IsOnQuest
    if isOn then
        for qid, q in pairs(Quests) do
            if hasFailed(qid) then
                failed[qid] = true
            elseif isOn(qid) then
                inLog[qid] = true
                if q[F.name] then logNames[q[F.name]] = true end
            end
        end
    end
    -- WoW Forever has only the newer quest log functions; the older ones are for Classic Era.
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and info.questID and info.questID > 0 and not hasFailed(info.questID) then
                inLog[info.questID] = true
                if info.title then logNames[info.title] = true end
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        for i = 1, GetNumQuestLogEntries() do
            local title, _, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(i)
            if not isHeader and title and isComplete == -1 then
                if questID and questID > 0 then failed[questID] = true end
            elseif not isHeader and title then
                logNames[title] = true
                if questID and questID > 0 then
                    inLog[questID] = true
                    if isComplete == 1 or isComplete == true then logComplete[questID] = true end
                end
            end
        end
    end
    -- One that left the log was handed in or abandoned: the game knows which.
    local flagged = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
    if flagged then
        for qid in pairs(before) do
            if not inLog[qid] and flagged(qid) then completed[qid] = true end
        end
    end
end

-- Whether the game's answer for a quest differs from what we last read: something was missed.
function QCG:QuestChanged(qid)
    local L = C_QuestLog
    if not L or type(qid) == "string" then return false end
    if L.IsOnQuest and not completed[qid] then
        local lost = hasFailed(qid)
        if lost ~= (failed[qid] == true) then return true end
        if not lost and (L.IsOnQuest(qid) and true or false) ~= (inLog[qid] == true) then return true end
    end
    if L.IsQuestFlaggedCompleted and not completed[qid] and L.IsQuestFlaggedCompleted(qid) then
        completed[qid] = true
        return true
    end
    return false
end

function QCG:IsCompleted(qid) return completed[qid] == true end
function QCG:IsInLog(qid) return inLog[qid] == true end
function QCG:IsFailed(qid) return failed[qid] == true end
-- Ready to hand in: asked of the game each time (C_QuestLog.IsComplete, IsQuestComplete), with
-- the quest log's own flag as the fallback.
function QCG:IsLogComplete(qid)
    if type(qid) == "string" then return false end
    if completed[qid] or failed[qid] then return false end
    if C_QuestLog and C_QuestLog.IsComplete then
        local ok, r = pcall(C_QuestLog.IsComplete, qid)
        if ok and r then return true end
    end
    if C_QuestLog and C_QuestLog.ReadyForTurnIn then
        local ok, r = pcall(C_QuestLog.ReadyForTurnIn, qid)
        if ok and r then return true end
    end
    if IsQuestComplete then
        local ok, r = pcall(IsQuestComplete, qid)
        if ok and (r == true or r == 1) then return true end
    end
    return logComplete[qid] == true
end
-- How many places in the log are taken: a failed quest keeps its place until it is abandoned.
function QCG:LogCount()
    local n = 0
    for _ in pairs(inLog) do n = n + 1 end
    for _ in pairs(failed) do n = n + 1 end
    return n
end
-- A quest of the same name is in the log: the same quest under another ID (a race or class variant).
function QCG:NameInLog(qid) return logNames[self:Name(qid)] == true end

-- The game's own answer where it has one, for quest logs GetQuestLogTitle reads wrongly.
local function onQuest(qid)
    if inLog[qid] then return true end
    local idx = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)
    if idx and idx > 0 then inLog[qid] = true; return true end
    return false
end

---------------------------------------------------------------------- quest access
function QCG:Get(qid, field) local q = Quests[qid]; return q and q[F[field]] end
function QCG:Name(qid)
    if type(qid) == "string" then return self:ErrandName(qid) end -- a place or a rare: World.lua
    return (Quests[qid] and Quests[qid][F.name]) or ("Quest " .. qid)
end
function QCG:IsRepeatable(qid) return band(self:Flags(qid), FLAG.REPEATABLE) ~= 0 end
-- A true quest item (item class 12): no use for anything but its quests.
function QCG:IsQuestItem(id) return (QCG.Items[id] and QCG.Items[id][5]) == 12 end
function QCG:Flags(qid) return (Quests[qid] and Quests[qid][F.flags]) or 0 end
function QCG:HasFlag(qid, flag) return band(self:Flags(qid), flag) ~= 0 end

function QCG:ItemName(id)
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name = get and get(id)
    return name or (Items[id] and Items[id][1]) or ("Item " .. id)
end
function QCG:ItemCount(id)
    local get = C_Item and C_Item.GetItemCount or GetItemCount
    return get and get(id) or 0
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

-- One of QCG.OPTIONS, for the kind of guide you have.
function QCG:Option(key)
    local all = self.db.options
    return (all[self.db.guideMode or "complete"] or all.complete)[key]
end

-- Whether the guide and the maps take in the kinds of quests it is of.
function QCG:CategoryShown(qid)
    for _, cat in ipairs(QCG.CATEGORIES) do
        local on
        if cat.key == "elite" then on = self:Option("elite") else on = self.db.show[cat.key] end
        if not on and self:InCategory(qid, cat) then return false end
    end
    return true
end
-- How many levels below yours a quest can be before it is grey.
local function greenRange(level)
    for _, name in ipairs({ "UnitQuestTrivialLevelRange", "GetQuestGreenRange" }) do
        local ask = _G[name]
        local ok, range = pcall(ask or error, "player")
        if ok and type(range) == "number" then return range end
    end
    if level <= 5 then return level end
    return (level <= 39 and 5 + floor(level / 10) or level <= 59 and 1 + floor(level / 5) or 9) - 1
end
-- Whether the guide leaves a quest out as too low for you. One you have stays.
function QCG:OutLevelled(qid)
    if not self:Option("skipLow") then return false end
    local level, own = self:Get(qid, "level") or 0, UnitLevel("player") or 1
    return level > 0 and level < own - greenRange(own) and self:Status(qid) ~= "active"
end
function QCG:InCategory(qid, cat)
    if cat.flag then return band(self:Flags(qid), cat.flag) ~= 0 end
    local kind = self:GroupKind(qid)
    return kind == "elite" or kind == "group"
end

---------------------------------------------------------------------- quests for more than one player
-- What makes a quest one for a group: "raid", "dungeon", "elite", "group", or nil. From what it is, the
-- mobs it needs killed or looted, and the game's own tag. The data doesn't know every elite, so one you
-- target is remembered.
local groupKinds = {}
local TAGS = { [1] = "group", [62] = "raid", [81] = "dungeon", [85] = "dungeon", [88] = "raid", [89] = "raid" }
local function isElite(npc)
    return Npcs[npc] and Npcs[npc][5] == 1 or QCG.db and QCG.db.elites and QCG.db.elites[npc] or false
end
local function onlyFromElites(item)
    local it = Items[item]
    if not (it and it[2] and #it[2] > 0) or it[3] or it[6] then return false end
    for _, npc in ipairs(it[2]) do if not isElite(npc) then return false end end
    return true
end
local function groupKind(qid)
    local q = Quests[qid]
    local flags = q and q[F.flags] or 0
    if band(flags, FLAG.RAID) ~= 0 then return "raid" end
    if band(flags, FLAG.DUNGEON) ~= 0 then return "dungeon" end
    if C_QuestLog and C_QuestLog.GetQuestTagInfo then
        local ok, tag = pcall(C_QuestLog.GetQuestTagInfo, qid)
        if ok and tag and TAGS[tag.tagID] then return TAGS[tag.tagID] end
    end
    local kill, loot = q and q[F.obj_kill] or {}, q and q[F.obj_item] or {} -- flat: id, count, id, count, ...
    for i = 1, #kill, 2 do if isElite(kill[i]) then return "elite" end end
    for i = 1, #loot, 2 do if onlyFromElites(loot[i]) then return "elite" end end
    local start = q and not q[F.st_npc] and not q[F.st_obj] and q[F.st_item]
    if start and onlyFromElites(start[1]) then return "elite" end
    return false
end
function QCG:GroupKind(qid)
    if type(qid) == "string" then return nil end
    if groupKinds[qid] == nil then groupKinds[qid] = groupKind(qid) end
    return groupKinds[qid] or nil
end

local function readTarget()
    local class = UnitClassification("target")
    if not (class == "elite" or class == "rareelite" or class == "worldboss") then return end
    local npc = tonumber((UnitGUID("target") or ""):match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
    if not (npc and Npcs[npc]) or isElite(npc) then return end
    QCG.db.elites = QCG.db.elites or {}
    QCG.db.elites[npc] = true
    wipe(groupKinds)
    QCG:Invalidate()
end

-- Quests you skipped in the guide, for each character: { [quest] = the guide it was skipped in }. One you
-- take in the game after all, or get ready to hand in, isn't skipped any more; one that was ready when
-- you skipped it (marked with a "+") stays skipped.
local function skips()
    local who = UnitGUID and UnitGUID("player") or "?"
    QCG.db.skipped = QCG.db.skipped or {}
    QCG.db.skipped[who] = QCG.db.skipped[who] or {}
    return QCG.db.skipped[who]
end
function QCG:SkipQuest(qid, guide) skips()[qid] = guide .. (self:IsLogComplete(qid) and "+" or "") end
function QCG:UnskipQuest(qid) skips()[qid] = nil end
function QCG:IsSkipped(qid)
    local guide = skips()[qid]
    -- What was skipped in one kind of guide (Modes.lua) isn't in another.
    if guide and self.db.guideMode ~= (guide:sub(1, 1) == "d" and "dungeon" or guide:sub(1, 1) == "l" and "level" or nil) then return false end
    return guide ~= nil and (guide:sub(-1) == "+" or not self:IsLogComplete(qid))
end
function QCG:SkippedIn(guide)
    local out = {}
    for qid, key in pairs(skips()) do
        local st = self:Status(qid)
        if key:gsub("%+$", "") == guide and st ~= "done" and st ~= "missed" and self:IsSkipped(qid) then out[#out + 1] = qid end
    end
    table.sort(out, function(a, b) return tostring(a) < tostring(b) end) -- quests, places and rares
    return out
end

---------------------------------------------------------------------- quests that close others
-- Taking or finishing some quests closes others for good: a breadcrumb closes once the quest it leads
-- to is taken, an early errand once the later one is, and the branches of a choice close each other.
--   closers[qid]  what closes it
--   finish[qid]   what closes once it is handed in and is only given while you have it: to be done
--                 between taking it and handing it in
--   before[qid]   what it closes and isn't closed by: to be done first, or it is lost. Not when the two
--                 are further along different branches of a choice, where one never comes before the other
--   rivals[qid]   what it closes and is closed by: only one of them can be done
-- A quest is never closed by one that it needs: some lists name a quest's own chain.
local closers, before, rivals, finish

-- Whether a quest needs another one first: "done", or "taken" when it is given while you have that one.
local function needs(qid, other, seen)
    local q = Quests[qid]
    if not q or seen[qid] then return nil end
    seen[qid] = true
    local how
    for _, field in ipairs({ F.pre_all, F.pre_any }) do
        for _, p in ipairs(q[field] or {}) do
            local h = p == other and "done" or needs(p, other, seen)
            if h == "done" then return h end
            how = how or h
        end
    end
    for _, field in ipairs({ F.parent, F.after }) do
        local p = q[field]
        if p then
            local h = p == other and "taken" or needs(p, other, seen)
            if h == "done" then return h end
            how = how or h
        end
    end
    return how
end

-- Whether no character can do both: they close each other, or each way to one goes through such a pair.
local function apart(a, b, closes, seen)
    if closes[a] and closes[a][b] and closes[b] and closes[b][a] then return true end
    local A, B = Quests[a], Quests[b]
    local key = a .. ":" .. b
    if a == b or not (A and B) or seen[key] then return false end
    seen[key] = true
    local sa, sb = A[F.side], B[F.side]
    if sa and sb and sa + sb == 3 and sa ~= 0 and sb ~= 0 then return true end -- Alliance and Horde
    for _, p in ipairs(A[F.pre_all] or {}) do if apart(p, b, closes, seen) then return true end end
    for _, p in ipairs(B[F.pre_all] or {}) do if apart(a, p, closes, seen) then return true end end
    local function every(list, test)
        for _, p in ipairs(list or {}) do if not test(p) then return false end end
        return list and #list > 0
    end
    return every(A[F.pre_any], function(p) return apart(p, b, closes, seen) end)
        or every(B[F.pre_any], function(p) return apart(a, p, closes, seen) end) or false
end

local function buildClosing()
    closers, before, rivals, finish = {}, {}, {}, {}
    local function add(t, qid, id)
        t[qid] = t[qid] or {}
        t[qid][#t[qid] + 1] = id
    end
    local closes = {} -- [closer] = { [closed] = true }
    for qid, q in pairs(Quests) do
        local once = band(q[F.flags] or 0, FLAG.REPEATABLE) == 0
        local seen = {}
        local function closedBy(id)
            if id == qid or not Quests[id] or seen[id] then return end
            seen[id] = true
            local how = needs(qid, id, {})
            if how == "done" then return end
            if how then
                if once then add(finish, id, qid) end
                return
            end
            closes[id] = closes[id] or {}
            closes[id][qid] = true
            add(closers, qid, id)
        end
        if q[F.parent] then closedBy(q[F.parent]) end
        for _, id in ipairs(q[F.excl] or {}) do closedBy(id) end
        for _, id in ipairs(q[F.lock_by] or {}) do closedBy(id) end
        if q[F.bc_for] then closedBy(q[F.bc_for]) end
    end
    for id, list in pairs(closes) do
        for qid in pairs(list) do
            if closes[qid] and closes[qid][id] then
                add(rivals, id, qid)
            elseif band(Quests[qid][F.flags] or 0, FLAG.REPEATABLE) == 0 and not apart(id, qid, closes, {}) then
                add(before, id, qid)
            end
        end
    end
    for _, t in ipairs({ closers, before, rivals, finish }) do
        for _, list in pairs(t) do table.sort(list) end
    end
end

local function related(which, qid)
    if not closers then buildClosing() end
    return (which == "closers" and closers or which == "before" and before or which == "finish" and finish or rivals)[qid] or {}
end
function QCG:FinishBefore(qid) return related("finish", qid) end
function QCG:DoBefore(qid) return related("before", qid) end
function QCG:RivalsOf(qid) return related("rivals", qid) end

---------------------------------------------------------------------- availability

local metBy, refusedBy
local function has(list, id)
    for _, v in ipairs(list or {}) do if v == id then return true end end
    return false
end

-- Whether a quest closes this one only when it is handed in, not when it is taken.
local function lockedOnlyByDone(q, id)
    return has(q[F.lock_by], id) and q[F.bc_for] ~= id and not has(q[F.excl], id)
end

-- Whether a needed quest is done. For some, one that it closes will do.
function metBy(q, id)
    if completed[id] then return true end
    if q[F.swap] then
        for _, other in ipairs(related("rivals", id)) do if completed[other] then return true end end
    end
    return false
end

function QCG:Meets(qid, id) return metBy(Quests[qid], id) end

-- Whether the character knows a spell. Nil when the game can't tell.
local function knows(spell)
    local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell or IsSpellKnown
    if not known then return nil end
    local ok, yes = pcall(known, spell)
    if ok then return yes and true or false end
end

-- The character's standing with a faction as one number, 0 being the start of Neutral. Nil when the
-- game can't tell.
local function standing(faction)
    local ask = C_Reputation and C_Reputation.GetFactionDataByID
    if not ask then return nil end
    local ok, data = pcall(ask, faction)
    if not ok then return nil end
    return type(data) == "table" and data.currentStanding or 0, type(data) == "table" and data.name or nil
end

local STANDINGS = { { 42000, "Exalted" }, { 21000, "Revered" }, { 9000, "Honored" }, { 3000, "Friendly" }, { 0, "Neutral" },
    { -3000, "Unfriendly" }, { -6000, "Hostile" } }
local function standingName(value)
    for _, s in ipairs(STANDINGS) do
        if value >= s[1] then
            local over = value - s[1]
            return s[2] .. (over > 0 and value < 42000 and " (" .. over .. ")" or "")
        end
    end
    return "Hated"
end

-- What keeps the character from a quest that asks for reputation, or for Legacy Points, or nil.
-- Second value: whether it can come with time.
local function unearned(q)
    local least, most = q[F.minrep], q[F.maxrep]
    if least then
        local have, name = standing(least[1])
        if have and have < least[2] then
            return "Needs " .. standingName(least[2]) .. " with " .. (name or "a faction you haven't met"), true
        end
    end
    if most then
        local have, name = standing(most[1])
        if have and have >= most[2] then
            return "Only below " .. standingName(most[2]) .. " with " .. (name or "a faction you haven't met"), false
        end
    end
    local points = q[F.legacy]
    if points and C_MajorFactions and C_MajorFactions.GetCurrentRenownLevel then
        local track = Constants and Constants.LegacyConsts and Constants.LegacyConsts.LEGACY_REWARD_TRACK_FACTION_ID or 2802
        local ok, have = pcall(C_MajorFactions.GetCurrentRenownLevel, track)
        if ok and (have or 0) < points then return "Needs " .. points .. " Legacy Points", true end
    end
end

---------------------------------------------------------------------- what quest givers really offer
-- The data can't know everything a giver asks for. When you talk to one and a quest that should be there
-- isn't on offer, it is left out until it is, or until your next level. Kept for each character.
local handedIn, handedAt = nil, 0 -- the last quest handed in: what it opens can take the giver a moment
local function refusals()
    if not QCG.db then return {} end
    local who = UnitGUID and UnitGUID("player") or "?"
    QCG.db.refused = QCG.db.refused or {}
    QCG.db.refused[who] = QCG.db.refused[who] or {}
    return QCG.db.refused[who]
end
function refusedBy(qid)
    local r = refusals()[qid]
    -- Not offered because you didn't have what it is given for (see Fetch) says nothing.
    if r and QCG:Fetch(qid) and not r.brought then return nil end
    return r and r.level == player.level and QCG:NpcName(r.npc) or nil
end

local given -- [npc] = the quests it starts
function QCG:GivenBy(npc)
    if not given then
        given = {}
        for qid, q in pairs(Quests) do
            for _, id in ipairs(q[F.st_npc] or {}) do
                given[id] = given[id] or {}
                table.insert(given[id], qid)
            end
        end
    end
    return given[npc] or {}
end

local compute
-- offered: { [quest] = true } for everything this npc offers now.
function QCG:Offers(npc, offered)
    local list, changed = refusals(), false
    for qid in pairs(offered) do
        if list[qid] then list[qid] = nil; changed = true end
    end
    for _, qid in ipairs(self:GivenBy(npc)) do
        if not offered[qid] and compute(qid) == "available" and not failed[qid] and not self:FetchLeft(qid) then
            local fresh = false
            if handedIn and GetTime() - handedAt < 60 then
                for _, field in ipairs({ "pre_all", "pre_any" }) do fresh = fresh or has(Quests[qid][F[field]], handedIn) end
            end
            if not fresh then list[qid] = { npc = npc, level = player.level, brought = self:Fetch(qid) and true or nil }; changed = true end
        end
    end
    if changed then self:Invalidate() end
end

function compute(qid)
    local q = Quests[qid]
    if not q then return "unknown" end
    if completed[qid] then return "done" end
    if failed[qid] then return "available", "Failed: abandon it, then take it again" end
    if onQuest(qid) then return "active" end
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

    -- Holidays: a seasonal quest shows only while its holiday is on the calendar today.
    if band(flags, FLAG.SEASONAL) ~= 0 then
        local h = q[F.holiday] or 0
        if h == 0 or band(activeHolidays, h) == 0 then return "offseason" end
    end
    -- Professions: the character must have learned it, at the rank asked for.
    -- Where several are listed, any one of them will do.
    local skill = q[F.skill] or {}
    if #skill == 0 then skill = { SORT_SKILL[q[F.zone] or 0] } end
    if #skill > 0 then
        local able, names = false, {}
        for i = 1, #skill, 2 do
            local have, rank = skillRank(skill[i]), skill[i + 1] or 0
            able = able or have > 0 and have >= rank
            names[#names + 1] = (SKILL_NAMES[skill[i]] or "Profession") .. (rank > 0 and (" " .. rank) or "")
        end
        if not able then return "noskill", table.concat(names, " or ") end
    end

    -- A spell it asks for (riding, a specialisation), or one it is not for once you know it (negative).
    local spell = q[F.spell]
    if spell and knows(math.abs(spell)) == (spell < 0) then
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(math.abs(spell))
        if spell < 0 then return "other", "Not once you know " .. (name or "what it teaches") end
        return "needs", name and "Needs " .. name or "Needs a skill you haven't learned"
    end

    -- Another quest that closes this one has been taken or done.
    for _, id in ipairs(related("closers", qid)) do
        if completed[id] or (inLog[id] or failed[id]) and not lockedOnlyByDone(q, id) then
            return "missed", (q[F.bc_for] == id and "Skipped: breadcrumb to " or "Closed by ") .. QCG:Name(id)
        end
    end

    -- Given only while another quest is in your log: gone once that one is handed in.
    local parent = q[F.parent]
    if parent and completed[parent] and band(flags, FLAG.REPEATABLE) == 0 then
        return "missed", "Only while you had " .. QCG:Name(parent)
    end
    -- One listed as closed by a quest it needs in the log closes when that is handed in.
    local after = q[F.after]
    if after and completed[after] and (has(q[F.excl], after) or has(q[F.lock_by], after)) then
        return "missed", "Closed by " .. QCG:Name(after)
    end

    local req = q[F.req]
    if req and player.level and player.level < req then
        return "lowlevel", "Requires level " .. req
    end
    local maxlvl = q[F.maxlvl]
    if maxlvl and maxlvl > 0 and player.level and player.level > maxlvl then
        return "other", "Only up to level " .. maxlvl
    end

    local asks = unearned(q)
    if asks then return "needs", asks end
    local refused = refusedBy(qid)
    if refused then return "needs", "Not offered when you last talked to " .. refused end

    local all = q[F.pre_all]
    if all then
        for _, id in ipairs(all) do
            if not metBy(q, id) then return "locked", "Needs " .. QCG:Name(id) end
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
    if parent and not inLog[parent] then return "locked", "Only while " .. QCG:Name(parent) .. " is in your log" end
    if after and not (inLog[after] or completed[after]) then return "locked", "Once you have taken " .. QCG:Name(after) end
    local off = q[F.off_by]
    if off and inLog[off] then return "locked", "Hand in " .. QCG:Name(off) .. " first" end
    if QCG:FetchLeft(qid) then return "available", "Find " .. QCG:ItemName(QCG:Fetch(qid).item) .. " first" end
    return "available"
end

-- Whether a quest's giver can be found, and isn't an enemy-faction NPC.
local function givenToYou(qid)
    if not QCG:StarterOf(qid) then return false end
    local npcs = Quests[qid][F.st_npc]
    if not npcs or Quests[qid][F.st_obj] or Quests[qid][F.st_item] then return true end
    for _, id in ipairs(npcs) do
        if QCG:CanMeet(id) then return true end
    end
    return false
end

-- Whether this character can do a quest, now or later: at a higher level, or once what it needs is done.
local canDo = {}
function QCG:CanStillDo(qid)
    if canDo[qid] ~= nil then return canDo[qid] end
    canDo[qid] = false -- for one that comes back to itself
    local s = compute(qid)
    if s == "active" then
        canDo[qid] = true
    elseif (s == "available" or s == "lowlevel" or s == "locked" or s == "needs" and select(2, unearned(Quests[qid])))
        and givenToYou(qid) then
        local q, can = Quests[qid], true
        for _, p in ipairs(q[F.pre_all] or {}) do can = can and (metBy(q, p) or self:CanStillDo(p)) end
        local parent, after = q[F.parent], q[F.after]
        if parent then can = can and (inLog[parent] or self:CanStillDo(parent)) end
        if after then can = can and (inLog[after] or completed[after] or self:CanStillDo(after)) end
        local any = q[F.pre_any]
        if can and any and #any > 0 then
            can = false
            for _, p in ipairs(any) do can = can or completed[p] or self:CanStillDo(p) end
        end
        canDo[qid] = can and true or false
    end
    return canDo[qid]
end

-- The first quest that taking this one would close for good while it can still be done, or nil.
-- Only the completionist guide goes by that: the others leave such a quest for what it is.
function QCG:HeldBy(qid)
    if self.db and self.db.guideMode then return end
    for _, id in ipairs(related("before", qid)) do
        if self:CanStillDo(id) then return id end
    end
end

-- The quest it needs that is closed for good, if there is no other way to it, or nil.
local function closedBefore(qid)
    local q = Quests[qid]
    for _, id in ipairs(q[F.pre_all] or {}) do
        if not metBy(q, id) and QCG:Status(id) == "missed" then
            local other = false
            for _, r in ipairs(q[F.swap] and related("rivals", id) or {}) do other = other or QCG:CanStillDo(r) end
            if not other then return id end
        end
    end
    local first
    for _, id in ipairs(q[F.pre_any] or {}) do
        local st = QCG:Status(id)
        if st == "missed" then first = first or id
        elseif st ~= "other" and st ~= "unavailable" then return nil end
    end
    return first
end

-- A quest's status for this character, and why when it is not available. One that would close another
-- that can still be done isn't available yet: that one comes first.
function QCG:Status(qid)
    if type(qid) == "string" then return self:ErrandDone(qid) and "done" or "active" end
    local s = statusCache[qid]
    if not s then
        local reason
        s, reason = compute(qid)
        if s == "available" and not failed[qid] then
            local first = self:HeldBy(qid)
            if first then
                local fs, asks = compute(first)
                s, reason = "locked", "Do " .. QCG:Name(first) .. " first: this closes it"
                    .. (fs == "lowlevel" and " (level " .. Quests[first][F.req] .. ")"
                        or fs == "needs" and " (" .. asks:sub(1, 1):lower() .. asks:sub(2) .. ")" or "")
            end
        end
        statusCache[qid], reasonCache[qid] = s, reason or false
        local gone = s == "locked" and closedBefore(qid)
        if gone then statusCache[qid], reasonCache[qid] = "missed", "Needs " .. QCG:Name(gone) .. ", which is closed" end
    end
    return statusCache[qid], reasonCache[qid] or nil
end

---------------------------------------------------------------------- choices
-- Quests that close each other: the same quest given by several people, or two ways to go on.
-- What you picked is kept for each character, with the guide you picked it in, so that it stays in that
-- guide. Taking one in the game settles it.
local function picks()
    local who = UnitGUID and UnitGUID("player") or UnitName("player") or "?"
    QCG.db.picks = QCG.db.picks or {}
    QCG.db.picks[who] = QCG.db.picks[who] or {}
    return QCG.db.picks[who]
end
function QCG:IsPicked(qid) return picks()[qid] or false end
function QCG:PickQuest(qid, guide)
    for _, id in ipairs(self:RivalsOf(qid)) do picks()[id] = nil end
    picks()[qid] = guide or true
end
function QCG:UnpickQuest(qid) picks()[qid] = nil end
function QCG:PickedIn(guide)
    local out = {}
    for qid, key in pairs(picks()) do if key == guide then out[#out + 1] = qid end end
    table.sort(out)
    return out
end

-- The quests to choose between where this one is taken, itself first; nil when there is no choice.
-- Two with the same name and giver are one to you: the game offers the one that is yours.
function QCG:ChoicesOf(qid)
    local s = self:Status(qid)
    if #self:RivalsOf(qid) == 0 or s == "active" or s == "done" or not self:CanStillDo(qid) then return end
    local out, seen = {}, {}
    local function add(id)
        local kind, giver = self:StarterOf(id)
        local key = self:Name(id) .. ":" .. (kind == "npc" and self:NpcName(giver) or kind == "obj" and self:ObjectName(giver) or giver or "")
        if not seen[key] then seen[key] = true; out[#out + 1] = id end
    end
    add(qid)
    for _, id in ipairs(self:RivalsOf(qid)) do
        if self:CanStillDo(id) then add(id) end
    end
    return #out > 1 and out or nil
end

-- The quest taken in place of this one, once the choice is made.
function QCG:TakenInstead(qid)
    if completed[qid] or inLog[qid] then return end
    for _, id in ipairs(self:RivalsOf(qid)) do
        if completed[id] or inLog[id] or failed[id] then return id end
    end
end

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

-- Whether an NPC isn't one of the other faction's.
function QCG:CanMeet(id)
    local react = Npcs[id] and Npcs[id][4]
    return not react or react == "" or react:find(UnitFactionGroup("player") == "Horde" and "H" or "A", 1, true) ~= nil
end

-- The first of some NPCs with a known place, one of your own side if there is one: id, map, x, y, area.
function QCG:FirstNpc(ids, friendly)
    for _, id in ipairs(ids or {}) do
        if self:CanMeet(id) or not friendly then
            local map, x, y, area = self:SpawnOf("npc", id)
            if map or area then return id, map, x, y, area end
        end
    end
    if friendly then return self:FirstNpc(ids) end
end

-- Some quests are only offered while you have an item, such as the library books: { item, count, ents },
-- where ents are what it is taken from, as { "n" or "o", id }. The data has the object it lies in down as
-- another giver of the quest: one that has both, and wants the item from that object, is such a quest.
local fetches = {}
function QCG:Fetch(qid)
    local f = fetches[qid]
    if f == nil then
        f = false
        local q = Quests[qid]
        local items = q and q[F.st_npc] and q[F.st_obj] and q[F.obj_item] or {}
        for i = 1, #items, 2 do
            local item = self.Items[items[i]]
            local from, starts = item and item[3], false
            for _, o in ipairs(from or {}) do starts = starts or has(q[F.st_obj], o) end
            -- Nothing known to have it, and it is all the quest asks for: then it is the object's too.
            if not from and not (item and item[2]) and #items == 2 and not q[F.obj_kill] and not q[F.obj_obj] then
                from, starts = q[F.st_obj], true
            end
            if starts then
                f = { item = items[i], count = items[i + 1] or 1, ents = {} }
                for _, o in ipairs(from) do f.ents[#f.ents + 1] = { "o", o } end
                break
            end
        end
        fetches[qid] = f
    end
    return f or nil
end
-- Whether the item still has to be found before the quest can be taken.
function QCG:FetchLeft(qid)
    local f = self:Fetch(qid)
    return f and self:ItemCount(f.item) < f.count or false
end

-- Where to go to pick a quest up: a waypoint-able spot and a text for it.
function QCG:StarterOf(qid)
    local q = Quests[qid]
    if not q then return end
    local who, m, px, py, zone = self:FirstNpc(q[F.st_npc], true)
    if who then return "npc", who, m, px, py, zone end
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

-- Whether a quest is only given out in a dungeon or a raid: no giver of it, and nothing that drops the item it starts
-- from, is anywhere a zone's map shows.
local onlyInside = {}
function QCG:OnlyInside(qid)
    if onlyInside[qid] == nil then
        local q, outside, inside = Quests[qid], false, false
        local function look(kind, ids)
            for _, id in ipairs(ids or {}) do
                local map, _, _, area = self:SpawnOf(kind, id)
                outside, inside = outside or map ~= nil, inside or self.Dungeons[area or 0] ~= nil
            end
        end
        look("npc", q[F.st_npc])
        look("obj", q[F.st_obj])
        for _, id in ipairs(q[F.st_item] or {}) do
            local item = self.Items[id] or {}
            look("npc", item[2])
            look("obj", item[3])
        end
        onlyInside[qid] = inside and not outside
    end
    return onlyInside[qid]
end

-- QCG:SetWaypoint is in Nav.lua: our own waypoint.

---------------------------------------------------------------------- tooltip
-- "A, B and C": at most six of them.
local function named(ids, word, name)
    local out, more = {}, #ids > 6
    for i = 1, more and 6 or #ids do out[i] = (name or QCG.Name)(QCG, ids[i]) end
    if more then return table.concat(out, ", ") .. " and " .. #ids - 6 .. " more" end
    local last = table.remove(out)
    return #out > 0 and table.concat(out, ", ") .. " " .. word .. " " .. last or last
end

-- Which part of its chain a quest is, and how many parts there are, counting the longest way there and on.
local function chainPart(qid)
    local function longest(id, field, other, seen)
        if seen[id] then return seen[id] end
        seen[id] = 0 -- should it lead back to itself
        local most = 0
        local q = Quests[id]
        for _, nextOne in ipairs(q and (q[field] or q[other]) or {}) do most = math.max(most, longest(nextOne, field, other, seen)) end
        seen[id] = most + 1
        return most + 1
    end
    local part = longest(qid, F.pre_all, F.pre_any, {})
    return part, part + longest(qid, F.unlocks, nil, {}) - 1
end

local function coins(copper)
    local C, out = QCG.UI.Widget.COLORS, {}
    for _, coin in ipairs({ { 10000, "g", C.coinGold }, { 100, "s", C.coinSilver }, { 1, "c", C.coinCopper } }) do
        local n = floor(copper / coin[1])
        copper = copper - n * coin[1]
        if n > 0 then out[#out + 1] = n .. QCG.UI.Widget.ColorText(coin[3], coin[2]) end
    end
    return table.concat(out, " ")
end

local function rewards(q)
    local fixed, choice = {}, {}
    for i = 1, #(q[F.rew_fixed] or {}), 2 do fixed[#fixed + 1] = q[F.rew_fixed][i] end -- flat: itemID, count, itemID, count, ...
    for i = 1, #(q[F.rew_choice] or {}), 2 do choice[#choice + 1] = q[F.rew_choice][i] end
    local out = {}
    if (q[F.money] or 0) > 0 then out[1] = coins(q[F.money]) end
    if (q[F.xp] or 0) > 0 then
        out[#out + 1] = tostring(q[F.xp]):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse() .. " experience"
    end
    if #fixed > 0 then out[#out + 1] = named(fixed, "and", QCG.ItemName) end
    local text = table.concat(out, ", ")
    if #choice > 0 then
        text = text .. (text ~= "" and " and " or "") .. (#choice > 1 and "one of " or "") .. named(choice, "or", QCG.ItemName)
    end
    return text ~= "" and text or nil
end

-- All there is to know about a quest, in the addon's tooltip (Widgets/Tooltip.lua). The guide says what to do for it too, and
-- why it is in the guide.
function QCG:QuestTooltip(tip, qid, what, why)
    if type(qid) == "string" then return self:ErrandTooltip(tip, qid) end
    local q = Quests[qid]
    if not q then tip:Title("Quest " .. qid); return end
    local status, reason = self:Status(qid)
    tip:Title(self:Name(qid))
    local line = QCG.STATUS_TEXT[status] .. (q[F.level] and ", level " .. q[F.level] or "")
    for _, cat in ipairs(QCG.CATEGORIES) do
        if cat.flag and self:InCategory(qid, cat) then
            line = line .. ", " .. (cat.label:gsub(" quests", ""):gsub("^%u%l", string.lower))
        end
    end
    if band(q[F.flags] or 0, FLAG.BREADCRUMB) ~= 0 then line = line .. ", breadcrumb" end
    if band(q[F.flags] or 0, FLAG.FOREVER_NEW) ~= 0 then line = line .. ", new in Forever" end
    tip:Text(line)
    what = what or q[F.obj_text] and q[F.obj_text][1]
    if what then tip:Text(what) end
    if why then tip:Text(why) end

    local kind, id, _, _, _, area = self:StarterOf(qid)
    if kind then
        local who = kind == "npc" and self:NpcName(id) or kind == "obj" and self:ObjectName(id) or self:ItemName(id) .. ", an item"
        tip:Fact("Starts", who .. (area and ", " .. self:ZoneName(area) or ""))
    end
    local f = self:Fetch(qid)
    if f then tip:Fact("Bring", self:ItemName(f.item) .. ", from " .. self:ZoneName((select(4, self:SpawnOf("obj", f.ents[1][2]))))) end
    local ender, _, _, _, there = self:FirstNpc(q[F.en_npc], true)
    ender = ender or q[F.en_npc] and q[F.en_npc][1]
    if ender then tip:Fact("Ends", self:NpcName(ender) .. (there and ", " .. self:ZoneName(there) or ""))
    elseif q[F.en_obj] then tip:Fact("Ends", self:ObjectName(q[F.en_obj][1])) end
    local part, parts = chainPart(qid)
    if parts > 1 then
        local before = q[F.pre_all] and named(q[F.pre_all], "and") or q[F.pre_any] and named(q[F.pre_any], "or")
        tip:Fact("Chain", "Part " .. part .. " of " .. parts .. (before and ", after " .. before or ""))
    end
    if q[F.unlocks] then tip:Fact("Leads to", named(q[F.unlocks], "and")) end
    if q[F.bc_for] then tip:Fact("Points to", self:Name(q[F.bc_for])) end
    local reward = rewards(q)
    if reward then tip:Fact("Reward", reward) end
    local own = {}
    for _, item in ipairs(q[F.qitems] or {}) do if self:IsQuestItem(item) then own[#own + 1] = item end end
    if #own > 0 then tip:Fact("Quest items", named(own, "and", QCG.ItemName) .. ". No use for them after it") end

    -- What stands in the way, and what taking it does to others.
    if reason and status ~= "done" and status ~= "active" then
        tip:Warn((status == "noskill" and "Needs " or "") .. reason .. (status == "locked" and reason:find("^Needs") and " first" or ""))
    end
    local first, other = self:DoBefore(qid), self:RivalsOf(qid)
    if #first > 0 then tip:Warn("Do " .. named(first, "and") .. " first: taking this closes " .. (#first == 1 and "it" or "them")) end
    if #other > 0 then tip:Warn("Only one can be done: this or " .. named(other, "or")) end
    if q[F.parent] and self:IsInLog(q[F.parent]) then tip:Warn("Given only while you have " .. self:Name(q[F.parent])) end
    if #self:FinishBefore(qid) > 0 then tip:Warn("Do " .. named(self:FinishBefore(qid), "and") .. " before you hand it in") end
    local group = self:GroupKind(qid)
    if group == "elite" or group == "group" then tip:Warn("For a group") end
    if self:IsSkipped(qid) then tip:Warn("Skipped in the guide") end
    tip:Hint("Click: waypoint to who starts it")
end

---------------------------------------------------------------------- refresh
local listeners = {}
function QCG:OnRefresh(fn) listeners[#listeners + 1] = fn end

-- Runs one part on its own: an error in it is reported, and the rest still runs. /quest status lists
-- them.
local errors = {}
local function try(what, fn, ...)
    local ok, err = pcall(fn, ...)
    if ok then return end
    if not errors[what] then geterrorhandler()("The Quest One, " .. what .. ": " .. tostring(err)) end
    errors[what] = tostring(err)
end

local pending, logChanged = false, false
local function forget()
    wipe(statusCache)
    wipe(canDo)
    wipe(reasonCache)
    wipe(aside.status)
    wipe(aside.reason)
end

-- Runs a function as if you had another kind of guide, to see what that would be like (Setup.lua). Returns what it does.
function QCG:AsMode(mode, fn)
    local db = self.db
    local was, status, reason = db.guideMode, statusCache, reasonCache
    if mode == "complete" then mode = nil end
    if mode == was then return fn() end
    if aside.mode ~= mode then aside.mode = mode; wipe(aside.status); wipe(aside.reason) end
    db.guideMode, statusCache, reasonCache = mode, aside.status, aside.reason
    local ok, a, b, c = pcall(fn)
    db.guideMode, statusCache, reasonCache = was, status, reason
    if not ok then error(a, 0) end
    return a, b, c
end

function QCG:Invalidate()
    forget()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if logChanged then
            logChanged = false
            try("reading the quest log", readLog)
        end
        forget()
        for i, fn in ipairs(listeners) do try("redrawing " .. i, fn) end
    end)
end

-- The quest log changed: read it again, once for a burst of events.
function QCG:LogChanged()
    logChanged = true
    self:Invalidate()
end

-- Reads what the quest giver you are talking to offers. One with a single quest and nothing else to say
-- opens that quest straight away, without a list; a quest that follows on from the last page doesn't count.
local lastPage = -10
local function readGiver(event)
    local now = GetTime()
    local first = now - lastPage > 1.5
    lastPage = now
    if event == "QUEST_FINISHED" then return end
    local npc = tonumber((UnitGUID("npc") or ""):match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
    if not npc then return end
    local offered = {}
    if event == "GOSSIP_SHOW" then
        for _, quest in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do offered[quest.questID] = true end
    elseif event == "QUEST_GREETING" then
        for i = 1, GetNumAvailableQuests() do
            local id = select(5, GetAvailableQuestInfo(i))
            if not id then return end
            offered[id] = true
        end
    elseif not first then return
    elseif event == "QUEST_DETAIL" then offered[GetQuestID()] = true end
    QCG:Offers(npc, offered)
end

-- Which of the standings that quests ask for the character has: reputation changes with every kill, but
-- only matters when it passes one of these.
local asked, reached
local function standingsChanged()
    if not asked then
        asked, reached = {}, {}
        for _, q in pairs(Quests) do
            for _, need in ipairs({ q[F.minrep] or false, q[F.maxrep] or false }) do
                if need then asked[need[1] .. ":" .. need[2]] = need end
            end
        end
    end
    local changed = false
    for key, need in pairs(asked) do
        local has = (standing(need[1]) or 0) >= need[2]
        if reached[key] ~= has then changed, reached[key] = true, has end
    end
    return changed
end

---------------------------------------------------------------------- events
local ev = CreateFrame("Frame")
local function safeRegister(event) pcall(ev.RegisterEvent, ev, event) end
safeRegister("ADDON_LOADED")
safeRegister("PLAYER_LOGIN")

local factionsDue = false
local seen = {} -- event -> times, for /quest status
ev:SetScript("OnEvent", function(_, event, arg1)
    seen[event] = (seen[event] or 0) + 1
    if event == "ADDON_LOADED" and arg1 == ADDON then
        TheQuestOneDB = TheQuestOneDB or {}
        local db = TheQuestOneDB
        local function fill(into, from)
            for k, v in pairs(from) do
                if type(v) == "table" then
                    if type(into[k]) ~= "table" then into[k] = {} end
                    fill(into[k], v)
                elseif into[k] == nil then
                    into[k] = v
                end
            end
        end
        fill(db, DEFAULTS)
        if (db.version or 0) < 3 then
            -- These were filters of the list and the guide together.
            for _, k in ipairs({ "elite", "rares", "places" }) do
                if db.show[k] ~= nil then db.options.complete[k] = db.show[k]; db.show[k] = nil end
            end
            db.listDone, db.listLocked, db.listCantTake = true, true, true
            db.version = 3
        end
        QCG.db = db
        if QCG.UI then QCG.UI.Widget.SetTheme(db.theme) end -- before any window is made
    elseif event == "PLAYER_LOGIN" then
        -- Events first, so nothing that goes wrong below can leave us deaf to them.
        for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "PLAYER_LEVEL_UP",
            "QUEST_DATA_LOAD_RESULT", "BAG_UPDATE_DELAYED", "UNIT_QUEST_LOG_CHANGED", "QUEST_WATCH_UPDATE", "QUEST_REMOVED",
            "SKILL_LINES_CHANGED", "CALENDAR_UPDATE_EVENT_LIST", "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED",
            "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED",
            "PLAYER_TARGET_CHANGED" }) do
            safeRegister(e)
        end
        QCG.db.kills = nil -- our own kill counts, no longer kept: the game gives them
        if QCG.SettleWideAreas then try("placing what no zone's map shows", QCG.SettleWideAreas, QCG) end
        try("reading the character", readPlayer)
        try("reading completed quests", readCompleted)
        try("reading the quest log", readLog)
        if C_Calendar and C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end
        try("reading holidays", readHolidays)
        if QCG.OnLogin then try("map pins", QCG.OnLogin, QCG) end
        if not (QCG.UI and QCG.ToggleOptions and QCG.AUTOMATION) then
            print("|cffffd100The Quest One|r has new files. Close the game and start it again: a /reload doesn't load them.")
        end
        QCG:Invalidate()
    elseif event == "QUEST_TURNED_IN" then
        completed[arg1] = true
        handedIn, handedAt = arg1, GetTime()
        inLog[arg1], failed[arg1] = nil, nil
        QCG:LogChanged()
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "UNIT_QUEST_LOG_CHANGED"
        or event == "QUEST_WATCH_UPDATE" or event == "QUEST_REMOVED" or event == "QUEST_DATA_LOAD_RESULT" then
        if event == "QUEST_ACCEPTED" and type(arg1) == "number" then
            groupKinds[arg1] = nil -- the game is sure of its tag now
            QCG:UnskipQuest(arg1)
        end
        QCG:LogChanged()
    elseif event == "BAG_UPDATE_DELAYED" or event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
        QCG:Invalidate()
    elseif event == "UPDATE_FACTION" then
        if not factionsDue then
            factionsDue = true
            C_Timer.After(1, function()
                factionsDue = false
                if standingsChanged() then QCG:Invalidate() end
            end)
        end
    elseif event == "GOSSIP_SHOW" or event == "QUEST_GREETING" or event == "QUEST_DETAIL" or event == "QUEST_PROGRESS"
        or event == "QUEST_COMPLETE" or event == "QUEST_FINISHED" then
        try("reading what a quest giver offers", readGiver, event)
    elseif event == "SKILL_LINES_CHANGED" then
        wipe(skillRanks)
        QCG:Invalidate()
    elseif event == "PLAYER_TARGET_CHANGED" then
        pcall(readTarget) -- the game keeps some units to itself
    elseif event == "CALENDAR_UPDATE_EVENT_LIST" then
        local before = activeHolidays
        readHolidays()
        if activeHolidays ~= before then QCG:Invalidate() end
    elseif event == "PLAYER_LEVEL_UP" then
        player.level = arg1 or UnitLevel("player")
        QCG:Invalidate()
    end
end)

-- After a turn-in the server's completed list can lag; read it again a little later.
function QCG:Resync()
    readCompleted(); readLog(); readPlayer(); wipe(skillRanks); readHolidays()
    QCG:Invalidate()
end

SLASH_THEQUESTONE1 = "/quest"
SLASH_THEQUESTONE2 = "/qcg" -- from its old name
SlashCmdList.THEQUESTONE = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "map" then
        QCG.db.mapPins = not QCG.db.mapPins
        print("|cffffd100The Quest One|r map pins " .. (QCG.db.mapPins and "on" or "off"))
        QCG:Invalidate()
    elseif msg == "guide" then
        if QCG.ToggleGuide then QCG:ToggleGuide() end
    elseif msg == "quests" or msg == "list" then
        if QCG.ToggleList then QCG:ToggleList() end
    elseif msg == "options" or msg == "settings" then
        if QCG.ToggleOptions then QCG:ToggleOptions() end
    elseif msg == "compass" or msg == "arrow" then
        QCG:ToggleCompass()
    elseif msg == "area" then
        QCG.db.areas = not QCG.db.areas
        print("|cffffd100The Quest One|r current step on the maps " .. (QCG.db.areas and "on" or "off"))
    elseif msg == "pins" then
        QCG:PinReport()
    elseif msg == "status" then
        local n = 0
        for _ in pairs(completed) do n = n + 1 end
        print(string.format("|cffffd100The Quest One|r level %s, %d quests in the log, %d completed", tostring(player.level), QCG:LogCount(), n))
        print(string.format("   events: accepted %d, handed in %d, removed %d, log updates %d", seen.QUEST_ACCEPTED or 0,
            seen.QUEST_TURNED_IN or 0, seen.QUEST_REMOVED or 0, seen.QUEST_LOG_UPDATE or 0))
        local step = QCG.CurrentStep and QCG:CurrentStep()
        if step then print("   current step: " .. step.kind .. " " .. QCG:Name(step.qid) .. " (" .. step.qid .. "), " .. QCG:Status(step.qid)) end
        if QCG.planWhy then print("   route last changed: " .. QCG.planWhy) end
        print("   enemy nameplates: " .. (C_CVar.GetCVar("nameplateShowEnemies") == "1" and C_CVar.GetCVar("nameplateShowAll") == "1" and "always on" or "NOT always on")
            .. ", up to " .. tostring(C_CVar.GetCVar("nameplateMaxDistance")) .. " yards")
        for what, err in pairs(errors) do print("   |cffff5555error " .. what .. ":|r " .. err) end
    elseif msg == "sync" then
        wipe(refusals())
        QCG:Resync()
        print("|cffffd100The Quest One|r completed quests read again")
    elseif msg == "help" then
        print("|cffffd100The Quest One|r /quest: set up a guide. /quest guide: open the guide. /quest quests: look at all quests. /quest options: the settings. /quest map: map pins on or off. /quest compass: the compass and radar on or off. /quest area: the current step on the maps on or off. /quest sync: read completed quests again.")
    elseif QCG.ToggleSetup then
        QCG:ToggleSetup()
    end
end
