-- Offline smoke test: loads the addon in plain Lua 5.1 with a stub WoW API, then drives the list
-- and the map provider. Usage (from the repo root): lua5.1 tools/test/run.lua
local unpack = unpack or table.unpack
local log = {}
local function noop() end

-- A frame or texture: any method not defined is a no-op returning nil.
local Obj = {}
Obj.__index = function(t, k)
    if k == "lines" or k == "atlas" then return nil end
    local v = rawget(Obj, k)
    if v ~= nil then return v end
    return noop
end
local function newObj(kind) return setmetatable({ kind = kind, shown = true, scripts = {}, events = {} }, Obj) end
function Obj:SetScript(name, fn) self.scripts[name] = fn end
function Obj:GetScript(name) return self.scripts[name] end
function Obj:RegisterEvent(e) self.events[e] = true; frames_by_event[e] = frames_by_event[e] or {}; table.insert(frames_by_event[e], self) end
function Obj:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function Obj:Hide() self.shown = false end
function Obj:IsShown() return self.shown end
function Obj:SetText(t) rawset(self, "_text", t) end
function Obj:GetText() return rawget(self, "_text") or "" end
function Obj:CreateFontString() return newObj("FontString") end
function Obj:CreateTexture() return newObj("Texture") end
function Obj:SetAtlas(a) self.atlas = a; return true end
function Obj:AddLine(t) table.insert(self.lines, t or "") end
function Obj:AddDoubleLine(a, b) table.insert(self.lines, (a or "") .. " | " .. (b or "")) end
function Obj:SetOwner() self.lines = {} end
frames_by_event = {}

function CreateFrame(kind, name, parent, template)
    local f = newObj(kind)
    f.shown = kind ~= "Frame" or name == nil
    if name then _G[name] = f end
    return f
end
UIParent = newObj("Frame")
GameTooltip = newObj("GameTooltip"); GameTooltip.lines = {}
UISpecialFrames = {}
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
bit = { band = function(a, b)
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then r = r + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
end }
SlashCmdList = {}
local timers = {}
local tickers = {}
C_Timer = { After = function(_, fn) table.insert(timers, fn) end, NewTicker = function(_, fn) table.insert(tickers, fn) end }
local function runTimers() while #timers > 0 do table.remove(timers, 1)() end end
function GameTooltip_Hide() end
function InCombatLockdown() return false end
function print(...) table.insert(log, table.concat({ ... }, " ")) end

