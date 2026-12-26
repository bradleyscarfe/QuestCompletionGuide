-- Offline smoke test: loads the addon in plain Lua 5.1 with a stub WoW API, then drives the list
-- and the map provider. Usage (from the repo root): lua5.1 tools/test/run.lua
local unpack = unpack or table.unpack
local log = {}
local function noop() end

-- A frame or texture: any method not defined is a no-op returning nil.
local Obj = {}
Obj.__index = Obj
setmetatable(Obj, { __index = function(_, k)
    if type(k) == "string" and k:find("^%u") then return noop end -- a method; anything else is a field
end })
combat = false
function InCombatLockdown() return combat end
local function newObj(kind) return setmetatable({ kind = kind, shown = true, scripts = {}, events = {} }, Obj) end
function Obj:SetScript(name, fn) self.scripts[name] = fn end
-- As in the game, a hook runs after the script it is put on.
function Obj:HookScript(name, fn)
    local before = self.scripts[name]
    self.scripts[name] = before and function(...) before(...); fn(...) end or fn
end
function Obj:GetScript(name) return self.scripts[name] end
function Obj:RegisterEvent(e) self.events[e] = true; frames_by_event[e] = frames_by_event[e] or {}; table.insert(frames_by_event[e], self) end
function Obj:Show() if self.secure and InCombatLockdown() then error("a secure button shown in a fight", 2) end self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function Obj:Hide()
    if self.secure and InCombatLockdown() then error("a secure button hidden in a fight", 2) end
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Obj:IsShown() return self.shown end
function Obj:SetShown(on) if on then self:Show() else self.shown = false end end
function Obj:IsVisible() return self.shown end
function Obj:IsEnabled() return true end
function Obj:IsMouseOver() return false end
function Obj:GetName() return self.name end
function Obj:GetParent() return self.parent end
function Obj:GetAlpha() return self.alpha or 1 end
function Obj:HasFocus() return false end
function Obj:SetFontString(fs) self.label = fs end
function Obj:SetSize(w, h) self.w, self.h = w, h end
function Obj:SetWidth(w) self.w = w end
function Obj:SetHeight(h) self.h = h end
function Obj:GetWidth() return self.w or 0 end
function Obj:GetHeight() return self.h or 0 end
function Obj:GetLeft() return 100 end
function Obj:GetTop() return 600 end
function Obj:GetBottom() return 600 - (self.h or 0) end
function Obj:GetFrameLevel() return 1 end
function Obj:GetStringWidth() return #self:GetText() * 6 end
Obj.GetUnboundedStringWidth = Obj.GetStringWidth
-- Secure buttons, and what can't be done to them in a fight.
local function locked(self) if self.secure and InCombatLockdown() then error("a secure button changed in a fight", 3) end end
function Obj:SetAttribute(k, v) locked(self); self.attributes = self.attributes or {}; self.attributes[k] = v end
function Obj:SetPoint() locked(self) end
function Obj:ClearAllPoints() locked(self) end
function Obj:GetStringHeight() return self:GetText() == "" and 0 or 12 end
function Obj:GetNumLines() return self:GetText() == "" and 0 or 1 end
function Obj:SetText(t)
    rawset(self, "_text", tostring(t or ""))
    local label = rawget(self, "label")
    if label and label ~= self then label:SetText(t) end
end
function Obj:GetText() return rawget(self, "_text") or "" end
function Obj:CreateFontString() return newObj("FontString") end
function Obj:CreateTexture() return newObj("Texture") end
local pictures = {} -- every picture a texture was given
function Obj:SetTexture(t) if type(t) == "string" then pictures[t] = true end end
function Obj:SetAtlas(a) self.atlas = a; return true end
function Obj:AddLine(t) table.insert(self.lines, t or "") end
function Obj:AddDoubleLine(a, b) table.insert(self.lines, (a or "") .. " | " .. (b or "")) end
function Obj:SetOwner() self.lines = {} end
frames_by_event = {}
FRAMES = {}

