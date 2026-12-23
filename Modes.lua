--[[ The kinds of guide. The completionist guide is the zone you picked, with every quest of it (Guide.lua). The
two here choose where to go themselves, one leg after another, and leave quests out:
  dungeon  the dungeons you ticked, the easiest first: all their quests with what comes before them, and other
           quests only where the way leads past them;
  level    the zone that gives the most experience an hour with quests, without those that take more time than
           they are worth.
A leg is a guide like a zone's, with a key of its own: "d" and the AreaID of a dungeon, or "l" and the UiMapID of a
zone ("m" and "z" are the completionist's). Both are made by the rules of every guide (OrderActions); what differs
is here, and no quest, zone or dungeon is named. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local F, FLAG = QCG.QuestFields, QCG.FLAG
local band = bit.band

QCG.MODES = { { value = "complete", text = "Completionist" }, { value = "dungeon", text = "Dungeon quests" }, { value = "level", text = "Levelling" } }

-- What the levelling guide reckons with: seconds, and experience as Classic gives it.
QCG.PACE = {
    speed = 7,         -- yards a second, running
    kill = 20,         -- to find, kill and recover from one mob of your level
    harder = 0.15,     -- that much longer for each level it is above yours
    drops = 2.5,       -- mobs killed for each item looted
    object = 12,       -- to find and use one object
    talk = 8,          -- to take a quest or hand one in
    unknown = 180,     -- to find out what a quest wants, or where, when that isn't known
    above = 3,         -- quests up to so many levels above yours
    worth = 0.7,       -- a quest stays when it gives at least this share of the guide's experience an hour
    start = 600,       -- a zone has to make up for this much: so one quest is no reason to go
    change = 1.3,      -- so many times better another zone has to be to leave this one before it is finished
    zones = 4,         -- so many zones are looked at closely
    levelYards = 10,   -- as LEVEL_YARDS: the order of the levels hardly matters here
}
local NEAR = 250 -- yards: other quests this close to a dungeon guide's stops are done along with it
local FAR = 20000

---------------------------------------------------------------------- which guide it is
function QCG:GuideMode() return self.db and self.db.guideMode or "complete" end
local MODE_OF = { d = "dungeon", l = "level" }
local function modeOf(key) return key and MODE_OF[key:sub(1, 1)] or "complete" end
local function idOf(key) return tonumber(key:sub(2)) end

-- The quests a dungeon's guide is for, by dungeon. Built once.
local ofDungeon
local function questsOf(area)
    if not ofDungeon then
        ofDungeon = {}
        for qid, q in pairs(QCG.Quests) do
            local inst = q[F.inst]
            if inst and band(q[F.flags] or 0, FLAG.UNAVAILABLE) == 0 then
                ofDungeon[inst] = ofDungeon[inst] or {}
                table.insert(ofDungeon[inst], qid)
            end
        end
        for _, list in pairs(ofDungeon) do table.sort(list) end
    end
    return ofDungeon[area] or {}
end

function QCG:DungeonName(area)
    local name = C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)
    return name or self.Dungeons[area] and self.Dungeons[area][1] or "Dungeon"
end

-- A dungeon quest shows whatever the dungeon and elite filters say: it was asked for by its dungeon.
local function wanted(qid)
    for _, cat in ipairs(QCG.CATEGORIES) do
        if cat.key ~= "dungeon" and cat.key ~= "raid" and cat.key ~= "elite" and not QCG.db.show[cat.key] and QCG:InCategory(qid, cat) then return false end
    end
    return true
end

-- What a leg is called and which quests it is for, as the groups of the quest list have it.
local legs = {}
local function legGroup(key)
    local g = legs[key]
    if g then return g end
    if modeOf(key) == "dungeon" then
        local area = idOf(key)
        if not QCG.Dungeons[area] then return end
        g = { key = key, name = QCG:DungeonName(area), quests = questsOf(area), counts = wanted }
    else
        local zone = QCG:GetGroups()["m" .. idOf(key)]
        if not zone then return end
        g = { key = key, name = zone.name, quests = zone.quests }
    end
    legs[key] = g
    return g
end
function QCG:GuideGroup(key)
    if not key then return end
    if modeOf(key) == "complete" then return self:GetGroups()[key] end
    return legGroup(key)
end

---------------------------------------------------------------------- where a quest takes place
local function spotAt(map, x, y)
    if not (map and x) then return end
    local cont, north, west = QCG:WorldPos(map, x, y)
    return cont and { map = map, x = x, y = y, cont = cont, north = north, west = west } or nil
end
local function apart(a, b) return QCG:Yards(a.cont, a.north, a.west, b.cont, b.north, b.west) or FAR end
local function way(a, b)
    if not (a and b and a.cont and b.cont) then return 0 end
    return QCG.TravelYards and QCG:TravelYards(a, b, FAR) or apart(a, b)
end

local giver, taker = {}, {} -- [quest] = spot, or false
local function giverOf(qid)
    if giver[qid] == nil then
        local _, _, map, x, y = QCG:StarterOf(qid)
        giver[qid] = spotAt(map, x, y) or false
    end
    return giver[qid] or nil
end
local function takerOf(qid)
    if taker[qid] == nil then taker[qid] = spotAt(QCG:EnderOf(qid)) or false end
    return taker[qid] or nil
end

-- A dungeon's entrance, as a spot; the first when there are several. `inside`: the dungeon behind it.
local doors = {}
local function doorOf(area)
    if doors[area] == nil then
        local d = QCG.Dungeons[area]
        local sp = d and spotAt(d[3], d[4], d[5])
        if sp then sp.inside = area end
        doors[area] = sp or false
    end
    return doors[area] or nil
end
-- Where a step without a place on any map is done, as far as that is in a dungeon.
function QCG:DoorFor(x)
    if x.errand then return end
    local inst = self:Get(x.qid, "inst")
    if not inst or x.kind ~= "do" and not (x.spot and x.spot.area) then return end
    local door = doorOf(inst)
    if not door then return end
    local sp = {}
    for k, v in pairs(door) do sp[k] = v end
    sp.label = x.spot and x.spot.label
    return sp
end

---------------------------------------------------------------------- what a guide takes in
local function harder(qid) return (QCG:Get(qid, "level") or 0) - (UnitLevel("player") or 1) end

-- A quest for one player that isn't too hard, for the levelling guide. What needs a group is slow.
local function soloable(qid)
    return not QCG:GroupKind(qid) and not QCG:Get(qid, "inst") and QCG:CategoryShown(qid) and harder(qid) <= QCG.PACE.above
end

-- The quests to hand in on each map. Built once.
local endingOn
local function handedInOn(map)
    if not endingOn then
        endingOn = {}
        for qid in pairs(QCG.Quests) do
            local m = QCG:EnderOf(qid)
            if m then
                endingOn[m] = endingOn[m] or {}
                table.insert(endingOn[m], qid)
            end
        end
        for _, list in pairs(endingOn) do table.sort(list) end
    end
    return endingOn[map] or {}
end

local function openTo(qid)
    local st = QCG:Status(qid)
    return st == "available" and not QCG:NameInLog(qid)
end

local RULES = {}
--[[ The rules of a leg, for BuildGuide:
allows(qid, reason)  whether a quest may be in it (reason: what it is needed for, or nil)
targets(key)         the quests it is for
more(key, in, open)  others that go with them: called again until it finds none. in[qid] = in the guide (true) or left
                     out (false); open(qid) = whether what comes before it is in the guide or done ]]--
RULES.level = {
    allows = function(qid) return soloable(qid) end,
    targets = function(key)
        local out = {}
        for _, qid in ipairs(legGroup(key).quests) do if soloable(qid) then out[#out + 1] = qid end end
        return out
    end,
    -- What takes place in the zone or ends there: errands and breadcrumbs into it, and what you carry.
    more = function(key, has, open)
        local out, map = {}, idOf(key)
        for _, list in ipairs({ QCG:QuestsTakingPlaceOn(map), handedInOn(map) }) do
            for _, qid in ipairs(list) do
                if has[qid] == nil and soloable(qid) and (QCG:Status(qid) == "active" or giverOf(qid) and takerOf(qid)
                    and (openTo(qid) or QCG:Status(qid) == "locked" and open(qid))) then out[#out + 1] = qid end
            end
        end
        return out
    end,
}

-- Whether something is close to one of the places the guide goes to.
local function close(sp, places)
    if not (sp and sp.cont) then return false end
    for _, p in ipairs(places) do if p.cont == sp.cont and apart(p, sp) <= NEAR then return true end end
    return false
end
RULES.dungeon = {
    allows = function() return true end, -- it is in a chain that leads to a dungeon quest, or on the way
    targets = function(key)
        local out = {}
        for _, qid in ipairs(legGroup(key).quests) do if wanted(qid) then out[#out + 1] = qid end end
        return out
    end,
    more = function(key, has, open)
        local out, places = {}, { doorOf(idOf(key)) }
        for qid, on in pairs(has) do
            if on then
                local from, to = giverOf(qid), takerOf(qid)
                places[#places + 1] = from
                places[#places + 1] = to
                for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
                    local best, bestD
                    for _, sp in ipairs(t.spots) do
                        local d = from and apart(from, sp) or 0
                        if not best or d < bestD then best, bestD = sp, d end
                    end
                    places[#places + 1] = best
                end
            end
        end
        for qid in pairs(QCG.Quests) do
            if has[qid] == nil and close(giverOf(qid), places) and close(takerOf(qid), places) and not QCG:Get(qid, "inst")
                and QCG:GroupKind(qid) ~= "dungeon" and QCG:GroupKind(qid) ~= "raid" and QCG:CategoryShown(qid) and harder(qid) <= QCG.PACE.above
                and (openTo(qid) or QCG:Status(qid) == "locked" and open(qid)) then
                local all = true
                for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
                    local one = #t.spots == 0
                    for _, sp in ipairs(t.spots) do if close(sp, places) then one = true; break end end
                    all = all and one
                end
                if all then out[#out + 1] = qid end
            end
        end
        table.sort(out)
        return out
    end,
}

-- The rules for a guide; nil for the completionist's, which takes everything.
function QCG:GuideRules(key) return RULES[modeOf(key)] end
-- The map of a zone's guide.
function QCG:GuideMap(key)
    local kind = key and key:sub(1, 1)
    return (kind == "m" or kind == "l") and idOf(key) or nil
end

---------------------------------------------------------------------- experience and time
-- What a quest gives at your level: all of it up to five levels above it, then a fifth less a level.
local function share(qid)
    local over = -harder(qid)
    return over <= 5 and 1 or over >= 10 and 0.1 or 1 - 0.2 * (over - 5)
end
function QCG:QuestXP(qid) return (self:Get(qid, "xp") or 0) * share(qid) end

-- Seconds a step takes once you are there, and the experience it gives.
local function effort(x)
    local P, qid = QCG.PACE, x.qid
    if x.kind == "turnin" then return P.talk, QCG:QuestXP(qid) end
    local t = x.kind == "do" and x.target or x.starter
    if not t then return P.talk, 0 end
    local n = math.max(1, (t.count or 1) - (x.kind == "do" and t.item and QCG:ItemCount(t.item) or 0))
    local kills = t.verb == "kill" and n or 0
    if t.verb == "use" then return n * P.object, 0 end
    if t.verb == "go" then return P.talk, 0 end
    if kills == 0 then
        local mobs, others = 0, 0
        for _, e in ipairs(t.ents or {}) do if e[1] == "n" and not QCG:HandsOut(e[2]) then mobs = mobs + 1 else others = others + 1 end end
        if mobs == 0 and others == 0 then return #t.spots == 0 and t.item and P.talk or P.unknown, 0 end
        if others > 0 then return n * P.object, 0 end
        kills = n * P.drops
    end
    local lvl = QCG:Get(qid, "level") or 1
    return kills * P.kill * (1 + P.harder * math.max(0, harder(qid))), kills * (45 + 5 * lvl) * share(qid) * (#t.spots > 0 and 1 or 0)
        , #t.spots == 0
end

function QCG:StepEffort(x) return effort(x) end -- for tools/test/modes.lua

--[[ Which quests of a route to leave out because they take more time than they are worth. steps: the route; from:
where it starts; needs[qid]: the quests that must be done before one. Whatever goes takes along what needs it.
What is weighed is each quest by itself with those, and all that have something to do at the same out-of-the-way
place. The worst goes, until all that is left is worth it. Returns { [quest] = true }, and the experience and the
seconds of what is left. ]]--
local APART = 600 -- yards: a longer way than this between two steps is a trip
function QCG:TrimRoute(steps, from, needs, breathe)
    local P, FIRST = self.PACE, { spot = from }
    local before, after, cost, gain, mine, left = {}, {}, {}, {}, {}, {}
    local quests, needing = {}, {}
    local seconds, xp, prev = 0, 0, FIRST
    for _, x in ipairs(steps) do
        local s, e, nowhere = effort(x)
        if nowhere then s = s + P.unknown end
        cost[x], gain[x] = s, e
        seconds, xp = seconds + s + way(prev.spot, x.spot) / P.speed, xp + e
        before[x], after[prev] = prev, x
        prev = x
        if not mine[x.qid] then mine[x.qid] = {}; quests[#quests + 1] = x.qid end
        table.insert(mine[x.qid], x)
    end
    for _, qid in ipairs(quests) do
        for _, p in ipairs(needs[qid] or {}) do
            needing[p] = needing[p] or {}
            table.insert(needing[p], qid)
        end
    end
    local function with(qid, set)
        if set[qid] or left[qid] or not mine[qid] then return set end
        set[qid] = true
        for _, id in ipairs(needing[qid] or {}) do with(id, set) end
        return set
    end
    -- What leaving a set of quests out saves, and what it costs.
    local function saving(set)
        local s, e = 0, 0
        for qid in pairs(set) do
            for _, x in ipairs(mine[qid]) do
                s, e = s + cost[x], e + gain[x]
                if not set[before[x].qid or 0] then -- the first of a run of them
                    local last = x
                    s = s + way(before[x].spot, x.spot) / P.speed
                    while after[last] and set[after[last].qid] do
                        s = s + way(last.spot, after[last].spot) / P.speed
                        last = after[last]
                    end
                    if after[last] then
                        s = s + (way(last.spot, after[last].spot) - way(before[x].spot, after[last].spot)) / P.speed
                    end
                end
            end
        end
        return math.max(s, 1), e
    end
    while true do
        local worst, worstRate, wS, wE
        local function weigh(set)
            if not next(set) then return end
            local s, e = saving(set)
            if not worst or e / s < worstRate then worst, worstRate, wS, wE = set, e / s, s, e end
            if breathe then breathe() end
        end
        for _, qid in ipairs(quests) do if not left[qid] then weigh(with(qid, {})) end end
        local x, set, trips = after[FIRST], {}, 0
        while x do
            if way(before[x].spot, x.spot) > APART then weigh(set); set, trips = {}, trips + 1 end
            with(x.qid, set)
            x = after[x]
        end
        weigh(set)
        if not worst or seconds <= 0 or worstRate >= P.worth * xp / seconds then break end
        seconds, xp = seconds - wS, xp - wE
        for qid in pairs(worst) do
            left[qid] = true
            for _, y in ipairs(mine[qid]) do
                after[before[y]] = after[y]
                if after[y] then before[after[y]] = before[y] end
            end
        end
    end
    return left, xp, seconds
end

---------------------------------------------------------------------- the next leg
-- The level a dungeon is for: when half its quests can be taken and are no more than a little harder than you.
-- It comes up again for those that ask for more. Nil when it has none for you. Second: how hard they are.
local ALLOWED = { other = true, unavailable = true, unknown = true, offseason = true, noskill = true, missed = true }
local function forLevel(area)
    local asks, levels = {}, {}
    for _, qid in ipairs(questsOf(area)) do
        if not ALLOWED[QCG:Status(qid)] and wanted(qid) or QCG:Status(qid) == "done" then
            asks[#asks + 1] = QCG:Get(qid, "req") or 0
            levels[#levels + 1] = QCG:Get(qid, "level") or 0
        end
    end
    if #asks == 0 then return end
    table.sort(asks)
    table.sort(levels)
    local ask, level = asks[math.ceil(#asks / 2)], levels[math.ceil(#levels / 2)]
    return math.max(ask, level - 2), level
end

-- The dungeons that have quests for you, easiest first: { { area, name, raid, level, quests, done, chosen } }.
-- Dungeons are in unless you untick them, raids once you tick them.
function QCG:DungeonList()
    local out, ticks = {}, self.db.dungeons or {}
    for area, d in pairs(self.Dungeons) do
        local level, middle = forLevel(area)
        if level then
            local quests, done = 0, 0
            for _, qid in ipairs(questsOf(area)) do
                local st = self:Status(qid)
                if st == "done" or not ALLOWED[st] and wanted(qid) then
                    quests = quests + 1
                    if st == "done" then done = done + 1 end
                end
            end
            local chosen = ticks[area]
            if chosen == nil then chosen = not d[2] end
            out[#out + 1] = { area = area, name = self:DungeonName(area), raid = d[2], level = level, middle = middle, quests = quests, done = done, chosen = chosen }
        end
    end
    table.sort(out, function(a, b)
        if a.raid ~= b.raid then return not a.raid end
        if a.level ~= b.level then return a.level < b.level end
        if a.middle ~= b.middle then return a.middle < b.middle end
        return a.name < b.name
    end)
    return out
end
function QCG:ChooseDungeon(area, on)
    self.db.dungeons = self.db.dungeons or {}
    self.db.dungeons[area] = on and true or false
    self:Invalidate()
end

local handedIn = 0 -- how many quests you handed in since you logged in
local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_TURNED_IN")
events:SetScript("OnEvent", function() handedIn = handedIn + 1 end)

-- What the choice of a leg depends on. `state`: also on what you have done.
local function signature(state)
    local parts = { QCG:GuideMode(), UnitLevel("player") or 0 }
    for _, cat in ipairs(QCG.CATEGORIES) do parts[#parts + 1] = QCG.db.show[cat.key] and 1 or 0 end
    if QCG:GuideMode() == "dungeon" then
        for _, d in ipairs(QCG:DungeonList()) do parts[#parts + 1] = d.chosen and d.area or "" end
    end
    if state then parts[#parts + 1] = handedIn; parts[#parts + 1] = QCG:LogCount() end
    return table.concat(parts, ",")
end

local chosenFor, nothingFor -- the signatures the leg was chosen for, and for which there was none
local waiting -- in words, why there is no leg
local looking -- the search going on
local function go(key, why)
    if key then
        nothingFor, waiting = nil, nil
        chosenFor = signature()
    else
        nothingFor, waiting = signature(true), why
    end
    if key ~= QCG.db.guideZone then
        if key then QCG:ForgetRoute(key) end -- one from an earlier time there started somewhere else
        QCG.db.guideZone = key
        if QCG.GuideMoved then QCG:GuideMoved() end
    end
    QCG:Invalidate()
end
function QCG:LegState() return looking and "Looking for the quickest zone" or waiting end

local function hasSteps(key) return #QCG:BuildGuide(key, nil, nil, "list") > 0 end

local function nextDungeon()
    local level, later, any = UnitLevel("player") or 1, nil, false
    for _, d in ipairs(QCG:DungeonList()) do
        if d.chosen then
            any = true
            if d.level > level then later = later or d
            elseif d.done < d.quests and hasSteps("d" .. d.area) then return go("d" .. d.area) end
        end
    end
    go(nil, later and string.format("Next is %s, at level %d", later.name, later.level)
        or any and "Every quest of the dungeons you picked is done, or can't be done now" or "Tick a dungeon in the quest list: /qcg")
end

-- The experience a second of a zone's quests, by a rule of thumb: the quests you could take there now.
local function promise(zone, here)
    local P, xp, seconds, near = QCG.PACE, 0, QCG.PACE.start, nil
    for _, qid in ipairs(zone.quests) do
        local st = QCG:Status(qid)
        if (st == "available" or st == "active" or st == "locked" and QCG:CanStillDo(qid)) and soloable(qid) and not QCG:IsSkipped(qid) then
            local from = st == "active" and takerOf(qid) or giverOf(qid)
            if from and here.cont and st ~= "locked" then
                local d = way(here, from)
                if not near or d < near then near = d end
            end
            local s, e = 2 * P.talk + 60, QCG:QuestXP(qid)
            for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
                local s2, e2 = effort({ kind = "do", qid = qid, target = t })
                s, e = s + s2 + 20, e + e2
            end
            local likely = st == "locked" and 0.5 or 1
            seconds, xp = seconds + s * likely, xp + e * likely
        end
    end
    if not near then return end
    return xp / (seconds + near / P.speed)
end

-- The zone where quests give the most experience for the time they take, the way there included.
local SLICE = 6 -- milliseconds a frame
local function clock() return debugprofilestop and debugprofilestop() or 0 end
local finished = {} -- [leg] = the signature it had nothing to do with
local function bestZone()
    if looking then return end
    local current, till = QCG.db.guideZone, 0
    local function breathe() if clock() > till then coroutine.yield() end end
    local function search()
        local here, list = {}, {}
        here.cont, here.north, here.west = QCG:PlayerWorldPos()
        if not here.cont then here = {} end
        for key, zone in pairs(QCG:GetGroups()) do
            if key:sub(1, 1) == "m" then
                local rate = promise(zone, here)
                if rate and rate > 0 then list[#list + 1] = { key = "l" .. key:sub(2), rate = rate } end
                breathe()
            end
        end
        table.sort(list, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.key < b.key end)
        local best, bestRate, seen
        local function look(key)
            if finished[key] == signature(true) then return end
            local steps, _, pace = QCG:BuildGuide(key, nil, nil, { trial = true, breathe = breathe })
            local rate = #steps > 0 and pace and pace.xp > 0 and pace.xp / (pace.seconds + QCG.PACE.start) or nil
            if rate and key == current then rate = rate * QCG.PACE.change end
            if rate and (not best or rate > bestRate) then best, bestRate = key, rate end
        end
        for i = 1, #list do
            if i > QCG.PACE.zones and best then break end
            look(list[i].key)
            seen = seen or list[i].key == current
        end
        if current and not seen and modeOf(current) == "level" and legGroup(current) then look(current) end
        return best
    end
    local run = coroutine.create(search)
    looking = run
    local function goOn()
        if looking ~= run then return end
        if QCG:GuideMode() ~= "level" then looking = nil; return end
        till = clock() + SLICE
        local ok, best = coroutine.resume(run)
        if not ok then looking = nil; error(best, 0) end
        if coroutine.status(run) ~= "dead" then C_Timer.After(0, goOn); return end
        looking = nil
        go(best, not best and "No quests left for your level. Try again a level up, or with more kinds of quests in the filters" or nil)
    end
    C_Timer.After(0, goOn)
end

-- Chooses the next leg when there is none, this one is finished, or something changed that matters for it.
function QCG:CheckLeg()
    local mode = self:GuideMode()
    if mode == "complete" or looking then return end
    local key = self.db.guideZone
    if modeOf(key) ~= mode then key = nil; self.db.guideZone = nil end
    local over = not key or not legGroup(key)
    if not over and chosenFor and chosenFor ~= signature() then
        over = mode == "level"
        for _, d in ipairs(mode == "dungeon" and self:DungeonList() or {}) do over = over or key == "d" .. d.area and not d.chosen end
        if not over then chosenFor = signature() end
    end
    chosenFor = chosenFor or signature()
    if key and legGroup(key) and #self:GuideSteps() == 0 then over, finished[key] = true, signature(true) end
    if mode == "level" and (UnitLevel("player") or 1) >= (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60) then
        if key or not waiting then go(nil, "You are at the highest level. The completionist guide has the rest") end
        return
    end
    if not over or nothingFor == signature(true) then return end
    if mode == "dungeon" then nextDungeon() else bestZone() end
end

-- Goes over to another kind of guide. Nothing is kept of how far it was: it starts from your quests as they are now,
-- the completionist's with the zone picked in the quest list (or the one you are in), the others where they choose.
function QCG:SetGuideMode(mode)
    local db = self.db
    if mode == self:GuideMode() then return end
    db.guideZones = nil -- what an earlier version kept
    db.guideMode, db.guideZone = mode ~= "complete" and mode or nil, mode == "complete" and self:PickedZoneKey() or nil
    chosenFor, nothingFor, waiting, looking = nil, nil, nil, nil
    self:Invalidate()
    if self.GuideMoved then self:GuideMoved() end
end

-- The guide for a dungeon picked in the quest list, whatever its turn.
function QCG:GoToDungeon(area)
    if not self.Dungeons[area] then return false end
    self:ChooseDungeon(area, true)
    go("d" .. area)
    return true
end

QCG:OnRefresh(function() QCG:CheckLeg() end)