-- A level 20 Human Warrior in Elwynn Forest who has done a few early quests.
function UnitFactionGroup() return "Alliance" end
function UnitRace() return "Human", "Human", 1 end
function UnitClass() return "Warrior", "WARRIOR", 1 end
LEVEL = 20
function UnitLevel() return LEVEL end
DONE = { 783, 7, 15, 21, 18, 33, 3903, 6 }
C_QuestLog = { GetAllCompletedQuestIDs = function() return DONE end }
LOG_CHECK = true
LOG = { 5545 }
function GetNumQuestLogEntries() return #LOG end
function GetQuestLogTitle(i) return "q", 1, nil, false, false, false, 1, LOG[i] end
function GetItemInfo() return nil end
function UnitName() return "Test" end
function GetRealmName() return "R" end
function UnitGUID(u) return u == "player" and "Player-1" or nil end
strsplit = function(sep, s) local t = {} for p in (s .. sep):gmatch("(.-)%" .. sep) do t[#t + 1] = p end return unpack(t) end
local MAPS = { [1429] = { name = "Elwynn Forest", parentMapID = 1415 }, [1415] = { name = "Eastern Kingdoms", parentMapID = 947 } }
C_Map = {
    GetMapInfo = function(id) return MAPS[id] or { name = "Map" .. id, parentMapID = 1414 } end,
    GetAreaInfo = function(id) return "Area" .. id end,
    GetBestMapForUnit = function() return 1429 end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function() table.insert(log, "waypoint set") end,
}
-- World positions: each map is a 3000-yard square, placed side by side on its continent.
local KALIMDOR = { [1411]=1,[1412]=1,[1413]=1,[1438]=1,[1439]=1,[1440]=1,[1441]=1,[1442]=1,[1443]=1,[1444]=1,[1445]=1,
    [1446]=1,[1447]=1,[1448]=1,[1449]=1,[1450]=1,[1451]=1,[1452]=1,[1454]=1,[1456]=1,[1457]=1 }
local function vec(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end
CreateVector2D = vec
C_Map.GetWorldPosFromMapPos = function(map, v) return KALIMDOR[map] or 0, vec(-v.y * 3000, -v.x * 3000 - (map % 100) * 3000) end
C_Map.GetPlayerMapPosition = function() return vec(0.42, 0.65) end
function GetPlayerFacing() return 0 end
function UnitPosition() return 0, 0, 0, 0 end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
function CreateFromMixins(...) local t = {} for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end
MapCanvasPinMixin = {}
local pins = {}
local mapObj = {
    GetMapID = function() return 1429 end,
    RemoveAllPinsByTemplate = function() pins = {} end,
    AcquirePin = function(self, template, ...)
        local pin = CreateFromMixins(template:find("Target") and QuestCompletionGuideTargetPinMixin or QuestCompletionGuidePinMixin)
        pin.Texture = newObj("Texture")
        for _, m in ipairs({"UseFrameLevelType","SetScalingLimits","SetSize"}) do pin[m] = function() end end
        pin.SetPosition = function(p, x, y) p.x, p.y = x, y end
        pin.GetMap = function() return self end
        pin:OnAcquired(...)
        if not template:find("Target") then table.insert(pins, pin) end
    end,
}
MapCanvasDataProviderMixin = { GetMap = function(self) return self.owningMap end, OnMapChanged = function() end }
WorldMapFrame = newObj("Frame")
function WorldMapFrame:AddDataProvider(p) p.owningMap = mapObj; self.provider = p end
function geterrorhandler() return error end
unpack = unpack or table.unpack

UIDropDownMenu_CreateInfo = function() return {} end
local menuItems
UIDropDownMenu_AddButton = function(info) table.insert(menuItems, info) end
UIDropDownMenu_Initialize = function(menu, fn) menu.init = fn end
ToggleDropDownMenu = function(level, _, menu) menuItems = {}; menu.init(menu, level, nil) end
CloseDropDownMenus = noop

-- Load in TOC order.
collectgarbage("collect")
local before = collectgarbage("count")
local ns = {}
for line in io.lines("QuestCompletionGuide.toc") do
    local f = line:match("^([%w_\\]+%.lua)%s*$")
    if f then
        local chunk = assert(loadfile((f:gsub("\\", "/"))))
        chunk("QuestCompletionGuide", ns)
    end
end
collectgarbage("collect")
local dataKB = collectgarbage("count") - before

local function fire(event, ...)
    for _, f in ipairs(frames_by_event[event] or {}) do f.scripts.OnEvent(f, event, ...) end
end
fire("ADDON_LOADED", "QuestCompletionGuide")
fire("PLAYER_LOGIN")
runTimers()

local QCG = ns
local counts = {}
for qid in pairs(QCG.Quests) do local s = QCG:Status(qid); counts[s] = (counts[s] or 0) + 1 end
local parts = {}
for k, v in pairs(counts) do parts[#parts + 1] = k .. "=" .. v end
table.sort(parts)
io.write("statuses: ", table.concat(parts, " "), "\n")

-- The list on "where I am".
SlashCmdList.QUESTCOMPLETIONGUIDE("")
runTimers()
local list = _G.QuestCompletionGuideList
assert(list and list.shown, "list did not open")
QCG:RefreshList()
local function showView(n)
    for i = 1, math.min(n, #QCG.listView) do
        local e = QCG.listView[i]
        io.write("  ", e.header or (QCG:Status(e.qid) .. " [" .. (QCG:Get(e.qid, "level") or "?") .. "] " .. QCG:Name(e.qid)), "\n")
    end
    io.write("  (", #QCG.listView, " rows)\n")
end
io.write("--- list, where I am (Elwynn) ---\n"); showView(12)
-- Tooltip for a quest with rewards and a chain.
GameTooltip:SetOwner()
QCG:QuestTooltip(GameTooltip, 6)
io.write("\n--- tooltip for quest 6 ---\n", table.concat(GameTooltip.lines, "\n"), "\n")
GameTooltip:SetOwner()
QCG:QuestTooltip(GameTooltip, 54)
io.write("--- tooltip for quest 54 ---\n", table.concat(GameTooltip.lines, "\n"), "\n")

-- All zones view and the filters menu.
QCG.db.listZone = "all"; QCG:RefreshList()
io.write("--- list, all zones ---\n"); showView(5)
QCG.db.listZone = "auto"; QCG:RefreshList()
local menu = CreateFrame("Frame", "QuestCompletionGuideMenu")
local initFn
UIDropDownMenu_Initialize = function(m, fn) m.init = fn; initFn = fn end
menu.kind = "zones"; menuItems = {}; QCG.ToggleList(QCG); QCG.ToggleList(QCG)


-- Map pins on Elwynn Forest.
WorldMapFrame.provider:RefreshAllData()
io.write("Elwynn pins: ", #pins, "\n")
if pins[1] then
    GameTooltip:SetOwner(); pins[1]:OnMouseEnter()
    io.write("--- first pin tooltip ---\n", table.concat(GameTooltip.lines, "\n"), "\n")
    pins[1]:OnMouseClickAction("LeftButton")
end

-- The guide for Westfall (map 1436) and for Elwynn.
for _, key in ipairs({ "m1436", "m1429", "m1433", "z717" }) do
    QCG.db.guideZone = key
    QCG:ToggleGuide()
    io.write("--- guide ", key, ": ", #QCG.guideSteps, " entries ---\n")
    for i = 1, #QCG.guideSteps do if (QCG.guideSteps[i].outside or QCG.guideSteps[i].skipped or QCG.guideSteps[i].header) and not QCG.guideSteps[i].prep then local e = QCG.guideSteps[i]; io.write("  * ", e.header or (i .. ". " .. QCG:Name(e.qid) .. " " .. tostring(e.why or e.by)), "\n") end end
    for i = 1, math.min(12, #QCG.guideSteps) do
        local e = QCG.guideSteps[i]
        local names = {}
        for _, x in ipairs(e.steps or {}) do names[#names + 1] = x.kind .. " " .. QCG:Name(x.qid) end
        if e.travel then io.write("  ", i, ". ", QCG:RideText(e.travel), " from ", e.travel.from.name, "\n") elseif e.prep then io.write("  prep: ", e.count, "x ", QCG:ItemName(e.prep), "\n") else
        io.write("  ", e.header or (i .. ". [" .. table.concat(names, " + ") .. "] " .. QCG:Name(e.qid) .. " [" .. (QCG:Get(e.qid, "level") or "?") .. "] " .. ((e.spot and e.spot.label) or "") .. (e.outside and " OUTSIDE" or "") .. (e.why and (" (" .. e.why .. ")") or "")), "\n") end
    end
    QCG:ToggleGuide()
end

function GetQuestLogIndexByID(q) return q == 5545 and 1 or 0 end
function GetNumQuestLeaderBoards() return 2 end
function GetQuestLogLeaderBoard(j) return j == 1 and "Bundle of Wood: 4/8" or "Thing: 1/1", "item", j == 2 end
QCG.db.guideZone = "m1429"
QCG:ToggleGuide()
local stop
for _, e in ipairs(QCG.guideSteps) do if e.steps then stop = e; break end end
io.write("--- current stop ---\n", table.concat(QCG:StopProgress(stop), "\n"), "\n")
QCG:ToggleGuide()
QCG:UpdateGuideTarget()
local t = QCG:GetTarget()
io.write("arrow target: ", t and (t.title .. " / " .. t.sub .. string.format(" at %d %.1f,%.1f", t.map, t.x, t.y)) or "none", "\n")
QCG:UpdateArrow()

-- Prep list for Westfall and the Barrens-type hand-ins.
function GetItemCount() return 0 end
for _, key in ipairs({ "m1436", "m1433", "m1437" }) do
    QCG.db.guideZone = key
    local prep = QCG:PrepItems(QCG:GuideSteps())
    local names = {}
    for _, p in ipairs(prep) do names[#names + 1] = p.count .. "x " .. QCG:ItemName(p.prep) .. (p.vendor and (" [" .. QCG:NpcName(p.vendor) .. "]") or "") end
    io.write("prep ", key, ": ", table.concat(names, "; "), "\n")
end
-- An item-started quest's pick-up step.
for _, x in ipairs(QCG:GuideSteps()) do
    if x.starter then io.write("item start: ", QCG:Name(x.qid), " / ", x.starter.label, " spots ", #x.starter.spots, "\n"); break end
end

-- Order check: in every guide, no quest's step comes before its pick-up, nor a hand-in before its objectives.
for _, key in ipairs({ "m1436", "m1429", "m1433", "m1437", "m1440" }) do
    QCG.db.guideZone = key
    QCG:GuidePlan(key, true)
    local seen, bad = {}, 0
    for _, x in ipairs(QCG:GuideSteps()) do
        local s = seen[x.qid] or {}
        seen[x.qid] = s
        if x.kind ~= "accept" and not s.accept and QCG:Status(x.qid) ~= "active" then bad = bad + 1 end
        if x.kind == "turnin" and s.doLeft then bad = bad + 1 end
        s[x.kind] = true
    end
    io.write("order check ", key, ": ", bad, " out of order\n")
end

-- Overlap: Kobold Vermin (6) spawn around Elwynn 48,36; a spot there overlaps, one far away doesn't.
local t = { ents = { { "n", 6 } } }
io.write("overlap near: ", tostring(QCG:ObjectiveOverlaps(t, { map = 1429, x = 48.9, y = 36.4 })),
    ", far: ", tostring(QCG:ObjectiveOverlaps(t, { map = 1429, x = 80, y = 80 })), "\n")

-- A kill for quest 7 (Kobold Vermin, 10 needed) while it is in the log, when the game says 0/1.
table.insert(LOG, 7)
DONE[4] = 0
local cl
function CombatLogGetCurrentEventInfo() return 0, "PARTY_KILL", false, "Player-1", "", 0, 0, "Creature-0-1-2-3-6-0000" end
fire("QUEST_LOG_UPDATE"); runTimers()
fire("COMBAT_LOG_EVENT_UNFILTERED"); fire("COMBAT_LOG_EVENT_UNFILTERED"); runTimers()
function GetQuestLogIndexByID(q) return q == 7 and 2 or 0 end
function GetNumQuestLeaderBoards() return 1 end
function GetQuestLogLeaderBoard() return "Kobold Vermin slain: 0/1", "monster", false end
io.write("kills counted: ", QCG:KillCount(7, 6), "\n")
io.write(table.concat(QCG:StopProgress({ steps = { { kind = "do", qid = 7, spot = { label = "Kill Kobold Vermin" } } } }), "\n"), "\n")

-- Turning in a quest updates statuses.
local before6 = QCG:Status(5545)
fire("QUEST_TURNED_IN", 5545)
runTimers()
io.write("5545: ", before6, " -> ", QCG:Status(5545), "\n")
collectgarbage("collect")
io.write(string.format("memory: data %.1f MB, total after use %.1f MB\n", dataKB / 1024, collectgarbage("count") / 1024))
io.write("log: ", table.concat(log, " / "), "\n")

-- Scenario: level 55 partway through the Linken chain (Linken's Sword in the log), Un'Goro guide.
LEVEL = 55
for _, q in ipairs({ 3844, 3845, 3908, 3909, 3912, 3913, 4041 }) do DONE[#DONE + 1] = q end
LOG = { 3914 }
fire("PLAYER_LEVEL_UP", 55)
fire("QUEST_LOG_UPDATE")
runTimers()
QCG.db.guideZone = "m1449"
QCG:GuidePlan("m1449", true)
local chain = { [3914] = 1, [3941] = 1, [3942] = 1, [4084] = 1, [4005] = 1, [3961] = 1 }
local pos = {}
for n, x in ipairs(QCG:GuideSteps()) do
    if chain[x.qid] then
        io.write(("  linken %d. %s %s %s\n"):format(n, x.kind, QCG:Name(x.qid), x.spot and x.spot.map or "?"))
    end
end

-- Bungle in the Jungle (listed under Tanaris, done in Un'Goro) once its prerequisite is done.
DONE[#DONE + 1] = 4493; DONE[#DONE + 1] = 4494
fire("QUEST_TURNED_IN", 4493); fire("QUEST_TURNED_IN", 4494)
runTimers()
QCG:GuidePlan("m1449", true)
local bungle = {}
for _, x in ipairs(QCG:GuideSteps()) do if x.qid == 4496 then bungle[#bungle + 1] = x.kind .. "@" .. (x.spot and x.spot.map or "?") end end
io.write("bungle: ", QCG:Status(4496), " ", table.concat(bungle, ", "), "\n")
assert(#bungle >= 3, "Bungle in the Jungle is not in the Un'Goro guide")

-- Play the whole guide: do each step the current stop shows, through game events only, with every
-- quest under a collapsed header (so the log's own lines are empty). The stop must move on and the
-- arrow must always have a target.
local ON, READY, FLAGGED = { [3914] = true }, {}, {}
LOG = {}
C_QuestLog.IsOnQuest = function(q) return ON[q] or false end
C_QuestLog.IsComplete = function(q) return READY[q] or false end
C_QuestLog.IsQuestFlaggedCompleted = function(q) return FLAGGED[q] or false end
if not QuestCompletionGuideGuide:IsShown() then QCG:ToggleGuide() end
fire("QUEST_LOG_UPDATE"); runTimers()
QCG:GuidePlan("m1449", true); QCG:RefreshGuide(); QCG:UpdateGuideTarget()
local played, noArrow, stuck = 0, 0, nil
while played < 600 do
    local stop = QCG:CurrentStop()
    if not stop then break end
    local x
    for _, y in ipairs(stop.steps) do if not y.optional and not QCG:StepDone(y) then x = y; break end end
    if not x then stuck = "stop with nothing to do"; break end
    if not QCG:GetTarget() and x.spot and x.spot.map then noArrow = noArrow + 1 end
    if x.kind == "accept" then ON[x.qid] = true; fire("QUEST_ACCEPTED", x.qid)
    elseif x.kind == "do" then READY[x.qid] = true; fire("QUEST_LOG_UPDATE")
    else ON[x.qid] = nil; FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid); fire("QUEST_LOG_UPDATE") end
    runTimers()
    played = played + 1
    if not QCG:StepDone(x) then stuck = x.kind .. " " .. QCG:Name(x.qid) .. " " .. QCG:Status(x.qid); break end
end
io.write(("played %d steps, %d without an arrow, left %d, stuck: %s\n"):format(played, noArrow, #QCG:GuideSteps(), tostring(stuck)))
assert(not stuck and noArrow == 0 and #QCG:GuideSteps() == 0, "the guide did not play through")


-- Travel: play the guide again, now moving about. Flights and boats must come up where they're
-- worth it, use only discovered flight points, hold while flying, and drop off on landing.
local here, onTaxi = { 1449, 45, 8 }, false
local known = { [1449] = true, [1446] = true, [1448] = true, [1439] = true, [1437] = true, [1455] = true, [1452] = true }
C_Map.GetBestMapForUnit = function() return here[1] end
C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
UnitOnTaxi = function() return onTaxi end
C_TaxiMap = { GetTaxiNodesForMap = function(m)
    local out = {}
    for i, f in ipairs(QCG.Flights) do
        if f[1] == m then
            out[#out + 1] = { nodeID = i, name = "FP" .. f[1], faction = f[5] == "A" and 2 or f[5] == "H" and 1 or 0,
                position = vec(f[2] / 100, f[3] / 100), isUndiscovered = not known[f[1]] }
        end
    end
    return out
end }
fire("TAXI_NODE_STATUS_CHANGED"); runTimers()
local function at(m, x, y) local c, n, w = QCG:WorldPos(m, x, y); return { cont = c, north = n, west = w } end
local function show(legs)
    local t = {}
    for _, l in ipairs(legs) do
        t[#t + 1] = QCG:RideText(l) .. " from " .. l.from.name
        if l.how == "Fly" then assert(known[l.from.map] and known[l.to.map], "used an undiscovered flight path") end
    end
    return table.concat(t, ", ")
end
local ungoro = at(1449, 45, 8)
local trips = { show(QCG:Route(ungoro, at(1449, 60, 60))), show(QCG:Route(ungoro, at(1439, 40, 40))), show(QCG:Route(ungoro, at(1455, 50, 50))) }
io.write("travel in Un'Goro: [", trips[1], "] to Darkshore: [", trips[2], "] to Ironforge: [", trips[3], "]\n")
assert(trips[1] == "" and trips[2]:find("^Fly to FP1439 from FP1449") and trips[3]:find("^Fly to FP1439.*Boat to"))

local t0, steps, rides, rows = os.clock(), 0, 0, {}
ON, READY, FLAGGED = { [3914] = true }, {}, {}
QCG:Resync()
fire("QUEST_LOG_UPDATE"); runTimers()
QCG:GuidePlan("m1449", true); QCG:RefreshGuide(); QCG:UpdateGuideTarget()
for _, e in ipairs(QCG.guideSteps) do if e.travel then rows[#rows + 1] = QCG:RideText(e.travel) end end
io.write("rides in the list: ", table.concat(rows, ", "), "\n")
while steps < 600 do
    local x, stop = QCG:CurrentStep()
    if not stop then break end
    if x then
        for _ = 1, 9 do
            for _, fn in ipairs(tickers) do fn() end
            local legs = QCG:TravelNow()
            if #legs == 0 then break end
            local leg, t = legs[1], QCG:GetTarget()
            assert(t and t.map == leg.from.map and t.x == leg.from.x, "the arrow is not at the " .. leg.how)
            here = { leg.from.map, leg.from.x, leg.from.y }
            assert(QCG:TravelNow()[1].to == leg.to, "the ride changed on the way to it")
            if leg.how == "Fly" then
                onTaxi = true; here = { 1441, 50, 50 }
                for _, fn in ipairs(tickers) do fn() end
                assert(QCG:TravelNow()[1].to == leg.to, "the ride was lost in the air")
                onTaxi = false
            end
            here = { leg.to.map, leg.to.x, leg.to.y }
            local after = QCG:TravelNow()
            assert(not after[1] or after[1].to ~= leg.to, "the ride did not finish on arrival")
            rides = rides + 1
        end
        for _, fn in ipairs(tickers) do fn() end
        local t = QCG:GetTarget()
        assert(t and t.map == x.spot.map and t.x == x.spot.x, "the arrow is not at the step after travelling")
        here = { x.spot.map, x.spot.x, x.spot.y }
    else
        for _, y in ipairs(stop.steps) do if not y.optional and not QCG:StepDone(y) then x = y; break end end
    end
    if x.kind == "accept" then ON[x.qid] = true; fire("QUEST_ACCEPTED", x.qid)
    elseif x.kind == "do" then READY[x.qid] = true; fire("QUEST_LOG_UPDATE")
    else ON[x.qid] = nil; FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid); fire("QUEST_LOG_UPDATE") end
    runTimers()
    steps = steps + 1
end
io.write(("travelled: %d steps, %d rides, left %d, %.2fs\n"):format(steps, rides, #QCG:GuideSteps(), os.clock() - t0))
assert(rides > 0 and #QCG:GuideSteps() == 0)