function CreateFrame(kind, name, parent, template)
    local f = newObj(kind)
    f.shown = kind ~= "Frame" or name == nil
    f.parent, f.name = parent, name
    f.secure = template and template:find("Secure") and true
    if name then _G[name] = f end
    FRAMES[#FRAMES + 1] = f
    return f
end
UIParent = newObj("Frame")
GameTooltip = newObj("GameTooltip"); GameTooltip.lines = {}
UISpecialFrames = {}
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
function CreateFont() return newObj("Font") end
function hooksecurefunc() end
function RegisterStateDriver() end
function IsModifierKeyDown() return false end
function UnitExists() return targetNow or false end
UNITS = {} -- the mobs and things near you: unit -> { guid, dead }
function UnitCanAttack(_, unit) return UNITS[unit] ~= nil and not UNITS[unit].friend end
function UnitIsDead(unit) return UNITS[unit] and UNITS[unit].dead or false end
PORTRAITS = 0
function SetPortraitTexture(_, unit) assert(UNITS[unit]); PORTRAITS = PORTRAITS + 1 end
tinsert, sort, format, floor = table.insert, table.sort, string.format, math.floor
strlower, strupper, strsub, strmatch, gsub, gmatch = string.lower, string.upper, string.sub, string.match, string.gsub, string.gmatch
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
function print(...) table.insert(log, table.concat({ ... }, " ")) end

-- A level 20 Human Warrior in Elwynn Forest who has done a few early quests.
function UnitFactionGroup() return "Alliance" end
function UnitRace() return "Human", "Human", 1 end
function UnitClass() return "Warrior", "WARRIOR", 1 end
LEVEL = 20
function UnitLevel() return LEVEL end
DONE = { 783, 7, 15, 21, 18, 33, 3903, 6 }
-- The quest log as WoW Forever has it: only C_QuestLog. GetQuestLogTitle, GetNumQuestLogEntries,
-- GetQuestLogLeaderBoard, GetItemInfo and GetItemCount are not there, and calling one is an error.
-- Quests under a collapsed header are not listed (COLLAPSED), but IsOnQuest still knows them.
LOG = { 5545 }
READY, FLAGGED, FAILED, OBJECTIVES, COLLAPSED, TAGGED = {}, {}, {}, {}, false, {}
local function on(q) for _, id in ipairs(LOG) do if id == q then return true end end return false end
C_QuestLog = {
    GetAllCompletedQuestIDs = function() return DONE end,
    GetNumQuestLogEntries = function() return COLLAPSED and 1 or #LOG + 1 end,
    GetInfo = function(i)
        if i == 1 then return { isHeader = true, title = "Zone" } end
        return { isHeader = false, title = "q", questID = LOG[i - 1] }
    end,
    GetLogIndexForQuestID = function(q) if COLLAPSED then return nil end for i, id in ipairs(LOG) do if id == q then return i + 1 end end end,
    IsOnQuest = on,
    IsComplete = function(q) return READY[q] or false end,
    IsFailed = function(q) return FAILED[q] or false end,
    GetQuestTagInfo = function(q) return TAGGED[q] and { tagID = TAGGED[q], tagName = "Tag" } or nil end,
    IsQuestFlaggedCompleted = function(q) return FLAGGED[q] or false end,
    GetQuestObjectives = function(q) return OBJECTIVES[q] or { { text = "Something: 0/1", numFulfilled = 0, numRequired = 1, finished = false } } end,
    GetMaxNumQuestsCanAccept = function() return 40 end,
    GetQuestsOnMap = function(map) return PINS[map] end, -- { { questID, x, y } }, 0 to 1
}
PINS = {}
CVARS = { nameplateShowEnemies = "1", nameplateShowAll = "0", nameplateMaxDistance = "20", rotateMinimap = "0" }
C_CVar = { GetCVar = function(name) return CVARS[name] end, SetCVar = function(name, value)
    assert(CVARS[name] and type(value) == "string")
    if name:find("^nameplate") then assert(not InCombatLockdown(), "nameplates set in a fight") end
    if name ~= "nameplateMaxDistance" or tonumber(value) <= 60 then CVARS[name] = value end -- the game's own limit
end }
local ITEM_REACH = { [8149] = 5, [17626] = 10, [10645] = 20, [13289] = 25, [835] = 30, [18904] = 35, [18640] = 40 }
local function item(id) return ITEMS[tonumber(tostring(id):match("%d+"))] end -- { slot, level, price, class, subclass, stats }
C_Item = { RequestLoadItemDataByID = function(id) LOOKUPS = (LOOKUPS or 0) + 1 end,
    GetItemInfoInstant = function(id) local i = item(id); if i then return id, "", "", i[1], 1, i[4] or 4, i[5] or 0 end end,
    GetDetailedItemLevelInfo = function(id) local i = item(id); return i and i[2] end,
    GetItemStats = function(id) return item(id)[6] end, IsItemInRange = function(id, unit)
    assert(UnitCanAttack("player", unit), "asked for the range to something you can't attack")
    if ITEM_REACH[id] and UNITS[unit].yards then return UNITS[unit].yards <= ITEM_REACH[id] end
end, GetItemInfo = function(id) local i = item(id); if i then return "item", "", 2, i[2], 1, "", "", 1, i[1], 1, i[3] end end, GetItemCount = function(id) return BAGS[id] or 0 end }
BAGS = {}
function UnitName() return "Test" end
function GetRealmName() return "R" end
NOW, TALKING, OFFERED, REP, POINTS, SPELLS = 100, nil, {}, {}, 0, {}
function GetTime() return NOW end
function UnitClassification() return CLASSIFICATION or "normal" end
function UnitGUID(u) return UNITS[u] and UNITS[u].guid or u == "player" and "Player-1" or (u == "npc" or u == "target") and TALKING and "Creature-0-1-2-3-" .. TALKING .. "-0000ABCD" or nil end
-- What the addon does by itself while you talk to someone goes in DID. ACTIVE: the quests to hand in here; OPTIONS: what there is
-- to say; PAGE: the quest's page; REWARDS, ITEMS and WORN: { item id, how many, whether you can use it }, what an item is, and what you wear.
DID, ACTIVE, OPTIONS, PAGE, REWARDS, ITEMS, WORN = {}, {}, {}, {}, {}, {}, {}
local function does(what) return function(a) DID[#DID + 1] = what .. (a and " " .. a or "") end end
C_GossipInfo = { GetAvailableQuests = function() local t = {} for _, q in ipairs(OFFERED) do t[#t + 1] = { questID = q } end return t end,
    GetActiveQuests = function() local t = {} for _, q in ipairs(ACTIVE) do t[#t + 1] = { questID = q, isComplete = READY[q] or false } end return t end,
    GetOptions = function() return OPTIONS end,
    SelectOption = does("say"), SelectActiveQuest = does("open"), SelectAvailableQuest = does("open") }
function GetNumActiveQuests() return #ACTIVE end
function GetActiveTitle(i) return "q", READY[ACTIVE[i]] or false end
function GetActiveQuestID(i) return ACTIVE[i] end
SelectActiveQuest, SelectAvailableQuest = does("open active"), does("open available")
AcceptQuest, AcknowledgeAutoAcceptQuest, CompleteQuest, GetQuestReward = does("accept"), does("accept"), does("complete"), does("reward")
function QuestFlagsPVP() return PAGE.pvp end
function QuestGetAutoAccept() return false end
function UnitIsPlayer(u) return u == "questnpc" and PAGE.shared or false end
function GetQuestMoneyToGet() return PAGE.money or 0 end
function IsQuestCompletable() return true end
function GetNumQuestChoices() return #REWARDS end
function GetQuestItemInfo(_, i) local r = REWARDS[i]; return "item", 1, r[2] or 1, 2, r[3] ~= false, r[1] end
function GetQuestItemLink(_, i) return "item:" .. REWARDS[i][1] end
function GetInventoryItemID(_, slot) return WORN[slot] end
function GetInventoryItemLink(_, slot) return WORN[slot] and "item:" .. WORN[slot] end
function IsShiftKeyDown() return SHIFT or false end
function UnitIsDeadOrGhost() return false end
function IsInInstance() return INSIDE or false end
function IsMounted() return false end
function GetMoney() return 1000 end
function GetNumAvailableQuests() return #OFFERED end
function GetAvailableQuestInfo(i) return false, 1, false, false, OFFERED[i] end
function GetQuestID() return OFFERED[1] end
C_Reputation = { GetFactionDataByID = function(id) return { name = "Faction" .. id, currentStanding = REP[id] or 0 } end }
C_MajorFactions = { GetCurrentRenownLevel = function() return POINTS end }
C_SpellBook = { IsSpellKnown = function(id) return SPELLS[id] or false end }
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
-- The pieces of map art uncovered so far: EXPLORED[map .. ":" .. index of the place].
EXPLORED = {}
C_MapExplorationInfo = {
    GetExploredMapTextures = function(map)
        local out, P = {}, TheQuestPod.ExploreFields
        for i, p in ipairs(TheQuestPod.Explore[map] or {}) do
            if EXPLORED[map .. ":" .. i] then out[#out + 1] = { fileDataIDs = p[P.files], offsetX = p[P.ox] or 0, offsetY = p[P.oy] or 0 } end
        end
        return out
    end,
    GetExploredAreaIDsAtPosition = function() return nil end,
}
function CreateFromMixins(...) local t = {} for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end
MapCanvasPinMixin = {}
local pins = {}
local mapObj = {
    GetMapID = function() return 1429 end,
    RemoveAllPinsByTemplate = function(_, template) if template == "TheQuestPodPinTemplate" then pins = {} end end,
    AcquirePin = function(self, template, ...)
        if template:find("Area") or template:find("StepPin") then return end -- tested on their own
        local pin = CreateFromMixins(template:find("Target") and TheQuestPodTargetPinMixin or TheQuestPodPinMixin)
        pin.CreateTexture = function() return newObj("Texture") end
        if not template:find("Target") then pin.Texture = newObj("Texture") end -- in its template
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
C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Title" and "The Quest Pod" or nil end }
function GetCurrentKeyBoardFocus() end
function issecretvalue() return false end
Enum = Enum or {}
Enum.BagIndex = {} -- The Pod's Lib/Containers.lua
unpack = unpack or table.unpack


-- Load in TOC order.
collectgarbage("collect")
local before = collectgarbage("count")
-- The Pod is an addon of its own: in a folder the-pod beside this one, or where THE_POD says.
local function loadAddon(folder, name)
    local space = {}
    for line in io.lines(folder .. "/" .. name .. ".toc") do
        local f = line:match("^([%w_\\]+%.lua)%s*$")
        if f then
            local chunk, why = loadfile(folder .. "/" .. f:gsub("\\", "/"))
            assert(chunk or f:find("RaresSeen"), why) -- that one is only in a copy built with RareScanner's data
            if chunk then chunk(name, space) end
        end
    end
    return space
end
loadAddon(os.getenv("THE_POD") or "../the-pod", "ThePod")
local ns = loadAddon(".", "TheQuestPod")
ns.UI.Anim.Fade = function(f, to, _, done) f:SetAlpha(to); if done then done(f) end end -- at once: no frames pass here
ns.UI.Anim.Tween = function(f, _, _, step, _, done) step(f, 1); if done then done(f) end end
collectgarbage("collect")
local dataKB = collectgarbage("count") - before

-- A stop's lines as the guide window shows them, checked: each has an icon we drew and its text.
local GUIDE_ICONS = {}
for name in ("talk accept turnin kill loot use fly rare destroy close buy"):gmatch("%a+") do
    assert(ns.UI.Widget.HasIcon(name), "no drawing for " .. name)
    GUIDE_ICONS[name] = true
end
GUIDE_ICONS.explore, GUIDE_ICONS.place = true, true -- a flag (Guide.lua)
function stopText(stop, current)
    local out = {}
    for _, l in ipairs(ns.StopLines(ns, stop, current)) do
        if l.heading then
            out[#out + 1] = "  " .. l.heading
        elseif l.skip then
            assert(current and l.text:find("^Skip %l+ quest") and ns:GroupKind(l.skip), "a skip button where there should be none")
            out[#out + 1] = "[" .. l.text .. "]"
        else
            assert(GUIDE_ICONS[l.icon] and l.text and l.text ~= "" and l.x, "a line without an icon, text or step")
            local have, need = l.text:match(" (%d+)/(%d+)$")
            assert(not (l.done and have) or have == need, "a finished line without its whole count: " .. l.text)
            out[#out + 1] = (l.done and "[x] " or "[ ] ") .. l.icon .. ": " .. l.text .. (l.count and "  " .. l.count or "") .. (l.note and "  -- " .. l.note or "")
        end
    end
    return table.concat(out, "\n")
end

local function fire(event, ...)
    for _, f in ipairs(frames_by_event[event] or {}) do f.scripts.OnEvent(f, event, ...) end
end
fire("ADDON_LOADED", "ThePod")
fire("ADDON_LOADED", "TheQuestPod")
fire("PLAYER_LOGIN")
-- KNOW(maps): every flight path is known, or those of these maps, and every flight map was seen. FLIGHTS=new starts with none.
ERR_NEWTAXIPATH = "New flight path discovered!"
function KNOW(maps)
    local w = { known = {}, read = {} }
    for _, m in ipairs(ns:FlightMasters()) do w.known[m.key], w.read[m.cont] = not maps or maps[m.map] or nil, true end
    ns.db.flights = { [UnitGUID("player")] = w }
    ns:ForgetRoutes()
end
if os.getenv("FLIGHTS") ~= "new" then KNOW() end
runTimers()

local QCG = ns
QCG.db.options.complete.places, QCG.db.options.complete.rares = false, false -- the quests first; the last test turns them on
local counts = {}
for qid in pairs(QCG.Quests) do local s = QCG:Status(qid); counts[s] = (counts[s] or 0) + 1 end
local parts = {}
for k, v in pairs(counts) do parts[#parts + 1] = k .. "=" .. v end
table.sort(parts)
io.write("statuses: ", table.concat(parts, " "), "\n")

assert(SLASH_THEQUESTPOD1 == "/quest" and SLASH_THEQUESTPOD2 == "/qcg", "/qcg, from its first name, has to go on working")
-- The list on "where I am".
SlashCmdList.THEQUESTPOD("quests")
runTimers()
local list = _G.ThePodOptions
assert(list and list.shown and list.title:GetText() == "Quests", "list did not open")
QCG:RefreshList()
local function showView(n)
    for i = 1, math.min(n, #QCG.listView) do
        local e = QCG.listView[i]
        io.write("  ", e.header and e.title .. "  " .. e.note or (QCG:Status(e.qid) .. " [" .. (QCG:Get(e.qid, "level") or "?") .. "] " .. QCG:Name(e.qid)), "\n")
    end
    io.write("  (", #QCG.listView, " rows)\n")
end
io.write("--- list, where I am (Elwynn) ---\n"); showView(12)
-- Tooltip for a quest with rewards and a chain.
local Tip = QCG.UI.Widget.Tip
local function tooltip() return table.concat(Tip.lines, "\n") end
for _, qid in ipairs({ 6, 54 }) do
    Tip:Start(UIParent); QCG:QuestTooltip(Tip, qid); Tip:Show()
    assert(Tip.lines[1] == QCG:Name(qid) and Tip.lines[#Tip.lines]:find("^Click"), "a tooltip without the quest's name on top, or without what a click does")
    io.write("\n--- tooltip for quest ", qid, " ---\n", tooltip(), "\n")
end

-- All zones view and the filters menu.
QCG.db.listZone = "all"; QCG:RefreshList()
io.write("--- list, all zones ---\n"); showView(5)
QCG.db.listZone = "auto"; QCG:RefreshList()
QCG:ToggleList(); QCG:ToggleList()
assert(list.shown, "the list doesn't open again")
do -- the zone picker and the filters
    local function press(match)
        for _, f in ipairs(FRAMES) do if match(f) and f.scripts.OnClick then f.scripts.OnClick(f, "LeftButton"); return f end end
        error("nothing to press")
    end
    press(function(f) return f.chevron and f.menu end)
    -- the kinds of zones, and beside them the zones of the one the mouse is on
    for _, f in ipairs(FRAMES) do if f.info and f.info.text == "Kalimdor" then f.scripts.OnEnter(f) end end
    local zone = press(function(f) return f.shown and f.column == 2 and f.info end).info
    assert(QCG.db.listZone == zone.key and QCG:GetGroups()[zone.key].section == "Kalimdor" and #QCG.listView > 0, "picking a zone did nothing")
    io.write("--- list, ", zone.text, " ---\n"); showView(4)
    press(function(f) return f.tooltip == "What to show" end)
    local before = QCG.db.listDone
    press(function(f) return f.info and f.info.text == "Completed" end)
    assert(QCG.db.listDone ~= before, "a filter doesn't switch")
    press(function(f) return f.info and f.info.text == "Completed" end)
    QCG.db.listZone = "auto"; runTimers(); QCG:RefreshList()
    press(function(f) return f.shown and f.entry and f.entry.qid and f.level end)
    assert(QCG:GetTarget() and QCG:GetTarget().source == "manual", "a click on a quest sets no waypoint")
    QCG:ClearTarget()
end

-- Map pins on Elwynn Forest.
WorldMapFrame.provider:RefreshAllData()
io.write("Elwynn pins: ", #pins, "\n")
if pins[1] then
    pins[1]:OnMouseEnter()
    io.write("--- first pin tooltip ---\n", tooltip(), "\n")
    pins[1]:OnMouseClickAction("LeftButton")
end


-- The auction house comes first in every guide that has something to buy. It has a test of its own below;
-- until then you have been there.
local rounds = QCG.THINK_ROUNDS -- the same for looking for a better route meanwhile
QCG.THINK_ROUNDS = false
local beenToAuction = QCG.BeenToAuction
QCG.BeenToAuction = function() return true end

-- The guide for a few zones: the step you're on is marked, and every action planned is on show once.
for _, key in ipairs({ "m1436", "m1429", "m1433", "z717" }) do
    QCG.db.guideZone = key
    QCG:ToggleGuide()
    io.write("--- guide ", key, ": ", #QCG:GuideSteps(), " actions planned ---\n")
    local now, on = 0, {}
    for _, r in ipairs(QCG.guideRows) do
        local x = r.line and not r.line.giver and r.line.x
        if x and x.kind then on[x.kind .. x.qid .. (x.target and x.target.label or "")] = true end
        if r.active and r.section.current then now = now + 1 end
        if r.line then io.write("  ", r.line.heading or r.line.text, "\n") end
    end
    assert((now > 0) == (QCG:CurrentStop() ~= nil), "the window doesn't mark the current step")
    for _, x in ipairs(QCG:GuideSteps()) do
        assert(on[x.kind .. x.qid .. (x.target and x.target.label or "")], "a planned action isn't in the window")
    end
    QCG:ToggleGuide()
end

OBJECTIVES[5545] = { { text = "4/8 Bundle of Wood", numFulfilled = 4, numRequired = 8, finished = false },
    { text = "1/1 Thing", numFulfilled = 1, numRequired = 1, finished = true } }
QCG.db.guideZone = "m1429"
QCG:ToggleGuide()
io.write("--- current stop ---\n", stopText(QCG:CurrentStop(), true), "\n")
QCG:ToggleGuide()
QCG:UpdateGuideTarget()
local t = QCG:GetTarget()
io.write("compass target: ", t and (t.title .. " / " .. t.sub .. string.format(" at %d %.1f,%.1f", t.map, t.x, t.y)) or "none", "\n")
QCG:UpdateCompass()

-- Prep list for Westfall and the Barrens-type hand-ins.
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

-- Counts come from the game.
table.insert(LOG, 7)
DONE[2], DONE[4], READY[7] = 0, 0, nil
OBJECTIVES[7] = { { text = "2/10 Kobold Vermin slain", numFulfilled = 2, numRequired = 10, finished = false } }
QCG:Resync(); fire("QUEST_LOG_UPDATE"); runTimers()
local shown = stopText({ steps = { { kind = "do", qid = 7, target = QCG:ObjectiveTargets(7)[1], spot = {} } } }, true)
io.write(shown, "\n")
assert(shown:find("Kobold Vermin|r 2/10", 1, true), "objective count not shown as the game's")
READY[7] = true -- ready to hand in, with a count that never moved
shown = stopText({ steps = { { kind = "do", qid = 7, target = QCG:ObjectiveTargets(7)[1], spot = {} } } }, true)
assert(shown:find("Kobold Vermin|r 10/10", 1, true), "a finished objective without its whole count")
DONE[2], READY[7] = 7, nil
table.remove(LOG)
QCG:Resync(); runTimers()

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
LOG, READY, FLAGGED, COLLAPSED = { 3914 }, {}, {}, true
local function take(q) table.insert(LOG, q) end
local function drop(q) for i, id in ipairs(LOG) do if id == q then table.remove(LOG, i) break end end end
if not TheQuestPodGuide:IsShown() then QCG:ToggleGuide() end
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
    if x.kind == "accept" then take(x.qid); fire("QUEST_ACCEPTED", x.qid)
    elseif x.fetch then BAGS[x.target.item] = x.target.count; fire("BAG_UPDATE_DELAYED")
    elseif x.kind == "do" then READY[x.qid] = true; fire("QUEST_LOG_UPDATE")
    else drop(x.qid); FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid); fire("QUEST_LOG_UPDATE") end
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
KNOW(known); fire("TAXI_NODE_STATUS_CHANGED"); runTimers()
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

local t0, steps, rides, learned = os.clock(), 0, 0, 0
LOG, READY, FLAGGED = { 3914 }, {}, {}
QCG:Resync()
fire("QUEST_LOG_UPDATE"); runTimers()
QCG:GuidePlan("m1449", true); QCG:RefreshGuide(); QCG:UpdateGuideTarget()
while steps < 600 do
    local x, stop = QCG:CurrentStep()
    if not stop then break end
    if x then
        for _ = 1, 9 do
            for _, fn in ipairs(tickers) do fn() end
            local legs = QCG:TravelNow()
            if #legs == 0 or legs[1].how == "Walk" then break end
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
    if x.errand == "flight" then fire("UI_INFO_MESSAGE", 1, ERR_NEWTAXIPATH); learned = learned + 1
    elseif x.kind == "accept" then take(x.qid); fire("QUEST_ACCEPTED", x.qid)
    elseif x.fetch then BAGS[x.target.item] = x.target.count; fire("BAG_UPDATE_DELAYED")
    elseif x.kind == "do" then READY[x.qid] = true; fire("QUEST_LOG_UPDATE")
    else drop(x.qid); FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid); fire("QUEST_LOG_UPDATE") end
    runTimers()
    steps = steps + 1
end
assert(learned > 0, "came past no flight master to learn from")
io.write(("travelled: %d steps, %d rides, left %d, %.2fs\n"):format(steps, rides, #QCG:GuideSteps(), os.clock() - t0))
assert(rides > 0 and #QCG:GuideSteps() == 0)
KNOW()

-- Every place is in a zone, also those only a continent's map shows, and where it really is.
do
    local left, moved = 0, 0
    for _, list in ipairs({ { QCG.Npcs, 3 }, { QCG.Objects, 2 } }) do
        for _, rec in pairs(list[1]) do
            for area, points in pairs(rec[list[2]] or {}) do
                if QCG.WideAreas[area] then left = left + 1 end
                for i = 1, #points - 1, 2 do
                    local x, y = points[i], points[i + 1]
                    if QCG.AreaToMap[area] and (x < 0 or x > 100 or y < 0 or y > 100) then
                        moved = moved + 1
                        assert(QCG:WorldPos(QCG.AreaToMap[area], x, y), "a place off a map's edge has no position")
                    end
                end
            end
        end
    end
    local map, x, y = QCG:EnderOf(84137) -- handed in on an island south of Tanaris
    local _, north, west = QCG:WorldPos(map, x, y)
    assert(left == 0 and moved > 0 and math.abs(north + 11628) < 5 and math.abs(west + 4663) < 5, "a place only the world map shows is lost")
    -- No zone's people went missing: of those who start or end a quest, only a few have no known place.
    local known, unknown = 0, 0
    for qid, q in pairs(QCG.Quests) do
        if q[QCG.QuestFields.en_npc] and QCG:Status(qid) ~= "unavailable" then
            local m, _, _, area = QCG:EnderOf(qid)
            if m or area then known = known + 1 else unknown = unknown + 1 end
        end
    end
    io.write("hand-ins with a place: ", known, ", without: ", unknown, "\n")
    assert(unknown < 80, "hand-ins without a place: " .. unknown)
end

-- Wherever you are, a step in another zone comes with the trip there: from every map, with the flight
-- points known and with none, after a login and after Re-plan. In its own zone there is no walk.
LOG, READY, FLAGGED = {}, {}, {}
QCG:Resync(); runTimers()
local wasKnown, wasZone, trodden = known, QCG.db.guideZone, 0
for _, flights in ipairs({ wasKnown, {} }) do
    known = flights
    for _, zone in ipairs(flights == wasKnown and { 1449, 1436, 1433, 1452 } or { 1433 }) do
        QCG:OpenGuide("m" .. zone)
        for _, spot in ipairs({ { 1449, 45, 8 }, { 1446, 50, 50 }, { 1439, 40, 40 }, { 1429, 42, 65 }, { 1432, 50, 50 }, { 1455, 50, 50 }, { 1434, 40, 10 } }) do
            here = spot
            fire("PLAYER_ENTERING_WORLD"); runTimers()
            for _, fn in ipairs(tickers) do fn() end
            for pass = 1, 2 do
                local step, legs = QCG:CurrentStep(), QCG:TravelNow()
                if step then
                    local last = legs[#legs]
                    local where = last and last.to.map or here[1]
                    local a, b = at(where, last and last.to.x or here[2], last and last.to.y or here[3]), step.spot
                    assert(where == b.map or (QCG:Yards(a.cont, a.north, a.west, b.cont, b.north, b.west) or 1e9) < 300,
                        "no trip from " .. here[1] .. " to the step in " .. b.map)
                    if last and last.how == "Walk" then
                        trodden = trodden + 1
                        assert(here[1] ~= b.map or #legs > 1, "a walk to the zone you're in")
                    end
                    local s
                    for _, r in ipairs(QCG.guideRows) do if r.section.current then s = r.section break end end
                    assert(#legs == 0 or s and s.title and s.title:find("^Travel to ") and s.lines[1].active, "the trip isn't the step shown")
                    for _, fn in ipairs(#legs > 0 and legs[1].how == "Walk" and tickers or {}) do fn() end
                    local t = QCG:GetTarget()
                    assert(t and (#legs == 0 or legs[1].from or t.map == b.map and t.x == b.x), "on foot the arrow is not at the step")
                end
                if pass == 1 then QCG:GuidePlan("m" .. zone, true); QCG:RefreshGuide(); QCG:UpdateGuideTarget() end
            end
        end
    end
end
QCG:OpenGuide(wasZone)
known = wasKnown
assert(trodden > 0, "no trip on foot came up")
io.write("in the wrong zone: ", trodden, " trips on foot\n")
LOG = { 3914 }

-- With every quest event missed, the two-second check still notices.
LOG, READY, FLAGGED = { 3914 }, {}, {}
QCG:Resync(); runTimers()
QCG:GuidePlan("m1449", true); QCG:RefreshGuide()
local x
for _, y in ipairs(QCG:CurrentStop().steps) do if y.kind == "accept" then x = y; break end end
if x then
    take(x.qid)
    for _, fn in ipairs(tickers) do fn() end
    runTimers()
    assert(QCG:StepDone(x), "a quest taken without an event was not noticed")
end
io.write("missed event caught: ", tostring(x ~= nil), "\n")

-- Prep items in the bags.
local bought = QCG:PrepItems(QCG:GuideSteps())[1]
if bought then
    BAGS[bought.prep] = 100
    for _, p in ipairs(QCG:PrepItems(QCG:GuideSteps())) do assert(p.prep ~= bought.prep, "a prep item in the bags is still listed") end
    io.write("prep item in bags hidden\n")
end
SlashCmdList.THEQUESTPOD("status")
io.write(table.concat(log, "\n", math.max(1, #log - 4)), "\n")

-- What the guide takes as collected comes only from the game. Every quest with an item to collect:
-- not while the game has no details, not at 0/N, yes when finished, and not once it's lost again.
local tried, wrong = 0, {}
local realObjectives = C_QuestLog.GetQuestObjectives
HaveQuestData = function() return DATA end
FLAGGED, DONE, BAGS = {}, {}, {}
QCG:Resync(); runTimers()
TheQuestPodGuide:Hide()
for qid in pairs(QCG.Quests) do
    local targets = QCG:ObjectiveTargets(qid)
    local t = targets[1]
    if t and t.item then
        tried = tried + 1
        LOG, READY = { qid }, {}
        fire("QUEST_LOG_UPDATE"); runTimers()
        local x = { kind = "do", qid = qid, target = t }
        local function objectives(v) C_QuestLog.GetQuestObjectives = function() return v end end
        local line = { text = "0/1 " .. t.name, numFulfilled = 0, numRequired = 1, finished = false }
        local function expect(want, what) if QCG:StepDone(x) ~= want then wrong[#wrong + 1] = qid .. " " .. what end end
        DATA = false; objectives(nil); expect(false, "no details (nil)"); objectives({}); expect(false, "no details (empty)")
        DATA = true; expect(false, "not listed, not in bags")
        objectives({ line }); expect(false, "0/1")
        line.finished = true; expect(true, "finished")
        line.finished = false; expect(false, "lost again")
    end
end
-- Every quest's lines can be drawn: taken, done and handed in.
local lineCount = 0
for qid in pairs(QCG.Quests) do
    local steps = { { kind = "accept", qid = qid, spot = {} } }
    for _, t in ipairs(QCG:ObjectiveTargets(qid)) do steps[#steps + 1] = { kind = "do", qid = qid, target = t, spot = t.spots[1] or {} } end
    steps[#steps + 1] = { kind = "do", qid = qid, spot = {} }
    steps[#steps + 1] = { kind = "turnin", qid = qid, spot = { label = (select(5, QCG:EnderOf(qid))) } }
    LOG = qid % 2 == 0 and { qid } or {}
    QCG:Resync()
    for _, current in ipairs({ true, false }) do
        local _, n = stopText({ steps = steps }, current):gsub("\n", "")
        lineCount = lineCount + n + 1
    end
end
io.write("lines drawn for every quest: ", lineCount, "\n")

-- Clean-up: a quest item shows once its quests are done and it's still in the bags, and never while
-- another quest needs it. Items that aren't true quest items never do.
LOG, READY, FLAGGED, DONE, BAGS = {}, {}, {}, {}, {}
local users = {}
for qid, q in pairs(QCG.Quests) do
    for _, id in ipairs(q[QCG.QuestFields.qitems] or {}) do users[id] = users[id] or {}; table.insert(users[id], qid); BAGS[id] = 1 end
end
QCG:Resync(); runTimers()
assert(#QCG:LeftoverItems() == 0, "an item was called finished with before any quest was done")
for qid in pairs(QCG.Quests) do DONE[#DONE + 1] = qid end
QCG:Resync(); runTimers()
local left = QCG:LeftoverItems()
for _, e in ipairs(left) do
    assert(QCG:IsQuestItem(e.destroy))
    for _, qid in ipairs(users[e.destroy]) do assert(not QCG:IsRepeatable(qid)) end
end
assert(#left > 2000)
DONE = { users[left[1].destroy][1] }
QCG:Resync(); runTimers()
local shared = 0
for _, list in pairs(users) do if #list > 1 then shared = shared + 1 end end
for _, e in ipairs(QCG:LeftoverItems()) do
    for _, qid in ipairs(users[e.destroy]) do local s = QCG:Status(qid); assert(s == "done" or s == "other" or s == "missed" or s == "unavailable") end
end
-- Clicking a clean-up line destroys one stack of that item and nothing else, and only when it may.
local slots, cursor = {}, nil
GetCursorInfo = function() if cursor then return "item", slots[cursor].itemID end end
ClearCursor = function() cursor = nil end
DeleteCursorItem = function() if not REFUSE then slots[cursor] = nil; cursor = nil end end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 1 and 10 or 0 end,
    GetContainerItemInfo = function(_, slot) return slots[slot] end,
    PickupContainerItem = function(_, slot) cursor = (SWAP and slots[SWAP] and SWAP) or slot end,
}
local usedUp, needed = QCG:LeftoverItems()[1].destroy, nil
for id in pairs(users) do if id ~= usedUp and QCG:IsQuestItem(id) then needed = id; break end end
BAGS = {}
local function fill()
    slots = { [2] = { itemID = needed }, [4] = { itemID = usedUp }, [5] = { itemID = 6948 }, [7] = { itemID = usedUp } }
    BAGS[usedUp], BAGS[needed] = 2, 1
end
fill()
QCG:Resync(); runTimers()
combat = true; assert(not QCG:DestroyLeftover(usedUp)); combat = false
cursor = 5; assert(not QCG:DestroyLeftover(usedUp)); cursor = nil
REFUSE = true; assert(not QCG:DestroyLeftover(usedUp) and not cursor); REFUSE = nil
SWAP = 5; assert(not QCG:DestroyLeftover(usedUp) and not cursor and slots[5]); SWAP = nil
assert(not QCG:DestroyLeftover(needed), "destroyed an item a quest needs")
assert(slots[2] and slots[4] and slots[5] and slots[7])
-- Through the window: click the line.
QCG.db.guideZone = "m1429"
TheQuestPodGuide:Show(); QCG:RefreshGuide()
local clicked, wheel
for _, f in ipairs(FRAMES) do wheel = wheel or f.parent == TheQuestPodGuide and f.scripts.OnMouseWheel end
for turn = 0, 20 do -- it can be below what fits in the window
    if turn > 0 then wheel(nil, -1) end
    for _, f in ipairs(FRAMES) do
        local line = f.shown and f.entry and f.entry.line
        if line and line.destroy == usedUp then f.scripts.OnEnter(f); f.scripts.OnClick(f); clicked = true; break end
    end
    if clicked then break end
end
assert(clicked, "no clean-up line in the window")
assert(not slots[4] and slots[2] and slots[5] and slots[7], "one click must destroy exactly one stack")
assert(QCG:DestroyLeftover(usedUp) and not slots[7])
TheQuestPodGuide:Hide()
-- Every other line on show answers to the pointer too, in a few zones.
local hovered, pointed = 0, 0
for _, key in ipairs({ "m1429", "m1436", "m1433", "m1440", "m1449" }) do
    QCG.db.guideZone = key
    local step = QCG:CurrentStep()
    here = { step.spot.map, step.spot.x, step.spot.y } -- there already: no trip to show
    TheQuestPodGuide:Show(); QCG:RefreshGuide()
    for _, f in ipairs(FRAMES) do
        local line = f.shown and f.entry and f.entry.line
        if line and not line.heading and not line.destroy and not line.open then
            hovered = hovered + 1
            Tip.lines = {}
            f.scripts.OnEnter(f)
            assert(#Tip.lines > 0, "a line has no tooltip: " .. tostring(line.text) .. " " .. tostring(line.x and line.x.qid) .. " " .. key)
            f.scripts.OnClick(f, "RightButton")
            local sp = line.x and line.x.spot
            if sp and sp.map and not line.choice then local at = QCG:GetTarget(); assert(at.map == sp.map and at.x == sp.x, "a click didn't move the arrow"); pointed = pointed + 1 end
        end
    end
end
assert(hovered > 5 and pointed > 0)
io.write("lines hovered and clicked: ", hovered, ", arrow moved by ", pointed, "\n")
TheQuestPodGuide:Hide()
io.write("clean-up click: ", log[#log], "\n")
io.write("clean-up: ", #left, " items once everything is done, ", shared, " shared by several quests\n")
BAGS, DONE = {}, {}

-- The bar of buttons, and the arrow in the top of the window.
local function onBar(want)
    for _, b in ipairs(QCG.ButtonFrames) do
        if b.shown and b.entry and b.entry.item == want then return b end
    end
end
LOG, READY, FLAGGED, FAILED = { 7 }, {}, {}, {}
QCG:Resync(); runTimers()
local withItem -- a quest with an item to use
for qid in pairs(QCG.Quests) do
    local items = QCG:Get(qid, "qitems")
    local target = QCG:ObjectiveTargets(qid)[1]
    if items and target and target.verb == "kill" and (not withItem or qid < withItem) then withItem = qid end
end
local used = QCG:Get(withItem, "qitems")[1]
C_Item.GetItemSpell = function(id) if id == used then return "Spell", 1 end end
C_Item.GetItemIconByID = function(id) return id end
LOG[2], BAGS[used] = withItem, 1
QCG:Resync(); runTimers()
local kill = { kind = "do", qid = withItem, target = QCG:ObjectiveTargets(withItem)[1] }
kill.spot = kill.target.spots[1] or {}
local bar = QCG:StopItems({ steps = { kill } })
assert(#bar == 1 and bar[1].item == used, "the item to use isn't on the bar")
BAGS[used] = nil
assert(#QCG:StopItems({ steps = { kill } }) == 0, "an item you don't have on the bar")
-- The lines name whom they target: the mobs of an objective, and the giver.
local lines = QCG:StopLines({ steps = { kill } }, true)
if lines[#lines].skip == withItem then table.remove(lines) end
assert(#lines == 1 and lines[1].names[1] == kill.target.name and lines[1].text:find("^Kill ") and lines[1].text:find(" %d+/%d+$"), "an objective's line doesn't target its mob")
for id, item in pairs(QCG.Items) do -- an item that starts a quest
    local qid
    for q in pairs(QCG.Quests) do if (QCG:Get(q, "st_item") or {})[1] == id and QCG:Status(q) == "available" then qid = q; break end end
    if qid then
        BAGS[id] = 1
        local list = QCG:StopItems({ steps = { { kind = "accept", qid = qid, spot = {}, starter = { item = id, spots = {}, ents = {} } } } })
        assert(#list == 1 and list[1].item == id, "the item that starts a quest isn't on the bar")
        BAGS[id] = nil
        break
    end
end
-- In a fight the bar keeps what it has; after it, it catches up.
QCG.db.guideZone = "m1429"
QCG:GuidePlan("m1429", true)
local step = QCG:CurrentStep()
while QCG:StarterOf(step.qid) ~= "npc" do -- one with somebody to target
    QCG:SkipQuest(step.qid, "m1429"); QCG:GuidePlan("m1429", true); step = QCG:CurrentStep()
end
here = { step.spot.map, step.spot.x, step.spot.y } -- there already: no trip to show
TheQuestPodGuide:Show(); runTimers()
local function covered(name)
    for _, b in ipairs(QCG.CoverFrames) do
        if b.shown and b.row and b.names[1] == name then return b end
    end
end
local function checkCovers()
    local n = 0
    for _, b in ipairs(QCG.CoverFrames) do
        if b.shown then
            n = n + 1
            local text = b.attributes.macrotext1
            assert(b.row.shown and b.row.entry.line.names == b.names and #text <= 255 and text:find("/targetexact [noexists][dead] " .. b.names[1], 1, true), "a button over the wrong line")
        end
    end
    return n
end
assert(checkCovers() > 0, "no line to click for the first step")
-- Near: targeted, and the arrow stays. Not near: a message, or for a later step the arrow goes there.
local now, later
for _, b in ipairs(QCG.CoverFrames) do
    if b.shown then
        if b.row.entry.section.current then now = now or b elseif b.row.entry.line.x and b.row.entry.line.x.kind then later = later or b end
    end
end
assert(now and later, "no lines to target from")
local said = 0
UIErrorsFrame = { AddMessage = function() said = said + 1 end }
local pointed = QCG:GetTarget()
targetNow = true
now.scripts.PostClick(now, "LeftButton", false); later.scripts.PostClick(later, "LeftButton", false)
assert(QCG:GetTarget() == pointed and said == 0, "targeting moved the waypoint")
targetNow = false
now.scripts.PostClick(now, "LeftButton", false)
assert(QCG:GetTarget() == pointed and said == 1)
later.scripts.PostClick(later, "LeftButton", false)
assert(QCG:GetTarget() ~= pointed and QCG:GetTarget().source == "manual", "the compass doesn't go to a later step")
Tip.lines = {}; now.scripts.OnEnter(now); assert(#Tip.lines > 0)
QCG:ClearTarget(); QCG:UpdateGuideTarget()
combat = true
fire("PLAYER_REGEN_DISABLED")
for _ = 1, 6 do
    local x = QCG:CurrentStep()
    if x.kind == "accept" then LOG[#LOG + 1] = x.qid elseif x.fetch then BAGS[x.target.item] = x.target.count elseif x.kind == "do" then READY[x.qid] = true
    else for i, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, i) break end end FLAGGED[x.qid] = true end
    fire("QUEST_LOG_UPDATE"); runTimers()
end
TheQuestPodGuide:Hide(); TheQuestPodGuide:Show()
TheQuestPodGuide:Hide()
combat = false
fire("PLAYER_REGEN_ENABLED")
for _, list in ipairs({ QCG.ButtonFrames, QCG.CoverFrames }) do
    for _, b in ipairs(list) do assert(not b.shown, "a button left behind by the closed guide") end
end
TheQuestPodGuide:Show(); runTimers()
assert(checkCovers() > 0, "the lines didn't catch up after the fight")
for _, e in ipairs(QCG:StopItems(QCG:CurrentStop())) do assert(onBar(e.item), "the bar didn't catch up after the fight") end
-- A choice in the window: every quest of it has a line, and a click picks one and plans the route with it.
-- What a quest would close is done first, so until then it isn't one to take.
do
    local zoneWas, clicked, keys, savedLog = QCG.db.guideZone, 0, {}, LOG
    LOG = {}; QCG:Resync(); runTimers()
    for k in pairs(QCG:GetGroups()) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, key in ipairs(keys) do
        if clicked >= 5 then break end
        QCG:OpenGuide(key); QCG:RefreshGuide()
        local options = {}
        for _, r in ipairs(QCG.guideRows) do if r.line and r.line.choice then options[#options + 1] = r end end
        local pick = options[#options]
        if pick then
            assert(not pick.line.names, "a click on a choice would target instead")
            QCG.GuideRowEnter({ entry = pick })
            QCG.GuideRowClick({ entry = pick }, "LeftButton"); runTimers()
            local there = not QCG:IsPicked(pick.line.choice)
            if there then assert(QCG:Status(pick.line.choice) ~= "available" and log[#log]:find("you can't do"), "a click on a choice didn't pick it") end
            for _, x in ipairs(QCG:GuideSteps()) do
                there = there or x.qid == pick.line.choice
                for _, other in ipairs(QCG:IsPicked(pick.line.choice) and QCG:RivalsOf(pick.line.choice) or {}) do assert(x.qid ~= other, "the other one is still in the guide") end
            end
            assert(there, "the picked quest isn't in the guide")
            if QCG:IsPicked(pick.line.choice) then clicked = clicked + 1 end
        end
    end
    assert(clicked == 5, "no choices in the window")
    local held = 0
    for qid in pairs(QCG.Quests) do
        if QCG:HeldBy(qid) and not QCG:IsInLog(qid) then held = held + 1; assert(QCG:Status(qid) ~= "available", "a quest that closes another is open: " .. qid) end
    end
    assert(held > 0)
    QCG.db.picks = nil
    LOG = savedLog; QCG:Resync(); runTimers()
    QCG:OpenGuide(zoneWas)
end
-- The compass on the way, the radar where the mobs are, and nothing without anywhere to go.
do
    local tick
    for _, f in ipairs(FRAMES) do
        if f.scripts.OnUpdate and debug.getinfo(f.scripts.OnUpdate, "S").source:find("Compass.lua") then tick = f end
    end
    local function look(seconds)
        for _ = 1, math.ceil((seconds or 0.5) / 0.25) do NOW = NOW + 0.3; tick.scripts.OnUpdate(tick, 0.3) end
        return (QCG.CompassForTest())
    end
    local wasWanted, area = QCG.WantedNear, QCG:ObjectiveTargets(7)[1]
    local spotNow, mob = area.spots[1], area.ents[1][2]
    QCG:CurrentStop(); runTimers() -- the guide is done looking for a better route
    QCG.WantedNear = function() return { ["n" .. mob] = true, o55 = true } end
    here = { spotNow.map, spotNow.x + 30, spotNow.y }
    QCG:SetTarget(spotNow.map, spotNow.x, spotNow.y, "Kill", "", "guide", area)
    UNITS.nameplate1 = { guid = "Creature-0-1-2-3-" .. mob .. "-0000AAAA" }
    fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(look() == "compass", "no compass on the way to the area")
    local _, rows, hud, compass, radar = QCG.CompassForTest()
    assert(CVARS.nameplateShowAll == "1" and CVARS.nameplateMaxDistance == "60", "nameplates aren't on, or not as far as they go")
    assert(hud.shown and compass.shown and not radar.shown and compass.label.text:GetText():find("^%d+ yd$") and #rows == 0)
    here = { spotNow.map, spotNow.x, spotNow.y }
    assert(look() == "radar" and radar.shown and not compass.shown, "no radar inside the area")
    assert(#rows == 1 and rows[1].label.text:GetText() == QCG:NpcName(mob) and rows[1].portrait.shown and PORTRAITS == 1, "the mob beside you isn't listed")
    UNITS.nameplate2 = { guid = "Creature-0-1-2-3-" .. mob .. "-0000BBBB" }
    UNITS.nameplate3 = { guid = "Creature-0-1-2-3-999999-0000CCCC" }
    UNITS.softinteract = { guid = "GameObject-0-1-2-3-55-0000DDDD" }
    fire("NAME_PLATE_UNIT_ADDED", "nameplate2"); fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    look()
    assert(#rows == 3 and rows[2].id == rows[1].id and rows[3].icon.shown and not rows[3].portrait.shown, "the second of a kind isn't listed, or a thing to use")
    -- A click on a mob targets it; a thing to use can't be targeted.
    local function clickable()
        local out = {}
        for _, b in ipairs(QCG.RadarFrames) do if b.shown then out[#out + 1] = b end end
        return out
    end
    assert(#clickable() == 2, "no button over each mob")
    for i, b in ipairs(clickable()) do
        assert(b.row == rows[i] and b.attributes.macrotext1:find("/target [@nameplate" .. i .. ",exists,nodead] nameplate" .. i, 1, true)
            and b.attributes.macrotext1:find("/targetexact [noexists][dead] " .. QCG:NpcName(mob), 1, true), "a button doesn't target its own mob")
    end
    -- It stays until it is dead or out of range, seen or not; what you only looked at too.
    UNITS.softinteract, UNITS.nameplate1.dead = nil, true
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate2"); UNITS.nameplate2 = nil
    look(6)
    assert(#rows == 1 and rows[1].strength == 1 and rows[1].guid:find("BBBB"), "gone while it is still in range, or the dead one stays")
    local x = here[2]
    here = { spotNow.map, x + 30, spotNow.y }
    look()
    assert(#rows == 0 and #clickable() == 0, "still listed once it is dead or out of range")
    here, UNITS.nameplate1.dead = { spotNow.map, x, spotNow.y }, nil
    look()
    assert(#rows == 1 and #clickable() == 1)
    -- In a fight it keeps its place, and goes when it dies; the button goes with it afterwards.
    CVARS.nameplateShowAll, CVARS.nameplateMaxDistance = "0", "20"; look(2)
    assert(CVARS.nameplateShowAll == "1" and CVARS.nameplateMaxDistance == "60", "nameplates turned off stay off")
    combat = true; fire("PLAYER_REGEN_DISABLED")
    targetNow = true; clickable()[1].scripts.PostClick(clickable()[1], "LeftButton", false); look()
    assert(#rows == 1 and not rows[1].leaving, "gone when it was targeted")
    UNITS.nameplate1.dead = true; fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    look()
    assert(#rows == 1 and rows[1].strength == 0 and rows[1].open == 1, "the dead one still shows, or the list moved in the fight")
    UNITS.nameplate4 = { guid = "Creature-0-1-2-3-" .. mob .. "-0000EEEE" }; fire("NAME_PLATE_UNIT_ADDED", "nameplate4"); look()
    assert(#rows == 1 and rows[1].strength == 1, "the next one of its kind doesn't show")
    UNITS.nameplate4.dead = true; here = { spotNow.map, x + 30, spotNow.y }
    assert(look() == "radar", "the radar left its buttons behind in a fight")
    combat = false; fire("PLAYER_REGEN_ENABLED")
    assert(look(1) == "compass" and #rows == 0 and #clickable() == 0, "a button left behind after the fight")
    here, UNITS.nameplate4, UNITS.nameplate1 = { spotNow.map, x, spotNow.y }, nil, { guid = "Creature-0-1-2-3-" .. mob .. "-0000AAAA" }
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate4"); fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    look()
    assert(#rows == 1)
    -- Nearest first; not while the mouse is on one, nor in a fight.
    local mobs, wantedNow = { mob }, { ["n" .. mob] = true }
    for id in pairs(QCG.Npcs) do if #mobs < 4 and id ~= mob then mobs[#mobs + 1] = id; wantedNow["n" .. id] = true end end
    QCG.WantedNear = function() return wantedNow end
    local function near(...)
        for i, yards in ipairs({ ... }) do
            local unit = "nameplate" .. i
            UNITS[unit] = { guid = "Creature-0-1-2-3-" .. mobs[i] .. "-0000AAA" .. (i == 1 and "A" or i), yards = yards or nil, friend = yards == false }
            fire("NAME_PLATE_UNIT_ADDED", unit)
        end
        look(1)
        local order = ""
        for _, r in ipairs(rows) do for i, id in ipairs(mobs) do if r.id == "n" .. id then order = order .. i end end end
        for _, r in ipairs(rows) do assert(r.slide == 0 and r.open == 1) end
        return order
    end
    assert(near(33, 8, 50, false) == "2134" or near(33, 8, 50, false) == "2143", "not nearest first")
    assert(near(4, 8, 50, 22) == "1243", "not in the new order")
    for i, yards in ipairs({ 5, 10, 25 }) do assert(rows[i].label.text:GetText() == rows[i].name .. ", within " .. yards .. " yd", "not how near it is: " .. rows[i].label.text:GetText()) end
    for i, b in ipairs(clickable()) do assert(b.row == rows[i] and b.attributes.macrotext1:find(b.name, 1, true) and b.name == rows[i].name, "a button targets another mob than its row") end
    clickable()[1].IsMouseOver = function() return true end
    assert(near(33, 8, 50, 22) == "1243", "moved under the mouse")
    clickable()[1].IsMouseOver = nil
    assert(near(33, 8, 50, 22) == "2413")
    combat = true; fire("PLAYER_REGEN_DISABLED")
    assert(near(4, 8, 50, 22) == "2413", "moved in a fight")
    combat = false; fire("PLAYER_REGEN_ENABLED")
    assert(near(4, 8, 50, 22) == "1243")
    for i = 2, 4 do UNITS["nameplate" .. i].dead = true; look(1); fire("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i); UNITS["nameplate" .. i] = nil end
    look(1)
    assert(#rows == 1 and rows[1].id == "n" .. mob)
    -- Many of one kind: the nearest five.
    for i = 2, 8 do
        UNITS["nameplate" .. i] = { guid = "Creature-0-1-2-3-" .. mob .. "-0000FFF" .. i, yards = 42 - i * 5 }
        fire("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
    end
    look(1)
    assert(#rows == 5 and #clickable() == 5)
    for i, want in ipairs({ "FFF8", "AAAA", "FFF7", "FFF6", "FFF5" }) do -- 2, 4, 7, 12, 17 yards; the first two within 5
        assert(rows[i].guid:find(want) or i < 3 and rows[3 - i].guid:find(want), "not the nearest five: " .. i .. " " .. rows[i].guid)
    end
    for i = 2, 8 do UNITS["nameplate" .. i].dead = true; fire("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i); UNITS["nameplate" .. i] = nil end
    look(1)
    assert(#rows == 1)
    -- A click on the radar looks for them by name, all of them after a few clicks, and lists who it finds.
    local scanner = TheQuestPodScan
    local function press(there) -- as the game runs the macro: `there` = name -> the unit it gets
        scanner.scripts.PostClick(scanner, "LeftButton", true)
        local asked = {}
        for line in scanner.attributes.macrotext1:gmatch("[^\n]+") do
            local name = line:match("^/targetexact (.+)$")
            if name then asked[name] = true; UNITS.target = there[name] or UNITS.target
            else assert(line == SLASH_THEQUESTPODFOUND1); SlashCmdList.THEQUESTPODFOUND("") end
        end
        assert(#scanner.attributes.macrotext1 <= 255)
        scanner.scripts.PostClick(scanner, "LeftButton", false)
        UNITS.target = nil
        runTimers(); look(1)
        return asked
    end
    UNITS.nameplate1.dead = true; look(1); fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    assert(#rows == 0 and scanner.shown)
    press({})
    assert(radar.hint.shown and radar.hint.text:GetText() == "None near", "a scan that finds nobody doesn't say so")
    look(4)
    assert(not radar.hint.shown)
    local all, there = {}, {}
    for i, id in ipairs(mobs) do all[QCG:NpcName(id)] = true end
    for i = 2, 3 do there[QCG:NpcName(mobs[i])] = { guid = "Creature-0-1-2-3-" .. mobs[i] .. "-0000AB" .. i, dead = i == 3 } end
    for name in pairs(press(there)) do all[name] = nil end
    assert(#rows == 1 and rows[1].id == "n" .. mobs[2] and rows[1].portrait.shown and not radar.hint.shown, "what the scan found isn't listed, or a dead one is")
    local many = {}
    for id in pairs(QCG.Npcs) do if #many < 30 then many[#many + 1] = id; wantedNow["n" .. id] = true; all[QCG:NpcName(id)] = true end end
    look(1)
    for _ = 1, 12 do for name in pairs(press({})) do all[name] = nil end end
    assert(next(all) == nil, "never looks for " .. tostring(next(all)))
    for _, id in ipairs(many) do wantedNow["n" .. id] = nil end
    for i = 1, 4 do wantedNow["n" .. mobs[i]] = true end
    fire("PLAYER_REGEN_DISABLED")
    assert(not scanner.shown, "the radar takes clicks in a fight")
    combat = true; look(1); combat = false; fire("PLAYER_REGEN_ENABLED"); look(1)
    assert(scanner.shown, "no scanning after a fight")
    x = here[2]; here = { spotNow.map, x + 30, spotNow.y }; look(1)
    assert(not scanner.shown and #rows == 0, "the scan button stays without the radar")
    here, UNITS.nameplate1.dead = { spotNow.map, x, spotNow.y }, nil
    fire("NAME_PLATE_UNIT_ADDED", "nameplate1"); look(1)
    assert(#rows == 1)
    -- Nobody there: it says so, and the row goes.
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    targetNow, said = false, 0
    clickable()[1].scripts.PostClick(clickable()[1], "LeftButton", false)
    look()
    assert(said == 1 and #rows == 0, "a mob that isn't there stays listed")
    fire("NAME_PLATE_UNIT_ADDED", "nameplate1"); look()
    -- A rare: listed first whatever the step is, with its dragon; under the compass too, and with nowhere to go.
    local rareNpc
    for id, r in pairs(QCG.Rares) do if not r[QCG.RaresFields.react] and QCG:NpcName(id) then rareNpc = id; break end end
    UNITS.nameplate8 = { guid = "Creature-0-1-2-3-" .. rareNpc .. "-0000EEE8", yards = 33 }
    UNITS.nameplate1.yards = 4
    fire("NAME_PLATE_UNIT_ADDED", "nameplate8"); QCG:CheckErrands()
    assert(look(1) == "radar" and #rows == 2 and rows[1].id == "n" .. rareNpc and rows[1].dragon.shown and not (rows[2].dragon and rows[2].dragon.shown), "a rare isn't listed first with its dragon")
    assert(rows[1]:GetHeight() > rows[2]:GetHeight(), "a rare's row has no room for its dragon")
    x = here[2]; here = { spotNow.map, x + 30, spotNow.y }
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    look(1)
    assert(look(1) == "compass" and #rows == 1 and rows[1].id == "n" .. rareNpc and #clickable() == 1 and not scanner.shown, "a rare isn't listed under the compass")
    assert(rows[1].strength == 1 and clickable()[1].name == QCG:NpcName(rareNpc))
    fire("PLAYER_REGEN_DISABLED"); combat = true
    here = { spotNow.map, x, spotNow.y }
    assert(look(1) == "compass" and #rows == 1, "the list moved in a fight")
    combat = false; fire("PLAYER_REGEN_ENABLED"); fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    look(1)
    assert(look(1) == "radar" and #rows == 2)
    QCG.db.radarRares = false
    assert(look(1) == "radar" and #rows == 1, "a rare is listed with that turned off")
    QCG.db.radarRares = true
    TheQuestPodGuide:Hide()
    QCG:ClearTarget()
    QCG:CheckErrands()
    assert(look(1) == "radar" and rows[1].id == "n" .. rareNpc, "a rare isn't shown with nowhere to go")
    UNITS.nameplate8.dead = true; QCG:CheckErrands(); fire("NAME_PLATE_UNIT_REMOVED", "nameplate8"); UNITS.nameplate8 = nil
    QCG:RaresKilled()[rareNpc] = nil
    NOW = NOW + 11
    look(1)
    assert(look() == nil and #rows == 0 and not hud.shown, "still there with nowhere to go")
    assert(CVARS.nameplateShowAll == "1")
    QCG.db.radarPlates = false
    look(2)
    assert(CVARS.nameplateShowAll == "0" and CVARS.nameplateMaxDistance == "20" and CVARS.nameplateShowEnemies == "1" and not QCG.db.platesWere, "nameplates not as they were")
    QCG.db.radarPlates = true
    here = { 1429, 20, 20 }
    QCG:SetWaypoint(1429, 50, 50, "Mine", "")
    assert(look() == "compass" and QCG:GetTarget().title == "Mine", "no compass for your own waypoint")
    here = { 1429, 50, 50 }
    assert(look() == nil and not QCG:GetTarget(), "your own waypoint stays when you're there")
    QCG.WantedNear, UNITS = wasWanted, {}
end
BAGS, LOG, READY, FLAGGED = {}, {}, {}, {}
QCG:Resync(); runTimers()
C_QuestLog.GetQuestObjectives = realObjectives
io.write(("items taken as collected wrongly: %d of %d quests %s\n"):format(#wrong, tried, wrong[1] or ""))
assert(#wrong == 0)

-- What a quest asks for beyond level, class and profession: reputation, Legacy Points, a spell.
do
    local F, FLAG = QCG.QuestFields, QCG.FLAG
    LEVEL = 60; fire("PLAYER_LEVEL_UP", 60); runTimers()
    local n = { rep = 0, points = 0, spell = 0 }
    for qid, q in pairs(QCG.Quests) do
        local least, points, spell = q[F.minrep], q[F.legacy], q[F.spell]
        if QCG:Status(qid) == "available" then
            assert(not least or (REP[least[1]] or 0) >= least[2], "open without the reputation: " .. qid)
            assert(not points and not (spell and spell > 0), "open without what it asks for: " .. qid)
        elseif QCG:Status(qid) == "needs" then
            local kind = least and least[2] > 0 and "rep" or points and "points" or spell and "spell"
            if kind and n[kind] < 5 then
                n[kind] = n[kind] + 1
                if least then REP[least[1]] = least[2] end
                POINTS, SPELLS = points or 0, spell and { [spell] = true } or {}
                fire("UPDATE_FACTION"); fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED"); runTimers(); runTimers()
                assert(QCG:Status(qid) ~= "needs", "still closed with what it asks for: " .. qid .. " " .. tostring(select(2, QCG:Status(qid))))
                REP, POINTS, SPELLS = {}, 0, {}
                fire("UPDATE_FACTION"); fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED"); runTimers()
            end
        end
    end
    io.write("asked for: ", n.rep, " reputation, ", n.points, " Legacy Points, ", n.spell, " spell\n")
    assert(n.rep == 5 and n.points > 0 and n.spell > 0)

    -- A quest the giver doesn't offer leaves, and comes back when it does, at the next level or with /quest sync.
    local tried = 0
    for qid, q in pairs(QCG.Quests) do
        local npc = q[F.st_npc] and q[F.st_npc][1]
        if npc and QCG:Status(qid) == "available" and tried < 40 then
            tried = tried + 1
            TALKING, OFFERED, NOW = npc, {}, NOW + 100
            local function talk(event) fire(event); runTimers() end
            local function is(want, what) assert(QCG:Status(qid) == want, what .. ": " .. qid .. " " .. QCG:Status(qid)) end
            talk("GOSSIP_SHOW"); is("needs", "not offered, but open")
            OFFERED = { qid }; talk("GOSSIP_SHOW"); is("available", "offered, but closed")
            OFFERED = {}; talk("QUEST_GREETING"); is("needs", "not in the greeting, but open")
            LEVEL = 59; fire("PLAYER_LEVEL_UP", 59); runTimers()
            assert(QCG:Status(qid) ~= "needs", "not asked again at the next level")
            LEVEL = 60; fire("PLAYER_LEVEL_UP", 60); runTimers()
            SlashCmdList.THEQUESTPOD("sync"); runTimers(); is("available", "not asked again after a sync")
            OFFERED = { 1 }; talk("QUEST_DETAIL"); is("available", "a page that follows another closed it")
            NOW = NOW + 10; talk("QUEST_DETAIL"); is("needs", "the only quest offered is another one, but it is open")
            local before = (q[F.pre_all] or q[F.pre_any] or {})[1]
            SlashCmdList.THEQUESTPOD("sync"); runTimers()
            if before then
                fire("QUEST_TURNED_IN", before); OFFERED = {}; talk("GOSSIP_SHOW"); is("available", "closed while the giver was still busy")
            end
            SlashCmdList.THEQUESTPOD("sync"); runTimers()
        end
    end
    assert(tried == 40)
    TALKING, OFFERED = nil, {}
end

-- Skipping: the button in the window leaves a group quest out, and it can be put back or taken after all.
do
    local F = QCG.QuestFields
    local function lines(field)
        local out = {}
        for _, r in ipairs(QCG.guideRows) do if r.line and r.line[field] then out[#out + 1] = r.line end end
        return out
    end
    local function skipButton(qid) for _, r in ipairs(QCG.guideRows) do if r.skip == qid then return r end end end
    local function click(line) QCG.GuideRowClick({ entry = { line = line, section = {} } }, "LeftButton") end
    local function inPlan(qid) for _, x in ipairs(QCG:GuideSteps()) do if x.qid == qid then return true end end return false end
    LOG, READY, FLAGGED, DONE, BAGS = {}, {}, {}, {}, {}
    QCG:Resync(); runTimers()
    local tried, trips, keys = 0, 0, {}
    for key in pairs(QCG:GetGroups()) do if key:find("^m") then keys[#keys + 1] = key end end
    table.sort(keys)
    for _, key in ipairs(keys) do
        if tried >= 6 then break end
        QCG:OpenGuide(key); if not QCG:GuideShown() then QCG:ToggleGuide() end
        QCG:GuidePlan(key, true); QCG:RefreshGuide(); runTimers()
        -- Any quest of the step can turn out to be one for a group: the game says so.
        local stop = QCG:CurrentStop()
        local x = stop and stop.steps[1]
        if x and x.kind == "accept" and not QCG:ChoicesOf(x.qid) then
            tried = tried + 1
            if not QCG:GroupKind(x.qid) then
                assert(not skipButton(x.qid))
                TAGGED[x.qid] = 1; fire("QUEST_ACCEPTED", x.qid); runTimers(); QCG:RefreshGuide()
            end
            -- With other quests in the step it has a button of its own; else the one in the header does it.
            local alone = true
            for _, y in ipairs(stop.steps) do alone = alone and (y.optional or y.qid == x.qid) end
            local button = skipButton(x.qid)
            assert((button == nil) == alone, "wrong skip button for " .. x.qid)
            if alone then
                -- The way there is a step of its own: skipped first, the step itself stays.
                if #QCG:TravelNow() > 0 then
                    trips = trips + 1
                    QCG.guideSkipButton.scripts.OnClick(QCG.guideSkipButton)
                    assert(#QCG:TravelNow() == 0 and QCG:CurrentStop() == stop and not QCG:IsSkipped(x.qid), "the trip isn't skipped")
                end
                QCG.guideSkipButton.scripts.OnClick(QCG.guideSkipButton)
            else
                local pressed
                for _, f in ipairs(FRAMES) do if f.skip == x.qid and f.shown and f.parent.shown then f.scripts.OnClick(f); pressed = true; break end end
                assert(pressed, "the skip button isn't on show: " .. x.qid)
            end
            assert(QCG:IsSkipped(x.qid) and not inPlan(x.qid), "skipped, but still in the guide: " .. x.qid)
            click(lines("open")[#lines("open")])
            assert(#lines("unskip") == 1 and lines("unskip")[1].unskip == x.qid, "can't be put back: " .. x.qid)
            click(lines("unskip")[1])
            assert(not QCG:IsSkipped(x.qid) and inPlan(x.qid) and #lines("unskip") == 0, "put back, but not in the guide: " .. x.qid)
            QCG.SkipInGuide(x.qid)
            fire("QUEST_ACCEPTED", x.qid); assert(not QCG:IsSkipped(x.qid), "taken in the game, but still skipped")
            QCG:GuidePlan(key, true)
        end
    end
    assert(tried == 6 and trips > 0)
    -- A hand-in can be skipped too, though its quest is ready; one that gets ready after it was skipped is back.
    for _, ready in ipairs({ true, false }) do
        local stop = QCG:CurrentStop()
        local qid = stop.steps[1].qid
        LOG, READY = { qid }, { [qid] = ready }
        fire("QUEST_LOG_UPDATE"); runTimers()
        QCG.SkipInGuide(qid)
        READY[qid] = true
        fire("QUEST_LOG_UPDATE"); runTimers()
        assert(QCG:IsSkipped(qid) == ready, "skipping a hand-in: " .. qid)
        QCG:UnskipQuest(qid); LOG, READY = {}, {}
        fire("QUEST_LOG_UPDATE"); runTimers(); QCG:GuidePlan(QCG.db.guideZone, true)
    end
    TAGGED = {}
    -- The filter leaves them all out, but not dungeon quests; an elite you target is remembered.
    local n, mob = 0, nil
    QCG.db.options.complete.elite = false
    for qid, q in pairs(QCG.Quests) do
        local kind = QCG:GroupKind(qid)
        if kind == "elite" then n = n + 1; assert(not QCG:CategoryShown(qid)) end
        if not kind and q[F.obj_kill] and QCG.Npcs[q[F.obj_kill][1]] then mob = mob or { qid, q[F.obj_kill][1] } end
    end
    QCG.db.options.complete.elite = true
    TALKING, CLASSIFICATION = mob[2], "elite"
    fire("PLAYER_TARGET_CHANGED"); runTimers()
    assert(QCG:GroupKind(mob[1]) == "elite", "an elite you targeted isn't remembered")
    TALKING, CLASSIFICATION, QCG.db.elites = nil, nil, nil
    io.write("elite quests outside dungeons: ", n, "\n")
end

-- A trip out of the zone before the end of the route is only made when it opens up something in the zone:
-- a quest done here and handed in elsewhere, with nothing after it here, is handed in at the end. Unless the log is
-- full: then a zone is visited to hand in all there is for it.
do
    local zones, atEnd, away = 0, 0, 0
    for key in pairs(QCG:GetGroups()) do
        local home = key:sub(1, 1) == "m" and tonumber(key:sub(2))
        local steps = home and QCG:BuildGuide(key) or {}
        local lastHere = 0
        local function outside(x) return x.spot and x.spot.map and x.spot.map ~= home end
        for i, x in ipairs(steps) do if not outside(x) and not x.finishElsewhere then lastHere = i end end
        zones = zones + (home and 1 or 0)
        local turnin = {}
        for i, x in ipairs(steps) do if x.kind == "turnin" then turnin[x.qid] = i end end
        local held, full = QCG:LogCount(), nil -- the map visited because the log was full
        for i, x in ipairs(steps) do
            if held >= 40 then full = x.spot and x.spot.map end
            if x.kind ~= "turnin" or x.spot and x.spot.map ~= full then full = nil end
            held = held + (x.kind == "accept" and 1 or x.kind == "turnin" and -1 or 0)
            assert(held <= 40, key .. ": more quests than the log holds")
            if x.kind == "turnin" and outside(x) then
                if i > lastHere then atEnd = atEnd + 1
                else
                    -- Something later has to wait for it: a quest that needs it, or one that can't be handed in before it.
                    local needed = false
                    for k = i + 1, #steps do
                        local y = steps[k]
                        for _, list in ipairs({ QCG:Get(y.qid, "pre_all") or {}, QCG:Get(y.qid, "pre_any") or {},
                            QCG:DoBefore(y.qid), QCG:FinishBefore(y.qid), { QCG:Get(y.qid, "off_by") } }) do
                            for _, p in ipairs(list) do needed = needed or p == x.qid end
                        end
                        if needed then break end
                    end
                    assert(needed or full, key .. ": leaves the zone to hand in " .. x.qid .. " " .. QCG:Name(x.qid) .. ", with nothing after it")
                    away = away + 1
                end
            end
        end
    end
    io.write(("handed in elsewhere: %d at the end, %d earlier, in %d zones\n"):format(atEnd, away, zones))
    assert(atEnd > 0)
end

-- Lower levels come first, and after something else the guide goes on where you left off.
do
    LOG, READY, FLAGGED, DONE, BAGS = {}, {}, {}, {}, {}
    LEVEL = 60; fire("PLAYER_LEVEL_UP", 60); runTimers()
    local here, best, position = nil, C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition
    C_Map.GetBestMapForUnit = function() return here[1] end
    C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
    local function order()
        local out = {}
        for i, x in ipairs(QCG:GuideSteps()) do
            local at = x.kind == "do" and x.spot and x.spot.map and x.spot.map .. "," .. x.spot.x .. "," .. x.spot.y or ""
            out[i] = x.kind .. x.qid .. (x.target and x.target.label or "") .. at
        end
        return table.concat(out, "\n")
    end
    local function play(n)
        for _ = 1, n do
            local x
            for _, y in ipairs(QCG:CurrentStop().steps) do if not x and not y.optional and not QCG:StepDone(y) then x = y end end
            if x.spot and x.spot.x then here = { x.spot.map, x.spot.x, x.spot.y } end
            if x.errand then QCG:SkipQuest(x.qid, QCG.db.guideZone)
            elseif x.kind == "accept" then table.insert(LOG, x.qid)
            elseif x.fetch then BAGS[x.target.item] = x.target.count
            elseif x.kind == "do" then READY[x.qid] = true
            else
                for i, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, i) break end end
                FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid)
            end
            fire("QUEST_LOG_UPDATE"); runTimers(); QCG:CurrentStop()
        end
    end
    -- The route as it was, apart from the current step, which can be the next person with those kills on the way there.
    local function goesOn(was, stop, why)
        local now, has = QCG:CurrentStop(), {}
        for _, x in ipairs(now.steps) do has[x.kind .. x.qid] = true end
        for _, x in ipairs(stop.steps) do assert(x.optional or QCG:StepDone(x) or has[x.kind .. x.qid], why .. ": another step, " .. x.kind .. x.qid) end
        local function rest(list)
            local out = {}
            for line in list:gmatch("[^\n]+") do if not has[line:match("^%l+%d+")] then out[#out + 1] = line end end
            return table.concat(out, "\n")
        end
        assert(rest(order()) == rest(was), why .. ": another route")
    end
    local right, wrong = 0, 0
    for _, key in ipairs({ "m1413", "m1434", "m1444", "m1446" }) do
        here = { 1429, 42, 65 }
        QCG.db.routes = nil
        QCG:OpenGuide(key)
        local levels = {}
        for _, x in ipairs(QCG:GuideSteps()) do
            local level = QCG:Get(x.qid, "level") or 0
            if x.kind == "do" and level > 0 and x.spot and "m" .. tostring(x.spot.map) == key then
                for _, before in ipairs(levels) do
                    if before < level then right = right + 1 elseif before > level then wrong = wrong + 1 end
                end
                levels[#levels + 1] = level
            end
        end
        play(12)
        local was, stop = order(), QCG:CurrentStop()
        QCG:OpenGuide("m1436"); play(3) -- another zone
        QCG:OpenGuide(key)
        goesOn(was, stop, key .. " after another zone")
        fire("PLAYER_LOGOUT")
        local saved = QCG.db.routes
        QCG:OpenGuide("m1436"); QCG.db.routes = saved -- as after a log out: elsewhere, with what was saved
        here = { 1453, 60, 60 }
        QCG:OpenGuide(key)
        goesOn(was, stop, key .. " after a log out")
    end
    -- From here on you are past gathering quests in other zones: the steps are in the zone itself.
    local begun = QCG.GuideBegun
    QCG.GuideBegun = function() return true end
    -- A later objective whose mobs you walk among is done with the step you're on, until you leave them.
    local joined, left = 0, 0
    for _, key in ipairs({ "m1413", "m1434", "m1444", "m1446" }) do
        LOG, READY, FLAGGED = {}, {}, {}
        QCG:OpenGuide(key); QCG:GuidePlan(key, true)
        play(12)
        local stop = QCG:CurrentStop()
        local function has(x)
            for _, y in ipairs(stop.steps) do
                if y.joined and y.qid == x.qid and y.target and y.target.label == x.target.label then return true end
            end
        end
        local at = here
        for _, x in ipairs(QCG:GuideSteps()) do
            if x.kind == "do" and QCG:IsInLog(x.qid) and x.spot and x.spot.map == stop.spot.map and QCG.Gathers(x) then
                local known = false
                for _, y in ipairs(stop.steps) do known = known or y.qid == x.qid and y.kind == "do" and not y.joined end
                here = { x.spot.map, x.spot.x, x.spot.y }
                for _, fn in ipairs(tickers) do fn() end
                if not known and QCG:CurrentStop() == stop and #QCG:TravelNow() == 0 then
                    assert(has(x), "among its mobs, but not in the step: " .. x.qid)
                    joined = joined + 1
                    here = { x.spot.map, 1, 1 }
                    for _, fn in ipairs(tickers) do fn() end
                    if #QCG:TravelNow() == 0 and not QCG:InStepArea(x.target, true) then
                        assert(not has(x), "left its mobs, but still in the step: " .. x.qid)
                        left = left + 1
                    end
                end
            end
        end
        here = at
    end
    assert(joined > 0 and left > 0, "nothing to join")
    -- The current step on the maps: around every place of what isn't done, cut to the minimap's shape, or an
    -- icon where there is only one.
    local drawn
    local function part(kind)
        local p = { kind = kind }
        for _, name in ipairs({ "SetColorTexture", "ClearAllPoints", "SetThickness", "SetDrawLayer" }) do p[name] = function() end end
        function p:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
        function p:SetSize(w, h) self.w, self.h = w, h end
        function p:SetStartPoint(_, _, x, y) self.x1, self.y1 = x, y end
        function p:SetEndPoint(_, _, x, y) self.x2, self.y2 = x, y end
        function p:Show() self.on = true end
        function p:Hide() self.on = false end
        drawn[#drawn + 1] = p
        return p
    end
    local function drawing() return { CreateTexture = function() return part("row") end, CreateLine = function() return part("edge") end } end
    local function covers(list, x, y)
        for _, p in ipairs(list) do
            if p.on and p.kind == "row" and x >= p.x and x <= p.x + p.w and y <= p.y and y >= p.y - p.h then return true end
        end
        return false
    end
    local canvas = { GetSize = function() return 1000, 660 end }
    local pin = CreateFromMixins(TheQuestPodAreaPinMixin, drawing())
    for _, name in ipairs({ "UseFrameLevelType", "SetSize", "SetPosition" }) do pin[name] = function() end end
    pin.GetMap = function() return { GetCanvas = function() return canvas end } end
    Minimap = newObj("Minimap")
    Minimap.shown = true
    Minimap:SetSize(180, 180)
    Minimap.GetZoom = function() return 0 end
    local create, update = CreateFrame, nil
    for _, f in ipairs(FRAMES) do
        if f.scripts.OnUpdate and debug.getinfo(f.scripts.OnUpdate, "S").source:find("Map.lua") then update = f.scripts.OnUpdate end
    end
    local onMinimap = {}
    CreateFrame = function(kind, name, parent, ...)
        local f = create(kind, name, parent, ...)
        if parent == Minimap then for k, v in pairs(drawing()) do f[k] = v end end
        return f
    end
    TheQuestPodGuide:Show()
    local areas, places, icons, seen = 0, 0, {}, nil
    local several, aside = 0, 0
    local inShape = { 0, 0, 0 } -- spots tried, inside, and where the radar and the map differ
    for _, key in ipairs({ "m1413", "m1434", "m1444", "m1446" }) do
        LOG, READY, FLAGGED = {}, {}, {}
        QCG:OpenGuide(key); QCG:GuidePlan(key, true)
        for _ = 1, 40 do
            local id, map, sections = QCG:StepPlaces()
            local step, marks, spread = {}, {}, 0 -- every place to search, of whichever section; and the one places
            for _, s in ipairs(sections or {}) do
                assert((s.spots ~= nil) ~= (s.at ~= nil) or s.spots, "a section with no place")
                if s.spots then spread = spread + 1 else marks[#marks + 1] = { icon = s.icon, x = s.at.x, y = s.at.y } end
                for _, sp in ipairs(s.spots or {}) do step[#step + 1] = sp end
            end
            -- Everything that is highlighted in the guide is on its map, what is on the way too.
            for _, x in ipairs(id and id:find("^m") and QCG:CurrentStop().steps or {}) do
                local there = false
                for _, sp in ipairs(QCG.Gathers(x) and x.target and x.target.spots or {}) do there = there or sp.map == map and sp.cont ~= nil end
                if there and not QCG:StepDone(x) and not x.spot.inside then
                    local shown = false
                    for _, s in ipairs(sections) do
                        for _, y in ipairs(s.steps) do if y == x then shown = true; if s.extra and id ~= seen then aside = aside + 1 end end end
                    end
                    assert(shown, "to do now, but not on the map: " .. QCG:Name(x.qid))
                end
            end
            if spread > 1 and id ~= seen then several = several + 1 end
            drawn = onMinimap
            update(nil, 1)
            local area = QCG.AreaForTest()
            assert((area and area.key) == id, "the area isn't the step's")
            for _, m in ipairs(id and id ~= seen and marks or {}) do
                icons[m.icon] = (icons[m.icon] or 0) + 1
                here = { map, m.x, m.y }
                GetMinimapShape = function() return "ROUND" end
                update(nil, 0.1)
                local _, _, minis = QCG.AreaForTest()
                local on = 0
                for _, f in ipairs(minis) do if f.shown then on = on + 1 end end
                assert(on > 0, "at the one place, but no icon on the minimap")
            end
            assert(not id or #step + #marks > 0)
            if id and id ~= seen and #step == 0 then seen = id end
            if id and id ~= seen then
                seen, areas = id, areas + 1
                drawn = pin.parts or {}
                pin.parts = drawn
                pin:OnAcquired(area)
                for _, s in ipairs(area.sections) do
                    local beside = false -- another icon it had to give way to
                    for _, o in ipairs(area.sections) do
                        beside = beside or o ~= s and (o.shown.x - s.shown.x) ^ 2 + (o.shown.y - s.shown.y) ^ 2 < 6 ^ 2
                    end
                    assert(s.at and (not s.lines or beside or covers(pin.parts, s.at.x * 10, -s.at.y * 6.6)), "an icon outside its area")
                end
                for _, list in ipairs({ step }) do
                    for i, sp in ipairs(list) do
                        if i % 7 == 1 and sp.x > 0.5 and sp.x < 99.5 and sp.y > 0.5 and sp.y < 99.5 then
                            places = places + 1
                            assert(covers(pin.parts, sp.x * 10, -sp.y * 6.6), "a place outside the area: " .. id)
                        end
                    end
                end
                -- The radar goes by the same shape, without what is on the way: on wherever the step is colored, off elsewhere.
                local own, only = {}, CreateFromMixins(TheQuestPodAreaPinMixin, drawing())
                for _, s in ipairs(area.sections) do if not s.extra then own[#own + 1] = s end end
                for _, name in ipairs({ "UseFrameLevelType", "SetSize", "SetPosition" }) do only[name] = function() end end
                only.GetMap = pin.GetMap
                drawn = {}; only.parts = drawn
                only:OnAcquired(setmetatable({ sections = own }, { __index = area }))
                for i = 1, #marks == 0 and 80 or 0 do
                    local x, y = 1 + (i * 37 + i * i * 13) % 98, 1 + (i * 61 + i * i * 7) % 98
                    if i % 2 == 0 then local sp = step[1 + i % #step]; x, y = sp.x + (i % 9 - 4) * 0.7, sp.y + (i % 7 - 3) * 0.7 end
                    here = { map, x, y }
                    local inside = QCG:InShape()
                    if inside ~= nil and x > 1 and x < 99 and y > 1 and y < 99 then
                        inShape[1] = inShape[1] + 1
                        if inside then inShape[2] = inShape[2] + 1 end
                        if inside ~= covers(only.parts, x * 10, -y * 6.6) then inShape[3] = inShape[3] + 1 end
                    end
                end
                -- Standing at one of them, on the minimap: round, then square and lower than it is wide.
                local at = step[1]
                here = { map, at.x, at.y }
                for _, shape in ipairs({ "ROUND", "SQUARE" }) do
                    GetMinimapShape = function() return shape end
                    Minimap.GetHitRectInsets = function() return 0, 0, 20, 20 end
                    Minimap:SetSize(shape == "ROUND" and 180 or 182, 182)
                    drawn = onMinimap
                    update(nil, 0.1)
                    assert(covers(onMinimap, 0, 0), "among them, but not in the area on the minimap: " .. id)
                    for _, p in ipairs(onMinimap) do
                        for _, c in ipairs(not p.on and {} or p.kind == "edge" and { { p.x1, p.y1 }, { p.x2, p.y2 } }
                            or { { p.x, p.y - 1 }, { p.x + p.w, p.y - 1 } }) do
                            local inside = shape == "ROUND" and c[1] ^ 2 + c[2] ^ 2 < 91 ^ 2 or shape == "SQUARE" and math.abs(c[1]) < 92 and math.abs(c[2]) < 72.5
                            assert(inside, "drawn outside the minimap")
                        end
                    end
                end
            end
            play(1)
        end
    end
    io.write("radar against the map: ", inShape[1], " spots, ", inShape[2], " inside, ", inShape[3], " differ\n")
    assert(inShape[2] > 100 and inShape[3] <= inShape[1] / 50, "the radar doesn't go by the area on the map") -- a row is 2 high: the very edge can differ
    assert(areas > 10 and places > 50, "few areas: " .. areas .. ", " .. places)
    QCG.db.areas = false
    update(nil, 1)
    for _, p in ipairs(onMinimap) do assert(not p.on, "the area is off, but still on the minimap") end
    QCG.db.areas = true
    assert(several > 0, "no step with several areas")
    assert(aside > 0, "nothing on the way")
    io.write("steps with several areas: ", several, ", on the way beside a step: ", aside, "\n")
    io.write("areas to search: ", areas, ", places in them: ", places, ", icons:")
    for name, n in pairs(icons) do io.write(" ", name, " ", n) end
    io.write("\n")
    assert(icons.talk and (icons.kill or icons.loot or icons.use), "no icons of one kind")
    CreateFrame, Minimap, GetMinimapShape = create, nil, nil
    -- Only the step you're on is on the world map, each of its icons where the game itself has the quest.
    do
        local provider, got, n = QCG.AreaProviderForTest, {}, { steps = 0, pinned = 0, moved = 0, far = 0, errands = 0 }
        local real, on = provider.owningMap, nil
        local map; map = { GetMapID = function() return on end, GetCanvas = function() return canvas end,
            RemoveAllPinsByTemplate = function(_, template) got[template] = {} end,
            AcquirePin = function(_, template, ...)
                local p = newObj("Frame")
                for k, v in pairs(template:find("StepPin") and TheQuestPodStepPinMixin or TheQuestPodAreaPinMixin) do p[k] = v end
                if not template:find("StepPin") then for k, v in pairs(drawing()) do p[k] = v end end
                p.GetMap = function() return map end
                for _, name in ipairs({ "UseFrameLevelType", "SetScalingLimits", "SetPosition" }) do p[name] = function() end end
                drawn = {}
                p:OnAcquired(...)
                got[template] = got[template] or {}
                table.insert(got[template], p)
            end }
        provider.owningMap = map
        local function apart(a, b) return math.abs(a.x - b.x) + math.abs(a.y - b.y) end
        for _, key in ipairs({ "m1413", "m1434", "m1444", "m1452" }) do
            LOG, READY, FLAGGED, PINS = {}, {}, {}, {}
            QCG.db.options.complete.places, QCG.db.options.complete.rares = key == "m1452", key == "m1452"
            QCG:OpenGuide(key); QCG:GuidePlan(key, true)
            for _ = 1, key == "m1452" and 120 or 40 do -- far enough to come to rares and places
                NOW = NOW + 2
                local id, m, sections = QCG:StepPlaces()
                on = m
                if id then
                    provider:RefreshAllData()
                    assert(#got.TheQuestPodStepPinTemplate <= #sections, "more on the map than the step")
                    n.steps = n.steps + 1
                end
                for _, s in ipairs(sections or {}) do
                    local x = s.steps[1] or {} -- a trip has none
                    assert((s.icon == "rare" or s.icon == "place") == (x.errand ~= nil), "not its own icon: " .. s.id)
                    if x.errand then n.errands = n.errands + 1 end
                    if s.spots and not x.errand and QCG:IsInLog(x.qid) then
                        -- The game puts it at the last of its places, then somewhere we know nothing of.
                        local at = s.spots[#s.spots]
                        for _, sp in ipairs({ at, { x = 1.5, y = 1.5, far = true } }) do
                            PINS, NOW = { [m] = { { questID = x.qid, x = sp.x / 100, y = sp.y / 100 } } }, NOW + 2
                            if sp.x > 1 and sp.x < 99 and sp.y > 1 and sp.y < 99 then
                                provider:RefreshAllData()
                                local near
                                for _, p in ipairs(got.TheQuestPodStepPinTemplate) do
                                    if apart(p.section.at, sp) < 0.01 then near = p end
                                end
                                local others = #got.TheQuestPodStepPinTemplate > 1 -- in the way, or nearer to it
                                assert(near or others, "not where the game has it: " .. x.qid)
                                n.pinned = n.pinned + (near and 1 or 0)
                                if near then
                                    Tip.lines = {}; near:OnMouseEnter()
                                    assert(#Tip.lines > 2, "an icon that doesn't say what it is: " .. x.qid)
                                    if sp.far then n.far = n.far + 1 end
                                end
                            end
                        end
                        PINS, NOW = {}, NOW + 2
                    end
                end
                -- The game has everything in one spot: the icons stand side by side there.
                local all = {}
                for _, s in ipairs(sections or {}) do
                    for _, x in ipairs(s.spots and s.steps or {}) do
                        if type(x.qid) == "number" and QCG:IsInLog(x.qid) then all[#all + 1] = { questID = x.qid, x = 0.5, y = 0.5 } end
                    end
                end
                if #all > 1 then
                    PINS, NOW = { [m] = all }, NOW + 2
                    provider:RefreshAllData()
                    local pinsNow = got.TheQuestPodStepPinTemplate
                    for i, a in ipairs(pinsNow) do
                        for j = 1, i - 1 do
                            local b = pinsNow[j]
                            local dx, dy = a.section.shown.x - b.section.shown.x, a.section.shown.y - b.section.shown.y -- square maps here
                            assert(dx * dx + dy * dy > 4 ^ 2, "icons over each other")
                            n.beside = (n.beside or 0) + 1
                        end
                    end
                    PINS, NOW = {}, NOW + 2
                end
                play(1)
            end
        end
        io.write("steps on the map: ", n.steps, ", where the game has them ", n.pinned, ", where only the game does ", n.far, ", places and rares ", n.errands, "\n")
        QCG.db.options.complete.places, QCG.db.options.complete.rares = false, false
        io.write("side by side: ", n.beside or 0, "\n")
        assert((n.beside or 0) > 0 and n.pinned > 20 and n.far > 5 and n.errands > 0)
        provider.owningMap = real
    end
    io.write("joined on the spot: ", joined, ", left again: ", left, "\n")
    assert(right > wrong * 4, "not in level order: " .. right .. " right, " .. wrong .. " wrong")
    io.write("in level order: ", right, " of ", right + wrong, " pairs\n")
    QCG.GuideBegun = begun
    C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition = best, position
    LOG, READY, FLAGGED, DONE, BAGS = {}, {}, {}, {}, {}
    QCG:Resync(); runTimers()
end

do -- places to discover and rares to look for
    local best, position = C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition
    local here = { 1429, 42, 65 }
    C_Map.GetBestMapForUnit = function() return here[1] end
    C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
    local R, P = QCG.RaresFields, QCG.ExploreFields
    local function count(show)
        local n = { place = 0, rare = 0, quest = 0 }
        for _, x in ipairs(QCG:GuideSteps()) do local k = x.errand or "quest"; n[k] = n[k] + 1 end
        return n, show
    end
    local function walk(x)
        here = { x.spot.map, x.spot.x, x.spot.y }
        QCG:CheckErrands()
        NOW = NOW + 7
        QCG:CheckErrands()
        runTimers()
    end
    TheQuestPodGuide:Show()
    for _, key in ipairs({ "m1429", "m1413", "m1434" }) do
        QCG:OpenGuide(key)
        local map = tonumber(key:sub(2))
        QCG:GuidePlan(key, true)
        local none = count()
        assert(none.place + none.rare == 0, "turned off, but in the guide")
        QCG.db.options.complete.places, QCG.db.options.complete.rares = true, true
        QCG:GuidePlan(key)
        local all = count()
        assert(all.quest == none.quest and all.place > 0 and all.rare > 0, "no places or rares in " .. key)
        -- Nothing too hard, nobody of your own side, and rare elites only with the elites.
        for _, x in ipairs(QCG:GuideSteps()) do
            if x.errand then assert((x.level or 0) <= LEVEL + 3, "too hard: " .. QCG:Name(x.qid)) end
            if x.errand == "rare" then
                local r = QCG.Rares[x.target.ents[1][2]]
                assert(r[R.react] ~= "A" and r[R.react] ~= "AH", "a rare of your own side: " .. r[1])
                assert(x.spot and x.spot.map == map and x.target.reach, "nowhere to look for " .. r[1])
            end
        end
        QCG.db.options.complete.elite = false; QCG:GuidePlan(key)
        for _, x in ipairs(QCG:GuideSteps()) do
            assert(x.errand ~= "rare" or not QCG.Rares[x.target.ents[1][2]][R.elite], "a rare elite, with those turned off")
        end
        QCG.db.options.complete.elite = true; QCG:GuidePlan(key)
        -- The saved order keeps them where they were.
        local before = {}
        for i, x in ipairs(QCG:GuideSteps()) do before[i] = QCG.StepKey(x) end
        QCG:SaveRoute()
        QCG:GuidePlan(key, "keep")
        for i, x in ipairs(QCG:GuideSteps()) do assert(before[i] == QCG.StepKey(x), "the saved order moved at " .. i .. ": " .. before[i]) end
        -- Doing them, one by one.
        local todo, places, rares, looks = QCG:GuideErrands(), 0, 0, 0
        for _ = 1, 400 do
            local x
            for _, y in ipairs(QCG:GuideErrands()) do x = x or y end
            if not x then break end
            local lines = {}
            for _, l in ipairs(QCG:StopLines({ steps = { x }, spot = x.spot }, true)) do lines[#lines + 1] = l.text end
            assert(#lines == 1 and lines[1]:find(x.errand == "place" and "^Discover " or "^Look for "), "not one line: " .. table.concat(lines, "/"))
            Tip:Start(UIParent); QCG:QuestTooltip(Tip, x.qid)
            assert(#Tip.lines > 1)
            if x.errand == "place" then
                EXPLORED[x.qid:match("^place(.*)$")] = true
                NOW = NOW + 3
                fire("MAP_EXPLORATION_UPDATED"); runTimers()
                places = places + 1
                assert(QCG:StepDone(x), "uncovered, but not done")
            else
                QCG:MoveErrand(x)
                walk(x)
                looks = looks + 1
                if QCG:StepDone(x) then rares = rares + 1 end
            end
        end
        assert(#QCG:GuideErrands() == 0, "errands left over")
        for _, x in ipairs(todo) do assert(QCG:StepDone(x), "left the guide, but isn't done: " .. x.qid) end
        io.write("besides quests in ", key, ": ", places, " places, ", rares, " rares in ", looks, " places to look\n")
        QCG:LookAgain(); QCG:GuidePlan(key, true)
        assert(count().rare == all.rare, "not looked for again")
        QCG.db.options.complete.places, QCG.db.options.complete.rares = false, false
    end
    -- A rare that turns up: the radar, a line of its own to kill it, and done for good once it is dead.
    QCG.db.options.complete.rares = true
    LOG, READY, FLAGGED = {}, {}, {}
    QCG:Resync(); runTimers()
    local begun = QCG.GuideBegun
    QCG.GuideBegun = function() return true end -- in the zone, no longer gathering elsewhere
    QCG:OpenGuide("m1429"); QCG:GuidePlan("m1429", true)
    QCG.GuideBegun = begun
    local rare
    for _, x in ipairs(QCG:GuideSteps()) do if x.errand == "rare" then rare = x end end
    local npc = rare.target.ents[1][2]
    local current = QCG:CurrentStep()
    here = { current.spot.map, current.spot.x, current.spot.y }
    UNITS.nameplate9 = { guid = "Creature-0-1-2-3-" .. npc .. "-0000ABCD" }
    fire("NAME_PLATE_UNIT_ADDED", "nameplate9")
    QCG:CheckErrands()
    assert(QCG:RareSeen(npc) and QCG:RareAbout(), "a rare beside you, and nothing says so")
    QCG:JoinHere()
    local stop, line = QCG:CurrentStop(), nil
    for _, l in ipairs(QCG:StopLines(stop, true)) do if l.x and l.x.qid == rare.qid then line = l.text end end
    assert(current.qid == rare.qid or line and line:find("^Kill "), "it turned up, but isn't there to kill")
    NOW = NOW + 30
    QCG:JoinHere()
    for _, x in ipairs(QCG:CurrentStop().steps) do assert(x.qid ~= rare.qid or not x.joined, "gone, but still there to kill") end
    QCG:CheckErrands()
    UNITS.nameplate9.dead = true
    QCG:CheckErrands(); runTimers()
    assert(QCG:StepDone(rare), "killed, but not done")
    QCG:LookAgain()
    assert(QCG:StepDone(rare), "killed, but looked for again")
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate9"); UNITS.nameplate9 = nil
    -- Skipped, and put back.
    for _, x in ipairs(QCG:GuideSteps()) do if x.errand then rare = x end end
    QCG.SkipInGuide(rare.qid)
    for _, x in ipairs(QCG:GuideSteps()) do assert(x.qid ~= rare.qid, "skipped, but still in the guide") end
    assert(#QCG:SkippedIn("m1429") > 0, "skipped, but not at the bottom to put back")
    QCG:RefreshGuide()
    QCG:UnskipQuest(rare.qid)
    QCG.db.options.complete.rares = false
    C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition = best, position
end

do -- how a guide begins: the auction house, then other zones, then the zone; and better routes found meanwhile
    QCG.BeenToAuction = beenToAuction
    local best, position = C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition
    local here = { 1453, 55, 55 }
    C_Map.GetBestMapForUnit = function() return here[1] end
    C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
    LOG, READY, FLAGGED, BAGS = {}, {}, {}, {}
    QCG.db.routes = nil
    QCG:Resync(); runTimers()
    local shops, bought, gathered = 0, 0, 0
    for _, key in ipairs({ "m1434", "m1452", "m1443", "m1444" }) do
        QCG:OpenGuide(key); QCG:GuidePlan(key, true)
        local steps = QCG:GuideSteps()
        local lists = 0
        for _, e in ipairs(QCG:PrepItems(steps)) do if not e.vendor then lists = lists + 1 end end
        assert((steps[1].errand == "auction") == (lists > 0), key .. ": something to buy, but not first, or nothing and yet")
        if lists > 0 then
            shops, bought = shops + 1, bought + lists
            local stop = QCG:CurrentStop()
            local lines = QCG:StopLines(stop, true)
            assert(#lines == 1 and lines[1].text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == "Buy at the auction house", "not a line of its own: " .. tostring(lines[1] and lines[1].text))
            QCG:RefreshGuide()
            Tip:Start(UIParent); QCG:QuestTooltip(Tip, "auction")
            assert(#Tip.lines > 1, "nothing about what to buy")
            -- Everything in the bags: no need to go.
            local bags = BAGS
            BAGS = setmetatable({}, { __index = function() return 1000 end })
            fire("BAG_UPDATE_DELAYED"); runTimers(); QCG:GuidePlan(key, true)
            for _, x in ipairs(QCG:GuideSteps()) do assert(x.errand ~= "auction", "nothing left to buy, but sent there") end
            BAGS = bags
            fire("BAG_UPDATE_DELAYED"); runTimers(); QCG:GuidePlan(key, true)
            assert(QCG:GuideSteps()[1].errand == "auction")
            fire("AUCTION_HOUSE_CLOSED"); runTimers()
            assert(QCG:BeenToAuction() and QCG:CurrentStep().errand ~= "auction", "been there, and sent again")
        end
        -- Other zones first; once something was done in the zone itself, it goes on from there.
        local first = QCG:CurrentStep()
        assert(not QCG:GuideBegun(key), key .. " begun, with nothing done")
        if first.spot.map ~= tonumber(key:sub(2)) then
            gathered = gathered + 1
            for _ = 1, 200 do
                local x -- one in a dungeon has no place on a map
                for _, y in ipairs((QCG:CurrentStop() or { steps = {} }).steps) do
                    if not x and not y.optional and not QCG:StepDone(y) then x = y end
                end
                if not x or QCG:GuideBegun(key) then break end
                if x.spot and x.spot.map then here = { x.spot.map, x.spot.x, x.spot.y } end
                if x.errand then QCG.SkipInGuide(x.qid)
                elseif x.kind == "accept" then LOG[#LOG + 1] = x.qid
                elseif x.fetch then BAGS[x.target.item] = x.target.count
                elseif x.kind == "do" then READY[x.qid] = true
                else
                    for n, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, n); break end end
                    FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid)
                end
                fire("QUEST_LOG_UPDATE"); runTimers()
            end
            assert(QCG:GuideBegun(key), key .. " played into the zone, but not begun")
        end
        -- Taken off in the settings: gone at once.
        QCG.db.options.complete.elite = false; QCG:GuidePlan(key)
        for _, x in ipairs(QCG:GuideSteps()) do
            local why = x.why or ""
            assert(x.kind ~= "accept" or QCG:CategoryShown(x.qid) or why:find("^Breadcrumb") or why:find("^Closed by") or why:find("^Only while"),
                "switched off, but in the guide: " .. tostring(x.qid))
        end
        QCG.db.options.complete.elite = true
        LOG, READY, FLAGGED, BAGS, here = {}, {}, {}, {}, { 1453, 55, 55 }
        QCG:Resync(); runTimers()
    end
    assert(shops > 1 and gathered > 1, "nothing bought or gathered: " .. shops .. ", " .. gathered)

    -- A better route is looked for a little in each frame, and taken only if it is one; what comes before
    -- another step stays before it.
    local ms, frames, better, guides = 0, 0, 0, 0
    debugprofilestop = function() ms = ms + 1; return ms end -- each look at the clock is a millisecond
    QCG.THINK_ROUNDS = 1
    local function inOrder(key)
        local at = {}
        for i, x in ipairs(QCG:GuideSteps()) do if not x.errand and not at[x.kind .. x.qid] then at[x.kind .. x.qid] = i end end
        for k, i in pairs(at) do
            local kind, qid = k:match("^(%l+)(%d+)$")
            if kind == "turnin" then assert((at["accept" .. qid] or 0) < i, key .. ": handed in before it is taken: " .. qid) end
            if kind == "accept" then
                for _, p in ipairs(QCG:Get(tonumber(qid), "pre_all") or {}) do
                    assert((at["turnin" .. p] or 0) < i, key .. ": " .. qid .. " before " .. p)
                end
            end
        end
    end
    for _, key in ipairs({ "m1452", "m1418", "m1439", "m1433", "m1435", "m1431", "m1420" }) do
        if better > 0 then break end
        guides = guides + 1
        QCG:OpenGuide(key); QCG:GuidePlan(key, true)
        local n = #QCG:GuideSteps()
        while #timers > 0 do frames = frames + 1; table.remove(timers, 1)() end
        assert(#QCG:GuideSteps() == n, key .. ": the better route has other steps")
        inOrder(key)
        if (QCG.planWhy or ""):find("yards better") then better = better + 1 end
        -- Something changes while it looks: that search is dropped.
        QCG:GuidePlan(key, true)
        table.remove(timers, 1)()
        local x
        for _, y in ipairs(QCG:GuideSteps()) do if not x and not y.errand then x = y end end
        QCG.SkipInGuide(x.qid)
        while #timers > 0 do table.remove(timers, 1)() end
        for _, y in ipairs(QCG:GuideSteps()) do assert(y.qid ~= x.qid, "an old search brought back what was skipped") end
        QCG:UnskipQuest(x.qid); runTimers()
    end
    assert(better > 0, "no better route taken")
    assert(frames > 100, "looked for a better route all at once: " .. frames)
    io.write("prepared for ", shops, " guides, ", bought, " things to buy; gathered elsewhere for ", gathered,
        "; better routes found for ", better, " of ", guides, " guides, in ", frames, " frames\n")
    QCG.THINK_ROUNDS, debugprofilestop = rounds, nil
    C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition = best, position
end

do -- the guide setup: the kind of guide, its options, the dungeons, and where to begin
    local function visible(f)
        while f do
            if not f.shown then return false end
            f = f.GetParent and f:GetParent()
        end
        return true
    end
    local function press(what, match)
        for _, f in ipairs(FRAMES) do if match(f) and f.scripts.OnClick and visible(f) then f.scripts.OnClick(f, "LeftButton"); runTimers(); return f end end
        error("nothing to press: " .. what)
    end
    local function button(label)
        return press(label, function(f) return type(rawget(f, "label")) == "table" and f.label:GetText() == label end)
    end
    local function open()
        QCG:ToggleSetup(); if not TheQuestPodSetup.shown then QCG:ToggleSetup() end
        runTimers()
    end
    local function kind(mode) press(mode, function(f) return rawget(f, "mode") == mode and f.title end) end
    local function start(mode, ...)
        open(); kind(mode); button("Next")
        for _, f in ipairs({ ... }) do f() end
        button("Next")
    end
    local function option(key)
        for _, o in ipairs(QCG.OPTIONS) do if o.key == key then button(o.label) end end
    end
    local function rowOf(area) return function(f) return f.entry and f.entry.area == area and f.check end end
    local level, options = LEVEL, QCG.db.options
    ThePodOptions:HideNow() -- the quest list is still open
    LEVEL = 25; fire("PLAYER_LEVEL_UP", 25); runTimers()

    -- Nothing changes in the guide until it is started; then it is what was picked.
    local was, elite, plan = QCG.db.guideZone, options.dungeon.elite, QCG:GuidePlan(QCG.db.guideZone)
    start("dungeon", function() option("elite") end)
    assert(options.dungeon.elite ~= elite, "an option isn't kept"); options.dungeon.elite = elite
    button("Next")
    local best = QCG:AsMode("dungeon", function() return QCG:BestDungeons(4) end)
    assert(#best > 1 and best[1].level >= best[2].level and best[1].level <= 25, "the dungeons recommended aren't the closest to your level")
    assert(QCG:GuideMode() == "complete" and QCG.db.guideZone == was and QCG:GuidePlan(was) == plan, "setting up a guide changes the one you have")
    press("the second", function(f) return f.entry and f.entry.key == best[2].key end)
    button("Start guide")
    assert(QCG:GuideMode() == "dungeon" and QCG.db.guideZone == best[2].key, "not the dungeon that was picked")
    assert(TheQuestPodGuide.shown and not TheQuestPodSetup.shown and #QCG:GuideSteps() > 0, "the guide didn't start")
    local steps = #QCG:GuideSteps()
    -- Unticked, it goes on to the best of the others.
    start("dungeon"); press("a dungeon", rowOf(best[2].area)); QCG:CheckLeg(); runTimers()
    assert(QCG.db.guideZone == best[1].key, "a dungeon that isn't ticked is still guided to")
    button("Clear all"); QCG:CheckLeg(); runTimers()
    assert(not QCG.db.guideZone and QCG:LegState():find("Choose a dungeon"), "no dungeon ticked, yet a guide")
    button("Choose all")
    for _, d in ipairs(QCG:DungeonList()) do assert(d.chosen, "not chosen with all of them: " .. d.name) end
    button("Next"); button("Start guide")
    assert(QCG.db.guideZone == best[1].key, "it doesn't start with the best")

    -- Levelling: the zones are looked at while the dungeon guide goes on, the quickest first.
    start("level")
    local shown, last = 0, nil
    for _, f in ipairs(FRAMES) do
        if f.entry and f.entry.rate and f.title and visible(f) then
            assert(not last or f.entry.weight <= last, "the quickest zone isn't first"); shown, last = shown + 1, f.entry.weight
        end
    end
    assert(shown > 1 and QCG:GuideMode() == "dungeon", "no zones recommended for levelling")
    button("Start guide")
    assert(QCG:GuideMode() == "level" and (QCG.db.guideZone or ""):find("^l"), "the levelling guide goes to no zone")
    local low = 0
    assert(QCG:OutLevelled(6) == false, "outlevelled quests are left out without being asked to")
    options.level.skipLow = true; QCG:Invalidate(); runTimers()
    for qid in pairs(QCG.Quests) do if QCG:OutLevelled(qid) then low = low + 1; assert(QCG:Get(qid, "level") < 20) end end
    assert(low > 0, "nothing is too low for you")
    for _, x in ipairs(QCG:GuideSteps()) do assert(not QCG:GroupKind(x.qid), "for a group: " .. x.qid) end
    options.level.skipLow = false; QCG:Invalidate(); runTimers()
    LEVEL = 60; fire("PLAYER_LEVEL_UP", 60); runTimers()
    QCG:CheckLeg(); runTimers()
    assert(not QCG.db.guideZone and QCG:LegState():find("highest level"), "levelling goes on at the highest level")

    -- Completionist: what is recommended, or any zone from the list. The auction house and outlevelled quests as chosen.
    LEVEL = 25; fire("PLAYER_LEVEL_UP", 25); runTimers()
    start("complete")
    press("the zones", function(f) return f.chevron and f.menu end)
    for _, f in ipairs(FRAMES) do if f.info and f.info.text == "Kalimdor" and visible(f) then f.scripts.OnEnter(f) end end
    local zone = press("a zone", function(f) return f.column == 2 and f.info end).info
    assert(QCG:GetGroups()[zone.key].section == "Kalimdor", "not a zone of the kind the mouse is on")
    button("Start guide")
    assert(QCG:GuideMode() == "complete" and QCG.db.guideZone == zone.key, "not the zone that was picked")
    start("complete")
    local first = QCG:BestGroups(1)[1]
    button("Start guide")
    assert(first and QCG.db.guideZone == first.key and first.near > 0, "it doesn't start with the best zone for your level")
    options.complete.skipLow = true; QCG:Invalidate(); runTimers()
    for _, x in ipairs(QCG:GuidePlan(first.key)) do
        assert(x.errand or not QCG:OutLevelled(x.qid) or x.why, "outlevelled, and nothing needs it: " .. x.qid)
    end
    options.complete.skipLow = false; QCG:Invalidate(); runTimers()

    -- The settings, a page for each kind, in one window with the quest list.
    local window, db = ThePodOptions, QCG.db
    local function on(title) return window.shown and not window.closing and window.title:GetText() == title end
    QCG:ToggleOptions(); assert(on("Guide"), "the settings don't open")
    local switches = {}
    for _, title in ipairs({ "Guide", "Quest types", "Automation", "Compass", "Maps" }) do
        button(title); assert(on(title), "the menu doesn't go to " .. title)
        for _, f in ipairs(FRAMES) do if type(f.setting) == "string" and visible(f) then
            assert(not switches[f.setting], "twice in the settings: " .. f.setting)
            local was = f.checked
            local function kept() -- how many of what is kept are on
                local n = 0
                for _, where in ipairs({ db, db.show, db.auto, options.complete }) do for _, v in pairs(where) do if v == true then n = n + 1 end end end
                return n
            end
            local before = kept()
            f.scripts.OnClick(f); assert(kept() == before + (was and -1 or 1), "it doesn't switch: " .. f.setting)
            f.scripts.OnClick(f); assert(kept() == before and f.checked == was, "it doesn't switch back: " .. f.setting)
            switches[f.setting] = true
        end end
    end
    runTimers()
    for _, o in ipairs(QCG.OPTIONS) do assert(switches[o.label], "not in the settings: " .. o.label) end
    for _, a in ipairs(QCG.AUTOMATION) do assert(switches[a.label], "not in the settings: " .. a.label) end
    for _, cat in ipairs(QCG.CATEGORIES) do assert(db.show[cat.key] == nil or switches[cat.label], "not in the settings: " .. cat.label) end
    QCG:ToggleList(); assert(on("Quests") and #QCG.listView > 0, "the quest list isn't in the window of the settings")
    assert(window.actions.shown and window.actions.note:GetText():find("quests done"), "the quest list doesn't say how many are done")
    QCG:ToggleOptions(); assert(on("Maps"), "not the page of settings you were on last")
    assert(not window.actions.shown, "still the quest list's bottom section")
    -- Dark or light is The Pod's, for all addons: it asks first, and the interface has to load again.
    button("General")
    local reloads = 0
    ReloadUI = function() reloads = reloads + 1 end
    local Pod = QCG.UI
    assert(Pod.GetTheme() == "dark" and db.theme == nil, "it doesn't start dark")
    button("Dark"); assert(not (ThePodDialog and ThePodDialog.shown), "asks to change to what it is")
    button("Light"); assert(ThePodDialog.shown and ThePodDialog.dialog.title:GetText() == "Change to light?" and Pod.GetTheme() == "dark", "it doesn't ask first")
    button("Cancel"); assert(not ThePodDialog.shown and reloads == 0 and Pod.GetTheme() == "dark", "changed though it was cancelled")
    button("Light"); button("Reload"); assert(reloads == 1 and Pod.GetTheme() == "light", "it doesn't change")
    Pod.SetTheme("dark"); ReloadUI = nil
    QCG:ToggleOptions(); assert(on("Maps"), "the settings don't open from The Pod's page")
    QCG:ToggleOptions(); assert(not on("Maps"), "the settings don't close")
    LEVEL = level; fire("PLAYER_LEVEL_UP", level); runTimers()
    io.write("guide setup: dungeons from ", best[1].name, " (level ", best[1].level, "), ", steps, " steps in the second; ", shown, " zones to level in; ",
        first.name, " for the completionist; ", low, " quests outlevelled at 25\n")
end

do -- how far a guide is: what is done of it moves from one side of the count to the other, and it ends full
    local level = LEVEL
    LEVEL = 60; fire("PLAYER_LEVEL_UP", 60); runTimers()
    local counted, elsewhere = 0, 0
    for _, key in ipairs({ "m1452", "m1423" }) do
        QCG:OpenGuide(key); QCG:GuidePlan(key, true); runTimers()
        local inZone, mine = {}, {}
        for _, qid in ipairs(QCG:GetGroups()[key].quests) do inZone[qid] = true end
        for _, x in ipairs(QCG:GuideSteps()) do if type(x.qid) == "number" then mine[#mine + 1] = x.qid end end
        for _ = 1, 400 do
            local x
            for _, y in ipairs(QCG:GuideSteps()) do if y.kind == "turnin" then x = y; break end end
            if not x then break end
            local done, total = QCG:GuideProgress(key)
            FLAGGED[x.qid] = true
            for i = #LOG, 1, -1 do if LOG[i] == x.qid then table.remove(LOG, i) end end
            fire("QUEST_TURNED_IN", x.qid); fire("QUEST_LOG_UPDATE"); runTimers()
            local now, all = QCG:GuideProgress(key)
            assert(now == done + 1, ("%s: %d done after handing in one of %d"):format(key, now, done))
            assert(all >= now and all >= total - 5, ("%s: %d quests in it, then %d"):format(key, total, all))
            counted, elsewhere = counted + 1, elsewhere + (inZone[x.qid] and 0 or 1)
        end
        local done, total, skipped = QCG:GuideProgress(key)
        assert(done == total and skipped == 0, ("%s: over at %d of %d"):format(key, done, total))
    end
    assert(elsewhere > 0, "no quest of another zone was counted")
    LEVEL = level; fire("PLAYER_LEVEL_UP", level); runTimers()
    io.write("progress: ", counted, " quests counted, ", elsewhere, " of them from other zones\n")
end

do -- the look: both sets of colours are whole, what is made has them, and every picture of ours that was used is there
    local Widget, n = QCG.UI.Widget, 0
    local dark = {}
    for name, c in pairs(Widget.COLORS) do dark[name] = { c[1], c[2], c[3] } end
    Widget.SetTheme("light")
    local other = 0
    for name, c in pairs(Widget.COLORS) do
        local was = assert(dark[name], "only in light: " .. name)
        if was[1] ~= c[1] or was[2] ~= c[2] or was[3] ~= c[3] then other = other + 1 end
    end
    assert(other > 10, "light is hardly another set of colours")
    Widget.SetTheme("dark")
    for name, c in pairs(Widget.COLORS) do local was = dark[name]; assert(was[1] == c[1] and was[2] == c[2] and was[3] == c[3], "not the colour it was: " .. name) end
    for path in pairs(pictures) do
        local addon, name = path:match("^Interface\\AddOns\\([^\\]+)\\(.+)$")
        if addon == "TheQuestPod" or addon == "ThePod" then
            name, n = name:gsub("\\", "/"):gsub("%.tga$", ""), n + 1
            local folder = addon == "ThePod" and (os.getenv("THE_POD") or "../the-pod") or "."
            local file = io.open(folder .. "/" .. name .. ".tga", "rb")
            assert(file, "no such picture: " .. path); file:close()
        end
    end
    assert(n > 10, "only " .. n .. " pictures were used")
    io.write("look: ", other, " colours differ in light, ", n, " pictures of ours, all there\n")
end
