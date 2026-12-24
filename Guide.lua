--[[ The completion guide for the zone or dungeon picked in the quest list. It lists, in order,
every quest there you have not done, plus the quests that must come first wherever they are:
prerequisites earlier in a chain and breadcrumbs that lead in from other zones. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local F = QCG.QuestFields
local Widget = QCG.UI.Widget
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local WIDTH, HEIGHT = 400, 560
local EDGE = SPACE.s12 -- the margin round the steps
local TABS = SPACE.s32 -- the row of tabs at the top, one for each guide that is open
local HEAD, BAR_ROOM = TABS + SPACE.s32, SPACE.s12 -- with the row under it, and what the progress bar adds
local TITLE = HEAD + BAR_ROOM -- without it when there is no bar: see setTitle
local TOP = TITLE + EDGE -- the title bar, and the room under it
local PANE = WIDTH - 2 * EDGE

local FAR = 20000 -- yards: another continent, or no known place

local SKIP = { done = true, other = true, unavailable = true, unknown = true, missed = true,
    lowlevel = true, noskill = true, needs = true, offseason = true }

-- What Modes.lua, a new file, does better once the game has been restarted.
QCG.GuideMode = QCG.GuideMode or function() return "complete" end
QCG.GuideMap = QCG.GuideMap or function(_, key) return tonumber((key or ""):match("^m(%d+)$")) end
QCG.GuideGroup = QCG.GuideGroup or function(_, key) return QCG:GetGroups()[key] end

local savedLeft -- further down: what the levelling guide left out of a zone

---------------------------------------------------------------------- building a guide
local function giverKey(qid)
    local kind, id = QCG:StarterOf(qid)
    return kind and (kind .. (id or 0)) or ""
end

-- Turn-in NPC or object location: uiMapID, x, y, area, name, and "npc" or "obj".
function QCG:EnderOf(qid)
    local q = QCG.Quests[qid]
    if not q then return end
    local who, m, px, py, zone = self:FirstNpc(q[F.en_npc], true)
    if who then return m, px, py, zone, self:NpcName(who), "npc" end
    for _, id in ipairs(q[F.en_obj] or {}) do
        local map, x, y, area = self:SpawnOf("obj", id)
        if map or area then return map, x, y, area, self:ObjectName(id), "obj" end
    end
    local npc = q[F.en_npc] and q[F.en_npc][1]
    if npc then return nil, nil, nil, nil, self:NpcName(npc), "npc" end
end

-- Quests that take place on a map, whatever zone they're listed under: their objectives are there, or, with
-- nothing to do, the one who gives it and the one who takes it. Only objectives tied to a few maps count.
-- Built once.
local takingPlaceOn
function QCG:QuestsTakingPlaceOn(map)
    if not takingPlaceOn then
        takingPlaceOn = {}
        local A2M = self.AreaToMap
        local function mapsOf(kind, id, into)
            local rec = (kind == "n" and self.Npcs or self.Objects)[id]
            for area in pairs(rec and rec[kind == "n" and 3 or 2] or {}) do
                local m = A2M[area]
                if m then into[m] = true end
            end
        end
        for qid, q in pairs(self.Quests) do
            local maps = {}
            local kill, items, objs = q[F.obj_kill], q[F.obj_item], q[F.obj_obj]
            for i = 1, #(kill or {}), 2 do mapsOf("n", kill[i], maps) end
            for i = 2, #(q[F.obj_go] or {}), 3 do
                local m = A2M[q[F.obj_go][i]]
                if m then maps[m] = true end
            end
            for i = 1, #(objs or {}), 2 do mapsOf("o", objs[i], maps) end
            for i = 1, #(items or {}), 2 do
                local item = self.Items[items[i]]
                for n, id in ipairs(item and item[2] or {}) do if n <= 6 then mapsOf("n", id, maps) end end
                for n, id in ipairs(item and item[3] or {}) do if n <= 6 then mapsOf("o", id, maps) end end
            end
            local fetch = self:Fetch(qid)
            for _, e in ipairs(fetch and fetch.ents or {}) do mapsOf(e[1], e[2], maps) end
            if not (kill or items or objs or q[F.obj_go]) then
                local _, _, from = self:StarterOf(qid)
                if from and from == self:EnderOf(qid) then maps[from] = true end
            end
            local n = 0
            for _ in pairs(maps) do n = n + 1 end
            if n <= 2 then
                for m in pairs(maps) do
                    takingPlaceOn[m] = takingPlaceOn[m] or {}
                    table.insert(takingPlaceOn[m], qid)
                end
            end
        end
        for _, list in pairs(takingPlaceOn) do table.sort(list) end
    end
    return takingPlaceOn[map] or {}
end

-- Both the giver and the hand-in have a known place, and neither is only an enemy-faction NPC.
local function canVisit(qid)
    local _, _, startMap = QCG:StarterOf(qid)
    if not (startMap and QCG:EnderOf(qid)) then return false end
    for _, field in ipairs({ F.st_npc, F.en_npc }) do
        local ids = QCG.Quests[qid][field] or {}
        local met = #ids == 0
        for _, id in ipairs(ids) do met = met or QCG:CanMeet(id) end
        if not met then return false end
    end
    return true
end

-- How many more quests are lost by not doing this one: those that can't be reached another way.
local function onlyThrough(qid)
    local lost, n = { [qid] = true }, 0
    local function follow(id)
        for _, u in ipairs(QCG:Get(id, "unlocks") or {}) do
            local st = QCG:Status(u)
            if not lost[u] and st ~= "other" and st ~= "unavailable" then
                local other = false -- one of several ways to it
                local all = false
                for _, p in ipairs(QCG:Get(u, "pre_all") or {}) do all = all or lost[p] end
                for _, p in ipairs(QCG:Get(u, "pre_any") or {}) do other = other or not lost[p] and QCG:CanStillDo(p) end
                if all or not other then lost[u] = true; n = n + 1; follow(u) end
            end
        end
    end
    follow(qid)
    return n
end

-- Which of the quests that close each other the route takes: the one you picked, else the one you have,
-- else the one the route had already, the one fewest quests are lost by, one in this zone, the nearest.
local leaning = {}
local function preferred(qid, rivals, inGroup)
    local cont, north, west = QCG:PlayerWorldPos()
    local list = { qid }
    for _, id in ipairs(rivals) do list[#list + 1] = id end
    local best, bestRank
    for _, id in ipairs(list) do
        local _, _, map, x, y = QCG:StarterOf(id)
        local away
        if map and cont then
            local c, n, w = QCG:WorldPos(map, x, y)
            away = c and QCG:Yards(cont, north, west, c, n, w)
        end
        local rank = { QCG:IsPicked(id) and 1 or 0, QCG:Status(id) == "active" and 1 or 0, leaning[id] and 1 or 0,
            QCG:Status(id) == "available" and 1 or 0, onlyThrough(id), inGroup[id] and 1 or 0, -(away or FAR), -id }
        local better = not best
        for i = 1, #rank do
            if better or rank[i] ~= bestRank[i] then better = better or rank[i] > bestRank[i]; break end
        end
        if better then best, bestRank = id, rank end
    end
    for _, id in ipairs(list) do leaning[id] = nil end
    leaning[best] = true
    return best
end

-- The ordered steps for a zone group. Of quests that close each other, one is in it: see preferred.
-- What a quest would close for good is done before it, and the quest waits when that can't be yet.
-- `from`: the spot the route starts at. `order`: the order to keep if it still has every step (see keepOrder).
-- `how`: "list" for only the steps, in no order; or, to take the time to find a better route, { rounds =
-- how often to try again, breathe = a function called all the while } (see think). With `trial` it only looks
-- what the guide would be like (Modes.lua).
-- Returns the steps, whether that is the order given, and for a levelling guide its experience and seconds.
function QCG:BuildGuide(key, from, order, how)
    local group = self:GuideGroup(key)
    if not group then return {} end
    local rules = self.GuideRules and self:GuideRules(key) -- nil for the completionist's guide: it takes everything
    local options = type(how) == "table" and how or {}
    -- What the levelling guide left out stays out until the guide is made anew.
    local left = rules and (how == "list" or order or options.rounds) and savedLeft(key) or nil
    local inGroup = {}
    for _, qid in ipairs(group.quests) do inGroup[qid] = true end

    -- deps[qid]: quests to hand in before taking it. deps.taken[qid]: the quests that must be in the log
    -- to take it. deps.finish[qid]: quests to hand in before handing it in.
    local chosen, why, deps = {}, {}, { taken = {}, finish = {} }
    local unfinished = {} -- in the log, but not to be handed in yet: that would close one you can't do yet
    local zone = not rules and key:sub(1, 1) == "m"
    -- `always`: also when its kind is switched off, for what you have or picked, or what would be lost for good.
    local function want(qid, reason, always)
        if chosen[qid] ~= nil then return chosen[qid] end
        if rules then
            if left and left[qid] then return false end
            if not rules.allows(qid) then return false end
        elseif self:Status(qid) ~= "active" and (not always and not self:CategoryShown(qid)
            or zone and self:OnlyInside(qid)) then return false end -- a zone's guide sends nobody into a dungeon to pick a quest up
        if SKIP[(self:Status(qid))] or self:IsSkipped(qid) then chosen[qid] = false; return false end
        chosen[qid] = true
        why[qid] = reason
        local q = self.Quests[qid]
        local d = {}
        deps[qid] = d
        local name = self:Name(qid)
        -- A quest whose prerequisite can't be done yet can't be done either: leave it out.
        local function drop() chosen[qid] = false; deps[qid] = nil; return false end
        for _, p in ipairs(q[F.pre_all] or {}) do
            if want(p, "Needed for " .. name) and not unfinished[p] then d[#d + 1] = p
            elseif not self:Meets(qid, p) then return drop() end
        end
        for _, p in ipairs({ q[F.parent] or false, q[F.after] or false }) do
            if p and not (self:IsInLog(p) or p == q[F.after] and self:IsCompleted(p)) then
                if not want(p, "Needed for " .. name) then return drop() end
            elseif p and p == q[F.parent] then
                want(p, "Needed for " .. name)
            end
            if p and chosen[p] then
                deps.taken[qid] = deps.taken[qid] or {}
                table.insert(deps.taken[qid], p)
            end
        end
        local off = q[F.off_by]
        if off and self:IsInLog(off) and self:Status(qid) ~= "active" then
            if want(off, "Hand in before " .. name) and not unfinished[off] then d[#d + 1] = off else return drop() end
        end
        local any = q[F.pre_any]
        if any and #any > 0 then
            local met = false
            for _, p in ipairs(any) do if self:IsCompleted(p) then met = true; break end end
            if not met then
                -- One of them is enough: the one you picked, else one in this zone, else the first that can be done.
                local pick, rank
                for _, p in ipairs(any) do
                    local r = self:IsPicked(p) and 3 or inGroup[p] and 2 or 1
                    if not SKIP[(self:Status(p))] and not self:IsSkipped(p) and (not pick or r > rank) then pick, rank = p, r end
                end
                if pick and want(pick, "Needed for " .. name) and not unfinished[pick] then d[#d + 1] = pick else return drop() end
            end
        end
        -- What this quest closes (a breadcrumb into it, an earlier errand) has to be done first, or it is lost.
        if not rules and self:Status(qid) ~= "active" and not self:IsFailed(qid) then
            for _, b in ipairs(self:DoBefore(qid)) do
                local crumb = self:Get(b, "bc_for") == qid
                if want(b, crumb and "Breadcrumb to " .. name or "Closed by " .. name, true) then d[#d + 1] = b
                elseif self:CanStillDo(b) then return drop() end
            end
        end
        -- What is only given while you have this one has to be done before this is handed in.
        for _, b in ipairs(rules and {} or self:FinishBefore(qid)) do
            if want(b, "Only while you have " .. name, true) then
                deps.finish[qid] = deps.finish[qid] or {}
                table.insert(deps.finish[qid], b)
            elseif self:CanStillDo(b) then
                if self:Status(qid) ~= "active" then return drop() end
                unfinished[qid] = true
            end
        end
        return true
    end

    local targets = rules and rules.targets(key) or {}
    for _, qid in ipairs(rules and {} or group.quests) do
        if self:CategoryShown(qid) and not self:OutLevelled(qid) then targets[#targets + 1] = qid end
    end
    table.sort(targets, function(a, b)
        local la, lb = self:Get(a, "level") or 0, self:Get(b, "level") or 0
        if la ~= lb then return la < lb end
        return a < b
    end)
    for _, qid in ipairs(targets) do
        -- A quest you have or picked in place of this one belongs in this guide too, wherever it is from.
        for _, other in ipairs(self:RivalsOf(qid)) do
            if self:Status(other) == "active" or self:IsFailed(other) or self:IsPicked(other) and self:CanStillDo(qid) then
                want(other, "Your choice", true)
            end
        end
        want(qid, nil)
    end
    -- Quests listed elsewhere, or under a class or a profession, that take place here: those you have or can
    -- take, and those that will open up by what is in the guide already.
    local map = key:sub(1, 1) == "m" and tonumber(key:sub(2)) or nil
    local function opensUp(qid)
        local q = self.Quests[qid]
        for _, p in ipairs(q[F.pre_all] or {}) do
            if not (chosen[p] or self:Meets(qid, p)) then return false end
        end
        for _, p in ipairs({ q[F.parent] or false, q[F.after] or false }) do
            if p and not (chosen[p] or self:IsInLog(p) or self:IsCompleted(p)) then return false end
        end
        local any = q[F.pre_any] or {}
        for _, p in ipairs(any) do if chosen[p] or self:IsCompleted(p) then return true end end
        return #any == 0
    end
    local more = map ~= nil
    while more do
        more = false
        for _, qid in ipairs(self:QuestsTakingPlaceOn(map)) do
            local st = self:Status(qid)
            if not inGroup[qid] and chosen[qid] == nil and self:CategoryShown(qid) and not self:OutLevelled(qid)
                and (st == "active" or self:IsFailed(qid) or canVisit(qid) and (st == "available" or st == "locked" and opensUp(qid)))
                and want(qid, "Takes place in this zone") then more = true end
        end
    end
    more = rules ~= nil
    while more do
        more = false
        for _, qid in ipairs(rules.more(key, chosen, opensUp)) do more = want(qid, "Close to the way") or more end
    end
    for _, qid in ipairs(self:PickedIn(key)) do want(qid, "Your choice", true) end

    -- Of quests that close each other only one can be done: the others are closed by it.
    local closed, all = {}, {}
    for qid, on in pairs(chosen) do if on then all[#all + 1] = qid end end
    table.sort(all)
    for _, qid in ipairs(all) do
        while not closed[qid] do
            local open = {}
            for _, other in ipairs(self:RivalsOf(qid)) do
                if chosen[other] and not closed[other] then open[#open + 1] = other end
            end
            if #open == 0 then break end
            local best = preferred(qid, open, inGroup)
            for _, other in ipairs(self:RivalsOf(best)) do
                if chosen[other] then closed[other] = closed[other] or best end
            end
        end
    end

    -- What needs a closed quest goes too, unless another of its "any one of these" is still in.
    local again = true
    while again do
        again = false
        for qid, on in pairs(chosen) do
            local q = self.Quests[qid]
            if on and not closed[qid] then
                local by
                for _, p in ipairs(q[F.pre_all] or {}) do by = by or closed[p] end
                for _, p in ipairs(deps.taken[qid] or {}) do by = by or closed[p] end
                local d = deps[qid]
                for i = #d, 1, -1 do
                    if closed[d[i]] then
                        local other
                        for _, p in ipairs(q[F.pre_any] or {}) do
                            if p == d[i] then other = other or false end
                            if chosen[p] and not closed[p] then other = p end
                        end
                        if other then d[i] = other
                        elseif other == false then by = by or closed[d[i]]
                        else
                            -- Not needed, but to be done before this one: then so is what is done instead of it.
                            local instead = closed[d[i]]
                            while instead and closed[instead] do instead = closed[instead] end
                            if instead and instead ~= qid then d[i] = instead else table.remove(d, i) end
                        end
                    end
                end
                if by then closed[qid] = by; again = true end
            end
        end
    end

    local plan = {}
    for qid, on in pairs(chosen) do
        if on and not closed[qid] then plan[#plan + 1] = qid end
    end
    -- A quest that isn't given while you have another one waits until that is handed in.
    local function reaches(a, b, seen) -- whether b comes before a
        if a == b then return true end
        if seen[a] then return false end
        seen[a] = true
        for _, list in ipairs({ deps[a] or {}, deps.taken[a] or {}, deps.finish[a] or {} }) do
            for _, p in ipairs(list) do if reaches(p, b, seen) then return true end end
        end
        return false
    end
    table.sort(plan)
    local needs = {} -- for the levelling guide: what can't be done without what
    for _, qid in ipairs(rules and plan or {}) do
        needs[qid] = { unpack(deps[qid]) }
        for _, p in ipairs(deps.taken[qid] or {}) do table.insert(needs[qid], p) end
    end
    -- A guide that doesn't go out of its way for what a quest closes still does it first when it is in.
    for _, qid in ipairs(rules and plan or {}) do
        for _, b in ipairs(self:DoBefore(qid)) do
            if chosen[b] and not closed[b] and self:Status(qid) ~= "active" and not reaches(b, qid, {}) then table.insert(deps[qid], b) end
        end
        for _, b in ipairs(self:FinishBefore(qid)) do
            if chosen[b] and not closed[b] and not reaches(b, qid, {}) then
                deps.finish[qid] = deps.finish[qid] or {}
                table.insert(deps.finish[qid], b)
            end
        end
    end
    for _, qid in ipairs(plan) do
        local off = self:Get(qid, "off_by")
        if off and chosen[off] and not closed[off] and not unfinished[off] and self:Status(qid) ~= "active"
            and not reaches(off, qid, {}) then table.insert(deps[qid], off) end
    end
    local id = tonumber(key:sub(2))
    if rules then map = self:GuideMap(key) end
    local home = map or id > 0 or nil -- a zone's map, or a dungeon; not a class or a profession
    local begun = self:GuideBegun(key)
    local o = { from = from, home = home, begun = begun and home == map,
        errands = rules and rules.errands and rules.errands(key, chosen) or self.ErrandsIn and self:ErrandsIn(key),
        prepare = not begun and self.AuctionStep ~= nil and self:Option("auction"),
        list = how == "list", think = options.rounds and how, breathe = options.breathe,
        doors = rules ~= nil, dungeon = rules and home == true and id or nil }
    local steps = self:OrderActions(plan, deps, why, inGroup, unfinished, o)
    if how == "list" then return steps end
    if rules and map and not left then -- a levelling guide: without what isn't worth its time
        local start = from or {}
        if not from then start.cont, start.north, start.west = self:PlayerWorldPos() end
        local out, xp, seconds = self:TrimRoute(steps, start, needs, options.breathe)
        if next(out) then
            local rest = {}
            for _, qid in ipairs(plan) do if not out[qid] then rest[#rest + 1] = qid end end
            steps = self:OrderActions(rest, deps, why, inGroup, unfinished, o)
        end
        if options.trial then return steps, nil, { xp = xp, seconds = seconds } end
        savedLeft(key, out)
    end
    local kept = order and QCG.KeepOrder(steps, order)
    if left and order and not kept then return self:BuildGuide(key, from) end -- made anew
    steps = self:KeepStepOrder(kept or steps, deps)

    return steps, kept ~= nil
end

---------------------------------------------------------------------- places
-- A spot: { map, x, y, cont, north, west, label }.
local function spot(map, x, y, label)
    if not (map and x and y) then return label and { label = label } or nil end
    local cont, north, west = QCG:WorldPos(map, x, y)
    return { map = map, x = x, y = y, cont = cont, north = north, west = west, label = label }
end

local function distance(a, b)
    if not (a and b and a.cont and b.cont) then return nil end
    return QCG:Yards(a.cont, a.north, a.west, b.cont, b.north, b.west)
end

-- The spawn of an NPC or object nearest to a spot (or its first spawn).
local function nearestSpawn(kind, id, near)
    local rec = (kind == "npc" and QCG.Npcs or QCG.Objects)[id]
    local spawns = rec and rec[kind == "npc" and 3 or 2]
    if not spawns then return end
    local best, bestD
    for area, points in pairs(spawns) do
        local map = QCG.AreaToMap[area]
        if map then
            for i = 1, #points - 1, 2 do
                local s = spot(map, points[i], points[i + 1])
                local d = near and distance(near, s) or 0
                if not best or (d and (not bestD or d < bestD)) then best, bestD = s, d end
                if not near then return best end
            end
        end
    end
    return best
end

local function pickUpSpot(qid)
    local kind, id, map, x, y, area = QCG:StarterOf(qid)
    if kind == "item" then
        local item = QCG.Items[id]
        local npc = item and item[2] and item[2][1]
        local s = npc and nearestSpawn("npc", npc)
        local label = "Loot " .. QCG:ItemName(id) .. (npc and (" from " .. QCG:NpcName(npc)) or "")
        if s then s.label = label; return s end
        return { label = label }
    end
    local name = kind == "npc" and QCG:NpcName(id) or kind == "obj" and QCG:ObjectName(id) or "?"
    return map and spot(map, x, y, name) or { label = name, area = area }
end

-- The objective lines of a quest in the log: { text, finished, type } each.
-- Second value: whether the game has the quest's details yet (it loads them a little after login).
local asked = {}
function QCG:LiveObjectives(qid)
    local out = self:ReadObjectives(qid)
    local loaded = #out > 0 or (HaveQuestData and HaveQuestData(qid)) or false
    if not loaded and not asked[qid] and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
        asked[qid] = true -- once: the answer (QUEST_DATA_LOAD_RESULT) redraws the guide
        C_QuestLog.RequestLoadQuestByID(qid)
    end
    -- The game says the quest is ready to hand in: every objective is done, whatever a line says.
    if self:IsLogComplete(qid) then
        for _, o in ipairs(out) do o[2] = true end
    end
    return out, loaded
end

function QCG:ReadObjectives(qid)
    local out = {}
    -- The game's own objective list, with counts, where the client has it.
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
        if ok and type(list) == "table" then
            for _, o in ipairs(list) do
                local text = o.text or ""
                if o.numRequired and o.numRequired > 0 and not text:find("%d+%s*/%s*%d+") then
                    text = text .. ": " .. (o.numFulfilled or 0) .. "/" .. o.numRequired
                end
                if text ~= "" then out[#out + 1] = { text, o.finished, o.type } end
            end
            if #out > 0 then return out end
        end
    end
    -- Else the quest log's lines.
    local idx = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)
    if (not idx or idx == 0) and GetQuestLogIndexByID then idx = GetQuestLogIndexByID(qid) end
    if not idx or idx == 0 or not GetNumQuestLeaderBoards then return out end
    for j = 1, GetNumQuestLeaderBoards(idx) or 0 do
        local text, _, finished = GetQuestLogLeaderBoard(j, idx)
        if text then out[#out + 1] = { text, finished } end
    end
    return out
end

-- Every spawn of an NPC or object as a spot.
local spawnCache = {}
local function allSpawns(kind, id)
    local key = kind .. id
    if spawnCache[key] then return spawnCache[key] end
    local out = {}
    local rec = (kind == "npc" and QCG.Npcs or QCG.Objects)[id]
    local spawns, many = rec and rec[kind == "npc" and 3 or 2], rec and rec[kind == "npc" and 6 or 3]
    for area, points in pairs(spawns or {}) do
        local map = QCG.AreaToMap[area]
        if map then
            for i = 1, #points - 1, 2 do
                local sp = spot(map, points[i], points[i + 1])
                sp.many = many and many[area] and many[area][(i + 1) / 2] or 1 -- how many of them are around it
                if sp.cont then out[#out + 1] = sp end
            end
        end
    end
    spawnCache[key] = out
    return out
end

-- A quest's objectives, each with every place it can be done: { label, name, spots }.
local function objectiveTargets(qid)
    local q = QCG.Quests[qid]
    local kill, items, objs, go = q[F.obj_kill], q[F.obj_item], q[F.obj_obj], q[F.obj_go]
    local out = {}
    for i = 1, #(kill or {}), 2 do
        local name = QCG:NpcName(kill[i])
        out[#out + 1] = { label = "Kill " .. name, name = name, verb = "kill", count = kill[i + 1] or 1,
            spots = allSpawns("npc", kill[i]), ents = { { "n", kill[i] } } }
    end
    for i = 1, #(items or {}), 2 do
        local item = QCG.Items[items[i]]
        local name = QCG:ItemName(items[i])
        local spots, from, ents = {}, nil, {}
        for n, id in ipairs(item and item[2] or {}) do
            if n > 6 then break end
            from = from or QCG:NpcName(id)
            ents[#ents + 1] = { "n", id }
            for _, sp in ipairs(allSpawns("npc", id)) do spots[#spots + 1] = sp end
        end
        for n, id in ipairs(item and item[3] or {}) do
            if n > 6 then break end
            from = from or QCG:ObjectName(id)
            ents[#ents + 1] = { "o", id }
            for _, sp in ipairs(allSpawns("obj", id)) do spots[#spots + 1] = sp end
        end
        out[#out + 1] = { label = "Get " .. name .. (from and (" from " .. from) or ""), name = name, spots = spots, ents = ents,
            item = items[i], count = items[i + 1] or 1 }
    end
    for i = 1, #(objs or {}), 2 do
        local name = QCG:ObjectName(objs[i])
        out[#out + 1] = { label = "Use " .. name, name = name, verb = "use", count = objs[i + 1] or 1,
            spots = allSpawns("obj", objs[i]), ents = { { "o", objs[i] } } }
    end
    if go then -- a place to go to, or something to see happen there
        local spots = {}
        for i = 2, #go, 3 do
            local map = QCG.AreaToMap[go[i]]
            local sp = map and spot(map, go[i + 1], go[i + 2])
            if sp and sp.cont then spots[#spots + 1] = sp end
        end
        out[#out + 1] = { label = go[1], name = go[1], verb = "go", count = 1, spots = spots, ents = {}, others = #out > 0 }
    end
    if #out == 0 then
        -- Nothing known to do: it goes straight to its hand-in, which is often who or what it says to find.
        -- Only exploring still comes first, though the data has no place for it.
        local text = q[F.obj_text] and q[F.obj_text][1] or ""
        local lower = text:lower()
        if lower:find("^explore ") or lower:find("^fully explore ") then
            out[1] = { label = "Explore", name = nil, spots = {} }
        end
    end
    return out
end
function QCG:ObjectiveTargets(qid) return objectiveTargets(qid) end -- for tools/test/run.lua

-- Map squares where an NPC ("n") or object ("o") spawns on a map, as a set; from Data/Areas.lua.
local cellCache = {}
local AREA_YARDS = 40 -- this near one of an objective's places is there
local function cellsOf(kind, id, map)
    local key = kind .. id .. ":" .. map
    local set = cellCache[key]
    if set == nil then
        set = false
        local byMap = QCG.Areas and QCG.Areas[kind][id]
        local str = byMap and byMap[map]
        if str then
            set = {}
            local chars = QCG.AreaChars
            for i = 1, #str - 1, 2 do
                local hi, lo = chars:find(str:sub(i, i), 1, true) - 1, chars:find(str:sub(i + 1, i + 1), 1, true) - 1
                set[hi * 64 + lo] = true
            end
        end
        cellCache[key] = set
    end
    return set
end

-- Whether a target's mobs or objects spawn at a place: in its map square or one next to it.
local function overlaps(target, sp)
    if not (target.ents and sp and sp.map and sp.x) then return false end
    local grid = QCG.AreaGrid or 50
    local gx, gy = math.floor(sp.x / (100 / grid)), math.floor(sp.y / (100 / grid))
    for _, e in ipairs(target.ents) do
        local set = cellsOf(e[1], e[2], sp.map)
        if set then
            for dx = -1, 1 do
                for dy = -1, 1 do
                    if set[(gx + dx) * grid + (gy + dy)] then return true end
                end
            end
        end
    end
    return false
end
-- Whether its mobs are spread over an area of the map, and not one in one place.
local function spread(target, map)
    local n = 0
    for _, e in ipairs(target.ents or {}) do
        for _ in pairs(cellsOf(e[1], e[2], map) or {}) do
            n = n + 1
            if n > 1 then return true end
        end
    end
    return false
end
QCG.ObjectiveOverlaps = function(_, target, sp) return overlaps(target, sp) end

-- Whether you are where an objective is done: near one of its places, or on ground its mobs spawn on.
-- `was`: it was so a moment ago. It then takes a little more to be out, so the radar doesn't flicker.
function QCG:InStepArea(target, was)
    local map = C_Map.GetBestMapForUnit("player")
    local cont, north, west = self:PlayerWorldPos()
    if not (map and cont) then return false end
    local here = { cont = cont, north = north, west = west }
    local reach = (target.verb == "go" or target.verb == "place" or target.verb == "buy") and 10 -- a place to go to is only there
        or target.reach and target.reach * 2 or AREA_YARDS -- a rare is looked for from a little before that near it
    local near = was and reach * 1.5 or reach
    for _, sp in ipairs(target.spots) do
        local d = distance(here, sp)
        if d and d <= near then return true end
    end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    local x, y = pos:GetXY()
    if was then return spread(target, map) and overlaps(target, { map = map, x = x * 100, y = y * 100 }) end
    local grid = QCG.AreaGrid or 50
    local cell = math.floor(x * grid) * grid + math.floor(y * grid)
    for _, e in ipairs(target.ents or {}) do
        local set = cellsOf(e[1], e[2], map)
        if set and set[cell] and spread(target, map) then return true end
    end
    return false
end

-- For a quest only offered while you have an item (QCG:Fetch): where it is found, as a target.
local function fetchTarget(qid)
    local f = QCG:Fetch(qid)
    if not f then return end
    local spots = {}
    for _, e in ipairs(f.ents) do
        for _, sp in ipairs(allSpawns(e[1] == "n" and "npc" or "obj", e[2])) do spots[#spots + 1] = sp end
    end
    local name = QCG:ItemName(f.item)
    return { label = "Find " .. name, name = name, spots = spots, ents = f.ents, item = f.item, count = f.count }
end

-- For a quest that starts from a dropped item: where the item drops, as a target.
local function starterTarget(qid)
    local kind, id = QCG:StarterOf(qid)
    if kind ~= "item" then return nil end
    local item = QCG.Items[id]
    local spots, ents = {}, {}
    for n, npc in ipairs(item and item[2] or {}) do
        if n > 6 then break end
        ents[#ents + 1] = { "n", npc }
        for _, sp in ipairs(allSpawns("npc", npc)) do spots[#spots + 1] = sp end
    end
    for n, obj in ipairs(item and item[3] or {}) do
        if n > 6 then break end
        ents[#ents + 1] = { "o", obj }
        for _, sp in ipairs(allSpawns("obj", obj)) do spots[#spots + 1] = sp end
    end
    return { label = "Farm " .. QCG:ItemName(id), name = QCG:ItemName(id), spots = spots, ents = ents, item = id }
end

-- The spot of a target nearest to a place, and how far.
local function nearestOf(target, here)
    local best, bestD
    for _, sp in ipairs(target.spots) do
        local d = 0
        if here then d = distance(here, sp) end -- nil on another continent: not near at all
        if d and (not bestD or d < bestD) then best, bestD = sp, d end
    end
    return best, bestD
end

-- The game's objective line for a name. Of several that fit, the one with least besides the name.
local function lineFor(live, name)
    local stem = name:sub(1, math.max(4, #name - 2)):lower()
    local best
    for _, o in ipairs(live) do
        if o[1]:lower():find(stem, 1, true) and (not best or #o[1] < #best[1]) then best = o end
    end
    return best
end

-- Whether the game says one objective of a quest is done (matched by name), or the whole quest is.
function QCG:ObjectiveDone(qid, target)
    if self:IsLogComplete(qid) then return true end
    if not self:IsInLog(qid) then -- bought or found before the quest is taken
        return target.item ~= nil and self:ItemCount(target.item) >= (target.count or 1)
    end
    local live, loaded = self:LiveObjectives(qid)
    if target.name then
        local own = lineFor(live, target.name)
        if own then return own[2] and true or false end
        -- A place the game doesn't ask for, beside what it does ask for: nothing to wait for.
        if target.verb == "go" and target.others and loaded and #live > 0 then return true end
    end
    -- No line for it. An item then counts only when it is in the bags; anything else only when the
    -- game has the quest's details and lists nothing to do. Never because details are missing.
    if target.item then return self:ItemCount(target.item) >= (target.count or 1) end
    return loaded and #live == 0
end

local function turnInSpot(qid)
    local map, x, y, area, name = QCG:EnderOf(qid)
    return map and spot(map, x, y, name or "?") or { label = name or "?", area = area }
end

---------------------------------------------------------------------- ordering
local LOG_LIMIT = 20
local NEARBY = 100 -- yards: steps this close together are one stop
local NEARBY_DO = 150 -- yards: objectives whose mobs are this close are done at the same stop
local PICKUP_AREA = 250 -- yards: quests given out this close are picked up at the stop

-- Lower level quests come first, as the story was written, unless that takes too long a way round: for each
-- level and each step that a step is ahead of its turn, it has to save this many yards.
QCG.LEVEL_YARDS = 60
QCG.THINK_ROUNDS = 10 -- how often a better route is looked for, with time to think; false: not at all
local ENTER = 3000 -- yards that going into a dungeon, or out, counts as: once in, everything there is done
local CAMPS = 10 -- so many of an objective's camps are tried for a place in the route
local LOG_ROOM = 0.25 -- the part of the quest log that quests gathered beforehand leave free

-- Whether an objective is something a quest given meanwhile hands you: it has no place of its own.
local function fromElsewhere(x) return x.kind == "do" and not x.errand and not (x.target and #x.target.spots > 0) end

-- The game's own log size (Forever allows more than Classic's 20).
local function maxInLog()
    return C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept()
        or MAX_QUESTS or LOG_LIMIT
end

-- The level a step counts as in the order, if it does: picking a quest up can be done whenever you pass.
local function countsAs(x)
    if x.errand then return x.level end
    local lvl = x.kind ~= "accept" and QCG:Get(x.qid, "level")
    return lvl and lvl > 0 and lvl or nil
end

-- What it costs step x to come after y instead of before it, in yards: less than nothing if that is right.
-- A rare or a place to discover is no part of a story: it goes where it is on the way, and only gives way a
-- little to quests that are easier.
local ERRAND_YARDS = 3
local function levelCost(x, a, y, b)
    if not (a and b) or a == b then return 0 end
    if x.errand or y.errand then
        if x.errand and (y.errand or a < b) or y.errand and b < a then return 0 end
        return (b - a) * ERRAND_YARDS
    end
    return (b - a) * (QCG.GuideMode and QCG:GuideMode() == "level" and QCG.PACE.levelYards or QCG.LEVEL_YARDS)
end

-- How long the way from one step to another takes, in yards on foot; nothing where a place isn't known.
local function wayTo(a, b)
    if a == b or not (a and b and a.cont and b.cont) then return 0 end
    if not QCG.TravelYards then return distance(a, b) or FAR end -- a new file: missing until the game is restarted
    return QCG:TravelYards(a, b, FAR)
end

--[[ Orders the steps of a set of quests. The same for every guide: it knows no quest and no zone, only where
the guide is (`home`: a map, or true for a dungeon, which is where the steps are that no map shows).

The route has four parts, and each step belongs to one:
  0. preparing: the auction house;
  1. what is gathered first: the steps in other zones that lead back to the guide's own and wait for nothing
     there, such as quests given out elsewhere and breadcrumbs;
  2. the guide's own zone, and trips out of it that open more to do there;
  3. what is left in other zones, which nothing here waits for: the hand-ins there.

In each part:
  1. Chain by chain, the lowest level first: each quest's steps (after its prerequisites') go into the route
     where they cost the least: time to get there and on (Travel.lua: flights and boats count as what they
     take), and LEVEL_YARDS for coming before lower levels. An objective goes to whichever camp adds least.
  2. The route is improved by moving single steps and runs of them to cheaper places, as long as that helps.
  3. The quest log is kept under its limit.
Steps with no known place cost nothing, so they sit next to their quest's other steps. But someone to talk to who
can't be found is nowhere to send you while there is something else to do: that comes last in its part, with all that
waits for it.
`o`: { from = where it starts, home = see above, begun = whether you are past gathering, errands = more
steps for the zone, prepare = whether to go to the auction house first, list = true for only the steps, in no
order, think = time to work on the route for longer: { rounds = how often to try again, breathe = a function
to call all the while, which lets the game go on } }. ]]--
function QCG:OrderActions(plan, deps, why, inGroup, unfinished, o)
    local byQuest, inPlan = {}, {}
    local breathe = o.breathe or function() end
    for _, qid in ipairs(plan) do inPlan[qid] = true end
    for _, qid in ipairs(plan) do
        local a = { kind = "accept", qid = qid, spot = pickUpSpot(qid), starter = starterTarget(qid) }
        local t = { kind = "turnin", qid = qid, spot = turnInSpot(qid) }
        a.done = self:Status(qid) == "active"
        t.done = unfinished and unfinished[qid]
        -- What has to be found before the quest is offered is an objective done before it is taken.
        local fetch
        if self:Fetch(qid) and not a.done then
            fetch = { kind = "do", fetch = true, qid = qid, target = fetchTarget(qid), done = not self:FetchLeft(qid),
                why = why[qid], outside = not inGroup[qid] }
        end
        local dos = {}
        for _, target in ipairs(objectiveTargets(qid)) do
            if not (fetch and target.item == fetch.target.item) then
                local x = { kind = "do", qid = qid, target = target }
                x.done = self:ObjectiveDone(qid, target)
                dos[#dos + 1] = x
            end
        end
        byQuest[qid] = { accept = a, dos = dos, turnin = t, fetch = fetch }
        for _, x in ipairs({ a, t }) do x.why, x.outside = why[qid], not inGroup[qid] end
        for _, x in ipairs(dos) do x.why, x.outside = why[qid], not inGroup[qid] end
        breathe()
    end
    self.planAssumed = {}
    for _, qid in ipairs(plan) do
        local b = byQuest[qid]
        if b.accept.done then table.insert(self.planAssumed, b.accept) end
        if b.fetch and b.fetch.done then table.insert(self.planAssumed, b.fetch) end
        for _, x in ipairs(b.dos) do if x.done then table.insert(self.planAssumed, x) end end
    end
    local all = {}
    for _, qid in ipairs(plan) do
        local b = byQuest[qid]
        for _, x in ipairs({ b.accept, b.turnin, b.fetch }) do all[#all + 1] = not x.done and x or nil end
        for _, x in ipairs(b.dos) do all[#all + 1] = not x.done and x or nil end
    end
    local prep = o.prepare and self:AuctionStep(all) or nil
    if o.list then
        all[#all + 1] = prep
        for _, x in ipairs(o.errands or {}) do all[#all + 1] = x end
        return all
    end

    ---------------- what waits for what
    -- Quests that need a quest turned in first.
    local function inverse(of)
        local out = {}
        for _, qid in ipairs(plan) do
            for _, p in ipairs(of[qid] or {}) do
                if inPlan[p] then
                    out[p] = out[p] or {}
                    table.insert(out[p], qid)
                end
            end
        end
        return out
    end
    local dependents, givenDuring, finishes = inverse(deps), inverse(deps.taken), inverse(deps.finish)
    -- The steps that must come before a step, and after it. They stay the same, so they are worked out once.
    local function once(of)
        local known = {}
        return function(x)
            local list = known[x]
            if not list then
                list = {}
                for _, y in ipairs(x.errand and {} or of(x)) do if not y.done then list[#list + 1] = y end end
                known[x] = list
            end
            return list
        end
    end
    local preds = once(function(x)
        local q, out = byQuest[x.qid], {}
        if x.fetch then return out end
        if x.kind == "accept" then
            out[1] = q.fetch
            for _, p in ipairs(deps[x.qid] or {}) do
                if byQuest[p] then out[#out + 1] = byQuest[p].turnin end
            end
            for _, p in ipairs(deps.taken[x.qid] or {}) do
                if byQuest[p] then out[#out + 1] = byQuest[p].accept end
            end
        else
            if x.kind == "turnin" or fromElsewhere(x) then
                for _, p in ipairs(deps.finish[x.qid] or {}) do
                    if byQuest[p] then out[#out + 1] = byQuest[p].turnin end
                end
            end
            out[#out + 1] = q.accept
            if x.kind == "turnin" then for _, y in ipairs(q.dos) do out[#out + 1] = y end end
        end
        return out
    end)
    local succs = once(function(x)
        local q, out = byQuest[x.qid], {}
        if x.kind == "accept" then
            for _, y in ipairs(q.dos) do out[#out + 1] = y end
            out[#out + 1] = q.turnin
            for _, dq in ipairs(givenDuring[x.qid] or {}) do out[#out + 1] = byQuest[dq].accept end
        elseif x.kind == "do" then
            out[1] = x.fetch and q.accept or q.turnin
        else
            for _, dq in ipairs(dependents[x.qid] or {}) do out[#out + 1] = byQuest[dq].accept end
            for _, dq in ipairs(finishes[x.qid] or {}) do
                out[#out + 1] = byQuest[dq].turnin
                for _, y in ipairs(byQuest[dq].dos) do if fromElsewhere(y) then out[#out + 1] = y end end
            end
        end
        return out
    end)

    ---------------- where each step can be done
    -- A step's places: those in the guide's own zone, if there are any. Of many, the ones nearest to where
    -- the quest is given, or the largest camps when that is in another zone.
    local places = {}
    local function placesOf(x)
        local out = places[x]
        if out then return out end
        local all = { x.spot }
        local target = x.kind == "do" and x.target or x.kind == "accept" and x.starter
        if target then
            all = {}
            for _, sp in ipairs(target.spots) do if sp.cont then all[#all + 1] = sp end end
            if x.kind == "accept" and self:ItemCount(target.item) > 0 then all = {} end -- it is in your bags
        end
        local mine = {}
        for _, sp in ipairs(all) do if sp.map == o.home then mine[#mine + 1] = sp end end
        if #mine > 0 then all = mine end
        if #all > CAMPS and not x.errand then
            local ref = byQuest[x.qid].accept.spot
            if not (ref and ref.cont and (o.home == nil or o.home == true or ref.map == o.home or #mine == 0)) then ref = nil end
            local sorted = {}
            for i, sp in ipairs(all) do sorted[i] = { sp, ref and (distance(ref, sp) or FAR) or -(sp.many or 1), i } end
            table.sort(sorted, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[3] < b[3] end)
            all = {}
            for i = 1, CAMPS do all[i] = sorted[i][1] end
        end
        if target and x.kind == "accept" then -- its spot says what to loot, not only where
            for i, sp in ipairs(all) do
                all[i] = { map = sp.map, x = sp.x, y = sp.y, cont = sp.cont, north = sp.north, west = sp.west, label = x.spot and x.spot.label }
            end
        end
        if #all == 0 and o.doors then all[1] = self:DoorFor(x) end -- in a dungeon: at its entrance
        if #all == 0 then all[1] = x.kind ~= "do" and x.spot and { label = x.spot.label, area = x.spot.area } or false end
        places[x] = all
        return all
    end
    -- Whether a step is done in the guide's own zone or dungeon; nil when that can't be told.
    local function isHome(x)
        local sp = placesOf(x)[1]
        local known = sp and sp.cont
        if x.errand then return true end
        if not o.home then return true end
        if o.home == true then return sp and sp.inside == o.dungeon and o.dungeon or not known end
        if known then return sp.map == o.home end
        if x.kind ~= "turnin" and inGroup[x.qid] then return true end
        return nil
    end

    ---------------- which part of the route each step is in
    local back = {} -- whether it, or anything after it, is in the guide's own zone
    local function leadsBack(x)
        if back[x] == nil then
            back[x] = isHome(x) or false
            for _, y in ipairs(back[x] and {} or succs(x)) do
                if leadsBack(y) then back[x] = true; break end
            end
        end
        return back[x]
    end
    local free = {} -- whether it waits for nothing in the guide's own zone
    local function waitsForNothing(x)
        if free[x] == nil then
            free[x] = isHome(x) == false -- not what has no known place either
            for _, y in ipairs(free[x] and preds(x) or {}) do
                if not waitsForNothing(y) then free[x] = false; break end
            end
        end
        return free[x]
    end
    local late = {} -- what doesn't fit in the log before you start
    local parts = {}
    local function partOf(x)
        if parts[x] then return parts[x] end
        local part = 2
        if x == prep then part = 0
        elseif not isHome(x) then
            if leadsBack(x) then
                if waitsForNothing(x) and not o.begun and not late[x] then part = 1 end
            elseif isHome(x) == false then part = 3
            else -- a hand-in not known where: with what it waits for
                for _, y in ipairs(preds(x)) do part = math.max(part, partOf(y)) end
            end
        end
        parts[x] = part
        return part
    end
    -- Quests gathered first leave some room in the log: the highest levels wait for a trip later on.
    local function hold(x)
        if late[x] then return end
        late[x] = true
        for _, y in ipairs(succs(x)) do hold(y) end
    end
    local held = {}
    for _, qid in ipairs(plan) do
        local b = byQuest[qid]
        if not b.accept.done and partOf(b.accept) == 1 and partOf(b.turnin) > 1 then held[#held + 1] = qid end
    end
    table.sort(held, function(a, b)
        local la, lb = self:Get(a, "level") or 0, self:Get(b, "level") or 0
        if la ~= lb then return la < lb end
        return a < b
    end)
    local logLimit = maxInLog()
    for i = math.max(0, math.floor(logLimit * (1 - LOG_ROOM)) - self:LogCount()) + 1, #held do hold(byQuest[held[i]].accept) end
    parts = {}

    ---------------- the route
    local START = { spot = o.from }
    if not o.from then
        local start = {}
        start.cont, start.north, start.west = self:PlayerWorldPos()
        START.spot = start.cont and start or nil
    end
    local route, index = {}, {}
    local size = { [0] = 0, 0, 0, 0 } -- how many steps each part has
    local function reindex(i, j) for k = i or 1, j or #route do index[route[k]] = k end end
    local inside = {} -- in the dungeon
    local ways = {}
    local function d(a, b)
        if not (a and b) then return 0 end
        local sa, sb = a.spot, b.spot
        local gate = 0
        if o.home == true and (inside[a] or false) ~= (inside[b] or false) then gate = ENTER end
        if not (sa and sb and sa.cont and sb.cont) then return gate end
        local row = ways[sa]
        if not row then row = {}; ways[sa] = row end
        local way = row[sb]
        if not way then way = wayTo(sa, sb); row[sb] = way end
        return way + gate
    end
    local function at(i) if i == 0 then return START end return route[i] end
    -- The first and last position a step can go behind.
    local function block(x)
        local part, lo = partOf(x), 0
        for p = 0, part - 1 do lo = lo + size[p] end
        return lo, lo + size[part]
    end
    local function range(x)
        local lo, hi = block(x)
        for _, p in ipairs(preds(x)) do
            local i = index[p]
            if i and i > lo then lo = i end
        end
        for _, y in ipairs(succs(x)) do
            local i = index[y]
            if i and i - 1 < hi then hi = i - 1 end
        end
        return lo, hi
    end
    local function put(p, x)
        table.insert(route, p, x)
        size[partOf(x)] = size[partOf(x)] + 1
        reindex(p)
    end
    local function pull(p)
        local x = table.remove(route, p)
        size[partOf(x)] = size[partOf(x)] - 1
        index[x] = nil
        reindex(p)
        return x
    end

    local levels = {}
    local function passing(x, y) return levelCost(x, levels[x], y, levels[y]) end

    -- Puts a step where it costs least, after position lo and up to hi. The cost is from position lo on.
    local function bestPlace(x, lo, hi)
        local turns, turn = {}, 0
        for p = lo, hi do
            if p > lo then turn = turn + passing(x, route[p]) end
            turns[p] = turn
        end
        local bestP, bestC, bestS
        for _, sp in ipairs(placesOf(x)) do
            x.spot = sp or nil
            for p = lo, hi do
                local prev, nxt = at(p), route[p + 1]
                local c = turns[p] + d(prev, x) + (nxt and (d(x, nxt) - d(prev, nxt)) or 0)
                if not bestC or c < bestC then bestP, bestC, bestS = p, c, sp end
            end
        end
        x.spot = bestS or nil
        return bestP, bestC
    end
    local function insert(x)
        if x.done or index[x] then return end
        levels[x] = countsAs(x)
        inside[x] = o.home == true and isHome(x) or nil
        put(bestPlace(x, range(x)) + 1, x)
        breathe()
    end

    local placed = {}
    local function insertQuest(qid)
        if placed[qid] or not byQuest[qid] then return end
        placed[qid] = true
        for _, p in ipairs(deps[qid] or {}) do insertQuest(p) end
        for _, p in ipairs(deps.taken[qid] or {}) do insertQuest(p) end -- which puts this one in as well
        local q = byQuest[qid]
        if q.fetch then insert(q.fetch) end
        insert(q.accept)
        for _, p in ipairs(deps.finish[qid] or {}) do
            placed[p] = nil
            insertQuest(p)
        end
        for _, x in ipairs(q.dos) do insert(x) end
        insert(q.turnin)
    end

    -- Chains, the one with the lowest level first, then the longest; the quests of each in chain order.
    local chains, order, lowest = {}, {}, {}
    for _, qid in ipairs(plan) do
        local head = self:Get(qid, "head") or qid
        if not chains[head] then chains[head] = {}; order[#order + 1] = head end
        table.insert(chains[head], qid)
        lowest[head] = math.min(lowest[head] or 99, self:Get(qid, "level") or 99)
    end
    table.sort(order, function(a, b)
        if lowest[a] ~= lowest[b] then return lowest[a] < lowest[b] end
        if #chains[a] ~= #chains[b] then return #chains[a] > #chains[b] end
        return a < b
    end)
    if prep then insert(prep) end
    for _, head in ipairs(order) do
        local list = chains[head]
        table.sort(list, function(a, b)
            local la, lb = self:Get(a, "level") or 0, self:Get(b, "level") or 0
            if la ~= lb then return la < lb end
            return a < b
        end)
        for _, qid in ipairs(list) do insertQuest(qid) end
    end
    for _, x in ipairs(o.errands or {}) do insert(x) end

    ---------------- improving it
    local WORTH = 25 -- yards: less than this is not worth a change
    local function moveOne(i)
        local x = route[i]
        local prev, nxt = at(i - 1), route[i + 1]
        local cost = d(prev, x) + (nxt and (d(x, nxt) - d(prev, nxt)) or 0)
        pull(i)
        local lo, hi = range(x)
        for k = lo + 1, i - 1 do cost = cost + passing(x, route[k]) end
        local old = x.spot
        local p, c = bestPlace(x, lo, hi)
        local better = p and c < cost - WORTH
        if not better then x.spot = old end
        put(better and p + 1 or i, x)
        return better
    end
    local function moveRun(i, n)
        local last = i + n - 1
        if partOf(route[i]) ~= partOf(route[last]) then return false end
        local first, final, after = route[i], route[last], route[last + 1]
        local prev = at(i - 1)
        local out = d(prev, first) + (after and d(final, after) - d(prev, after) or 0)
        local lo, hi = block(first)
        for k = i, last do
            for _, p in ipairs(preds(route[k])) do
                local j = index[p]
                if j and j < i and j > lo then lo = j end
            end
            for _, y in ipairs(succs(route[k])) do
                local j = index[y]
                if j and j > last and j - 1 < hi then hi = j - 1 end
            end
        end
        local best, bestC = nil, -WORTH
        local function try(p, turn)
            local a, b = at(p), route[p + 1]
            local c = turn - out + d(a, first) + (b and d(final, b) - d(a, b) or 0)
            if c < bestC then best, bestC = p, c end
        end
        local turn = 0
        for p = last + 1, hi do
            for k = i, last do turn = turn + passing(route[k], route[p]) end
            try(p, turn)
        end
        turn = 0
        for p = i - 1, lo + 1, -1 do
            for k = i, last do turn = turn - passing(route[k], route[p]) end
            try(p - 1, turn)
        end
        if not best then return false end
        local run = {}
        for _ = 1, n do run[#run + 1] = table.remove(route, i) end
        if best > last then best = best - n end
        for k, x in ipairs(run) do table.insert(route, best + k, x) end
        reindex()
        return true
    end
    local function improve(runs, times)
        for _ = 1, times do
            local moved = false
            for i = 1, #route do
                moved = moveOne(i) or moved
                breathe()
            end
            for _, n in ipairs(runs) do
                for i = 1, #route - n + 1 do
                    moved = moveRun(i, n) or moved
                    breathe()
                end
            end
            if not moved then break end
        end
    end
    improve({ 16, 8, 4, 2 }, 3)
    if o.think then
        -- With time to think: longer, and then again from a route with a few runs of steps put elsewhere,
        -- going back to the best one so far when that comes to nothing.
        local RUNS = { 40, 32, 24, 16, 12, 10, 8, 7, 6, 5, 4, 3, 2 }
        local function price()
            local sum = 0
            for i, x in ipairs(route) do
                sum = sum + d(at(i - 1), x)
                for j = i - 1, 1, -1 do
                    if partOf(route[j]) ~= partOf(x) then break end
                    sum = sum + math.max(0, passing(x, route[j]))
                end
            end
            return sum
        end
        local seed = 1 -- the same every time, so that the same quests make the same route
        local function random(n) seed = seed * 16807 % 2147483647; return seed % n + 1 end
        local function shuffle()
            local n = math.min(random(12), #route)
            local i = random(#route - n + 1)
            local lo, hi = block(route[i])
            if i <= lo or i + n - 1 > hi then return end
            for k = i, i + n - 1 do
                for _, y in ipairs(preds(route[k])) do
                    local j = index[y]
                    if j and j < i and j > lo then lo = j end
                end
                for _, y in ipairs(succs(route[k])) do
                    local j = index[y]
                    if j and j >= i + n and j - 1 < hi then hi = j - 1 end
                end
            end
            local p = lo + random(hi - lo - n + 1) - 1
            local run = {}
            for _ = 1, n do run[#run + 1] = table.remove(route, i) end
            for k, x in ipairs(run) do table.insert(route, p + k, x) end
            reindex()
        end
        improve(RUNS, 10)
        local best = price()
        for _ = 1, #route > 2 and o.think.rounds or 0 do
            local keep = {}
            for i, x in ipairs(route) do keep[i] = { x, x.spot } end
            for _ = 1, 4 do shuffle() end
            improve(RUNS, 4)
            local new = price()
            if new < best - 1 then
                best = new
            else
                for i, e in ipairs(keep) do route[i], e[1].spot = e[1], e[2] end
                reindex()
            end
        end
    end

    -- A pick-up with no known place costs nothing anywhere: it goes right before what needs it.
    for i = #route, 1, -1 do
        local x = route[i]
        if x.kind == "accept" and not (x.spot and x.spot.cont) then
            pull(i)
            local _, hi = range(x)
            put(hi + 1, x)
        end
    end
    if o.home ~= true then -- in a dungeon, what no map shows is known well enough
        local lost, first, order = {}, {}, {}
        for _, x in ipairs(route) do
            lost[x] = not x.errand and x.kind ~= "do" and not (x.spot and x.spot.cont)
            for _, y in ipairs(preds(x)) do lost[x] = lost[x] or lost[y] end
            if not lost[x] then first[#first + 1] = x end
        end
        for part = 0, 3 do
            for _, x in ipairs(first) do if partOf(x) == part then order[#order + 1] = x end end
            for _, x in ipairs(route) do if lost[x] and partOf(x) == part then order[#order + 1] = x end end
        end
        for i, x in ipairs(order) do route[i] = x end
        reindex()
    end

    ---------------- the quest log
    -- Where it would be full, a pick-up waits for the next hand-in. When most of it is quests that end in
    -- other zones, those can't wait for the end: the zone with the most of them is visited first.
    local last = {}
    for i = 1, #route do if partOf(route[i]) == 3 then last[route[i]] = true; route[i].finishElsewhere = true end end
    local function ready(i) -- the most hand-ins in one other zone that can be made at position i
        local byMap, most = {}, nil
        for k = i, #route do
            local y = route[k]
            local can = last[y] and y.kind == "turnin" and y.spot and y.spot.map
            for _, p in ipairs(can and preds(y) or {}) do can = can and not (index[p] and index[p] >= i) end
            if can then
                byMap[can] = byMap[can] or {}
                table.insert(byMap[can], y)
                if not most or #byMap[can] > #byMap[most] then most = can end
            end
        end
        return byMap[most] or {}
    end
    local count, i, moves = self:LogCount(), 1, 0
    while i <= #route do
        local x = route[i]
        if x.kind == "accept" and count >= logLimit and moves < #route * 2 then
            moves = moves + 1
            local j = i + 1 -- the next hand-in of another quest
            while route[j] and not (route[j].kind == "turnin" and route[j].qid ~= x.qid) do j = j + 1 end
            local away = ready(i)
            if #away > 0 and (not route[j] or last[route[j]] or #away >= logLimit * LOG_ROOM) then
                for n, y in ipairs(away) do
                    table.remove(route, index[y])
                    table.insert(route, i + n - 1, y)
                    last[y] = nil
                    reindex()
                end
            elseif route[j] then
                -- The pick-up, and what waits for it before that hand-in, goes after it.
                local moving, keep, waits = {}, {}, { [x] = true }
                for k = i, j do
                    local y = route[k]
                    for _, p in ipairs(preds(y)) do waits[y] = waits[y] or waits[p] end
                    table.insert(waits[y] and moving or keep, y)
                end
                if waits[route[j]] then break end
                for k, y in ipairs(keep) do route[i + k - 1] = y end
                for k, y in ipairs(moving) do route[i + #keep + k - 1] = y end
                reindex()
            else
                break
            end
        else
            if x.kind == "accept" then count = count + 1 elseif x.kind == "turnin" then count = count - 1 end
            i = i + 1
        end
    end

    local travel = 0
    for k = 1, #route do travel = travel + d(at(k - 1), route[k]) end
    self.lastTravel = travel
    return route
end

-- A last check that no step comes before one it waits for (pick-up, then objectives, then hand-in;
-- prerequisites handed in before a pick-up): a step that would is held back until it can go.
function QCG:KeepStepOrder(steps, deps)
    local present = {}
    for _, x in ipairs(steps) do present[x] = true end
    local byQuest = {}
    for _, x in ipairs(steps) do
        byQuest[x.qid] = byQuest[x.qid] or {}
        table.insert(byQuest[x.qid], x)
    end
    local emitted, out, held = {}, {}, {}
    local function ready(x)
        for _, y in ipairs(byQuest[x.qid]) do
            if y ~= x and not emitted[y] then
                if (x.kind == "do" and not x.fetch and y.kind == "accept") or (x.kind == "turnin" and y.kind ~= "turnin")
                    or x.kind == "accept" and y.fetch then return false end
            end
        end
        local function out(list, kind)
            for _, p in ipairs(list or {}) do
                for _, y in ipairs(byQuest[p] or {}) do
                    if y.kind == kind and not emitted[y] then return false end
                end
            end
            return true
        end
        if x.kind == "accept" then return out(deps[x.qid], "turnin") and out(deps.taken[x.qid], "accept") end
        return not (x.kind == "turnin" or fromElsewhere(x)) or out(deps.finish[x.qid], "turnin")
    end
    local function emit(x)
        emitted[x] = true
        out[#out + 1] = x
        local again = true
        while again do
            again = false
            for k, h in ipairs(held) do
                if ready(h) then
                    table.remove(held, k)
                    emitted[h] = true
                    out[#out + 1] = h
                    again = true
                    break
                end
            end
        end
    end
    for _, x in ipairs(steps) do
        if ready(x) then emit(x) else held[#held + 1] = x end
    end
    for _, h in ipairs(held) do out[#out + 1] = h end
    return out
end

-- Whether a guide step is already done, from the character's state now.
function QCG:StepDone(x)
    if x.errand then return self:ErrandDone(x.qid) end
    local status = self:Status(x.qid)
    if status == "done" or status == "missed" then return true end
    if x.kind == "accept" then return status == "active" end
    if x.fetch then return status == "active" or not self:FetchLeft(x.qid) end
    if x.kind == "do" then return x.target and self:ObjectiveDone(x.qid, x.target) or self:IsLogComplete(x.qid) end
    return false
end

---------------------------------------------------------------------- wording
-- Names are coloured by what they are, as the game's own name plates and quest text have it.
-- A quest stands out; who and what it is about is in the plain text colour, over the muted words round it.
local function painted(kind, name)
    return Widget.ColorText(kind == "quest" and COLORS.accent or COLORS.text, name)
end
local function plain(_, name) return name end

-- Whether an NPC gives an item away, and isn't killed for it. The data has wild animals down as
-- friendly to both sides, so one of those counts only with a title or quests of its own.
local questNpcs
local function handsOut(id)
    local npc = QCG.Npcs[id]
    local react = npc and npc[4]
    if not (react and react:find(UnitFactionGroup("player") == "Horde" and "H" or "A", 1, true)) then return false end
    if react ~= "AH" or npc[2] then return true end
    if not questNpcs then
        questNpcs = {}
        for _, q in pairs(QCG.Quests) do
            for _, field in ipairs({ F.st_npc, F.en_npc }) do
                for _, n in ipairs(q[field] or {}) do questNpcs[n] = true end
            end
        end
    end
    return questNpcs[id] or false
end
function QCG:HandsOut(id) return handsOut(id) end -- for Modes.lua

-- How an objective is done at the place the step picked: { how, names, kind, more, icon }, naming the
-- mobs that are really there, nearest first. "Kill" for mobs and "Get" from friendly NPCs, so a drop
-- doesn't read as a hand-out. The icon is swords for a plain kill, the bag for anything looted.
local SOURCES_HERE = 250 -- yards
local function howTo(t, at, most)
    if t.verb == "kill" then return { how = "Kill", names = { t.name }, kind = "foe", icon = "kill" } end
    if t.verb == "use" then return { how = "Use", names = { t.name }, kind = "object", icon = "use" } end
    if t.verb == "place" then return { how = "Discover", names = { t.name }, kind = "object", icon = "place" } end
    if t.verb == "buy" then return { how = "Buy at", names = { t.name }, kind = "object", icon = "buy" } end
    if t.verb == "learn" then return { names = {}, icon = "fly" } end -- its label says it all
    if t.verb == "rare" then
        return { how = QCG:RareSeen(t.ents[1][2]) and "Kill" or "Look for", names = { t.name }, kind = "foe", icon = "rare" }
    end
    if not t.item then return { names = {}, icon = "explore" } end
    if not (t.ents and #t.ents > 0) then return { how = "Get", names = {}, icon = "loot" } end
    local here = {}
    for n, e in ipairs(t.ents) do
        local best
        for _, sp in ipairs(allSpawns(e[1] == "n" and "npc" or "obj", e[2])) do
            local d = at and at.cont and distance(at, sp)
            if d and (not best or d < best) then best = d end
        end
        here[#here + 1] = { kind = e[1], id = e[2], d = best or FAR, n = n }
    end
    table.sort(here, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.n < b.n end)
    local function verb(e)
        if e.kind == "o" then return "Collect" end
        return handsOut(e.id) and "Get" or "Kill"
    end
    local how, names, more, listed = verb(here[1]), {}, false, {}
    for k, e in ipairs(here) do
        local name = e.kind == "n" and QCG:NpcName(e.id) or QCG:ObjectName(e.id)
        if (k == 1 or e.d <= SOURCES_HERE) and verb(e) == how and not listed[name] then
            listed[name] = true
            if #names < (most or 3) then names[#names + 1] = name else more = true end
        end
    end
    return { how = how, names = names, more = more, kind = how == "Kill" and "foe" or how == "Get" and "friend" or "object",
        icon = how == "Get" and "talk" or "loot" }
end

-- How a step's objective is done, worked out once for each place: it looks at every spawn of every source.
local function howFor(x, target)
    if not (x.how and x.how.spot == x.spot) or x.errand then
        x.how = howTo(target, x.spot, 3)
        x.how.spot = x.spot
    end
    return x.how
end

-- "A, B and C", or "A, B and others".
local function listNames(names, kind, paint, word, more)
    local out = {}
    for i, name in ipairs(names) do out[i] = paint(kind, name) end
    if more then return table.concat(out, ", ") .. " and others" end
    local last = #out > 1 and table.remove(out)
    return table.concat(out, ", ") .. (last and " " .. word .. " " .. last or "")
end

-- One objective in a sentence, for the map marker and the tooltips.
-- `h`: how it is done (howTo), when that is known already.
local function doText(x, most, paint, h)
    paint = paint or plain
    local t = x.target
    h = h or howTo(t, x.spot, most)
    if not h.how then return t.label end
    local who = listNames(h.names, h.kind, paint, "or", h.more)
    if not t.item then return h.how .. " " .. who end
    local item = paint("item", t.name)
    if h.how == "Kill" then return "Kill " .. who .. " for " .. item end
    return h.how .. " " .. item .. (who ~= "" and not (#h.names == 1 and h.names[1] == t.name) and " from " .. who or "")
end

-- The zone a step is in, when it isn't the guide's own.
local function awayZone(s)
    if not (s and s.map) or s.map == QCG:GuideMap(QCG.db.guideZone) then return end
    if s.inside then return QCG:DungeonName(s.inside) end
    local info = C_Map.GetMapInfo(s.map)
    return info and info.name
end

-- A step in a few words, for the map marker: who or what to go to.
local function nextAction(x)
    if x.kind == "do" and x.target then return (doText(x, 1)) end
    local verb = x.kind == "accept" and (x.starter and "" or "Accept from ") or x.kind == "turnin" and "Turn in to " or ""
    return verb .. (x.spot and x.spot.label or "?")
end

local function stepText(x)
    local quest = painted("quest", QCG:Name(x.qid))
    if x.errand then return doText(x, 1, painted) end
    if x.kind == "do" then return (x.target and doText(x, 1, painted) or "Do") .. ": " .. quest end
    return (x.kind == "accept" and "Accept: " or "Turn in: ") .. quest
end

---------------------------------------------------------------------- window
local frame, pane, view, thumb, tabRow, sub, track, bar, band, skipButton
local headButtons -- beside how much is done, right to left: re-plan, skip and the options
local BAR_WIDTH = WIDTH - 2 * EDGE
local offset = 0 -- rows scrolled past


-- Whether a step can be done right now, from the character's state.
local function doableNow(x)
    if x.kind == "accept" then return QCG:Status(x.qid) == "available" and not QCG:FetchLeft(x.qid) end
    if x.fetch or x.errand then return not QCG:StepDone(x) end
    if x.kind == "do" then return QCG:IsInLog(x.qid) and not QCG:StepDone(x) end
    return QCG:IsLogComplete(x.qid)
end

-- Whether a step is talking to someone (or using a giver), and not something to kill, loot or find.
-- A stop is one or the other. A quest that starts from a dropped item is farmed, so it isn't talking.
local function isTalk(x) return x.kind == "turnin" or x.kind == "accept" and not x.starter end

-- Whether two steps are done at the same time, and so are one step in the guide: a talk with one person
-- (or a use of one object), whatever quests it is for; and objectives to kill, loot or gather, which count
-- side by side. Anything else to do (use this, go there) is a step by itself.
local function gathers(x)
    local t = x.target or x.starter
    if not t or t.verb == "use" or x.errand then return false end
    if t.verb == "kill" then return true end
    local how = howFor(x, t).how
    return how == "Kill" or how == "Collect"
end
local function sameAction(a, b)
    if isTalk(a) ~= isTalk(b) then return false end
    if isTalk(a) then
        local who = a.spot and a.spot.label
        return who ~= nil and who ~= "?" and who == (b.spot and b.spot.label)
    end
    if gathers(a) or gathers(b) then return gathers(a) and gathers(b) end
    local ta, tb = a.target or a.starter, b.target or b.starter
    if not (ta and tb) then return false end
    local ha, hb = howFor(a, ta), howFor(b, tb)
    return ha.how ~= nil and ha.how == hb.how and #ha.names > 0 and table.concat(ha.names, "|") == table.concat(hb.names, "|")
end
QCG.Gathers = gathers -- for tools/test
QCG.SameAction = sameAction -- for tools/test

-- Whether a target's mobs or objects are on the way from one place to another, or there.
local function onTheWay(target, from, to)
    local _, away = nearestOf(target, to)
    if away and away <= NEARBY_DO or overlaps(target, to) then return true end
    if not (from and to.x) then return false end
    local n = math.ceil(math.max(math.abs(to.x - from.x), math.abs(to.y - from.y)) / 2) -- a map square each
    for i = 0, n - 1 do
        if overlaps(target, { map = to.map, x = from.x + (to.x - from.x) * i / n, y = from.y + (to.y - from.y) * i / n }) then return true end
    end
    return false
end

-- Where you are on a map, in its own coordinates; nil when you're on another map.
local function hereOn(map)
    if not map or C_Map.GetBestMapForUnit("player") ~= map then return end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    return x and { x = x * 100, y = y * 100 }
end

-- Further than this from where the route is, an objective is left behind: it is a step of its own later,
-- and isn't offered on the way to a stop that far from it.
local LEFT_BEHIND = 1500 -- yards
local function staysNear(target, sp)
    local _, away = nearestOf(target, sp)
    return away and away <= LEFT_BEHIND or false
end

-- The next stop, from the steps left in order: { steps, spot, hub, after }.
-- Quests to take or hand in near the first step come first: hand-ins within NEARBY yards, pick-ups within
-- PICKUP_AREA (unless a breadcrumb into them is still open), those of quests this guide doesn't cover, and
-- what opens up by doing them. The stop is the first person of those; `after` holds the steps with the
-- others, the nearest next. `last`: the stop just done; the others at its place (`hub`) come first.
-- With nobody there, it is the objectives to kill, loot or gather for at the first step's camp, or the
-- one other thing to do there. But where those mobs are on the way to the next person or thing, that is
-- the stop. Objectives of that kind whose mobs are on the way there are added as
-- optional: the stop is done without them, and they stay in the plan, so what's unfinished is a stop of
-- its own before the route leaves it behind.
local nextStop
function nextStop(steps, last)
    local hub = last and last.hub
    local first = steps[1]
    if not first then return end
    local stop = { steps = {}, after = {}, took = {} }
    local taken, turned, has = {}, {}, {}
    -- What was taken at this place can be handed in here, though the data knows of nothing to do for it.
    for qid in pairs(hub and last.took or {}) do
        if QCG:IsInLog(qid) then has["accept" .. qid], stop.took[qid] = true, true end
    end
    local function take(x, at)
        local copy = {} -- what is worked out for the plan later doesn't change the stop you're on
        for k, v in pairs(x) do copy[k] = v end
        table.insert(stop.steps, at or #stop.steps + 1, copy)
        taken[x] = true
        has[x.kind .. x.qid] = true
        if x.kind == "turnin" then turned[x.qid] = true end
        return copy
    end
    -- Preparing comes before anyone near, and what has no known place is a stop of its own.
    if first.errand == "auction" or not hub and not (first.spot and first.spot.cont) then
        take(first)
        stop.spot = first.spot or {}
        return stop
    end
    local anchor = hub or first.spot
    local function near(sp, yards) return sp and sp.cont and (distance(anchor, sp) or FAR) <= yards end

    -- Whether a quest can be taken or handed in once what the stop already holds is done.
    local function opens(x)
        if x.kind == "turnin" then
            for _, b in ipairs(QCG:FinishBefore(x.qid)) do
                if not turned[b] and QCG:CanStillDo(b) then return false end
            end
            if QCG:IsLogComplete(x.qid) then return true end
            if not has["accept" .. x.qid] then
                -- In the log, and not something the game wants more for: it only has to be brought there.
                if not QCG:IsInLog(x.qid) or QCG:IsFailed(x.qid) then return false end
                local live, loaded = QCG:LiveObjectives(x.qid)
                for _, o in ipairs(live) do if not o[2] then return false end end
                if not loaded then return false end
            end
            for _, y in ipairs(steps) do
                if y.qid == x.qid and y.kind == "do" then return false end
            end
            return true
        end
        if QCG:FetchLeft(x.qid) then return false end
        for _, b in ipairs(QCG:DoBefore(x.qid)) do
            if not turned[b] and QCG:CanStillDo(b) then return false end
        end
        local st = QCG:Status(x.qid)
        if st == "available" then return true end
        if st ~= "locked" then return false end
        for _, p in ipairs(QCG:Get(x.qid, "pre_all") or {}) do
            if not (turned[p] or QCG:Meets(x.qid, p)) then return false end
        end
        local parent, after, off = QCG:Get(x.qid, "parent"), QCG:Get(x.qid, "after"), QCG:Get(x.qid, "off_by")
        if parent and (turned[parent] or not (has["accept" .. parent] or QCG:IsInLog(parent))) then return false end
        if after and not (has["accept" .. after] or QCG:IsInLog(after) or QCG:IsCompleted(after)) then return false end
        if off and not turned[off] and (has["accept" .. off] or QCG:IsInLog(off)) then return false end
        local any = QCG:Get(x.qid, "pre_any")
        for _, p in ipairs(any or {}) do
            if turned[p] or QCG:IsCompleted(p) then return true end
        end
        return not (any and #any > 0)
    end
    -- With the others at the same giver, if nothing it waits for comes later in the stop.
    local function waitsFor(x, y)
        if y.qid == x.qid then return x.kind == "turnin" end
        if x.kind == "accept" then
            for _, list in ipairs({ QCG:Get(x.qid, "pre_all") or {}, QCG:Get(x.qid, "pre_any") or {}, QCG:DoBefore(x.qid) }) do
                for _, p in ipairs(list) do if p == y.qid then return true end end
            end
            for _, field in ipairs({ "parent", "after", "off_by" }) do if QCG:Get(x.qid, field) == y.qid then return true end end
        else
            for _, p in ipairs(QCG:FinishBefore(x.qid)) do if p == y.qid then return true end end
        end
        return false
    end
    local function placeFor(x)
        local at
        for i, y in ipairs(stop.steps) do
            if y.spot.label == x.spot.label then at = i + 1 end
            if at and at <= i and waitsFor(x, y) then at = nil end
        end
        return at
    end
    -- Splits the stop into what is done with each person, the nearest next: { { step, ... }, ... }.
    local function byPerson(at)
        local runs, out = {}, {}
        for _, x in ipairs(stop.steps) do
            local run = runs[#runs]
            if run and sameAction(run[1], x) then run[#run + 1] = x else runs[#runs + 1] = { x } end
        end
        while #runs > 0 do
            local best, bestD
            for i, run in ipairs(runs) do
                local free = true
                for j = 1, i - 1 do -- what it waits for was put before it
                    for _, x in ipairs(run) do
                        for _, y in ipairs(runs[j]) do free = free and not waitsFor(x, y) end
                    end
                end
                local d = free and (distance(at, run[1].spot) or FAR)
                if d and (not best or d < bestD) then best, bestD = i, d end
            end
            local run = table.remove(runs, best)
            local before = out[#out]
            if before and sameAction(before[1], run[1]) then
                for _, x in ipairs(run) do before[#before + 1] = x end
            else
                out[#out + 1] = run
            end
            at = run[1].spot
        end
        return out
    end

    -- Whether a place is beside the anchor, where you just were, or someone the stop already has.
    local function besideOne(sp)
        if near(sp, NEARBY) then return true end
        if not (sp and sp.cont) then return false end
        if hub and (distance(last.spot, sp) or FAR) <= NEARBY then return true end
        for _, y in ipairs(stop.steps) do
            if y.kind == "accept" and (distance(y.spot, sp) or FAR) <= NEARBY then return true end
        end
        return false
    end
    -- Mobs to kill or loot on the way to the next person or thing aren't the step: that one is, with them
    -- under it. They are the step only once the route would leave them.
    if not hub and not isTalk(first) and gathers(first) then
        local on = {}
        for _, x in ipairs(steps) do
            if isTalk(x) or not gathers(x) then
                local sp = x.spot
                local can = sp and sp.cont and sp.map
                if isTalk(x) then can = can and opens(x) else can = can and doableNow(x) end
                for _, y in ipairs(can and on or {}) do
                    local target = y.target or y.starter
                    can = can and doableNow(y) and staysNear(target, sp) and onTheWay(target, hereOn(sp.map), sp)
                end
                if can then first, anchor = x, sp end
                break
            end
            on[#on + 1] = x
        end
    end
    if isTalk(first) and not hub then take(first) end
    local again = true
    while again do
        again = false
        for _, x in ipairs(steps) do
            if not taken[x] and isTalk(x) and (x.kind == "accept" and near(x.spot, PICKUP_AREA) or x.kind == "turnin" and besideOne(x.spot)) and opens(x) then
                take(x, placeFor(x))
                again = true
            end
        end
    end
    -- Quests of another zone given out nearby, but only in the zone you're doing, not where you pass through.
    local inPlan = {}
    for _, x in ipairs(steps) do inPlan[x.qid] = true end
    -- One that isn't planned must not close one that is, or one you picked.
    local function closesPlanned(qid)
        for _, other in ipairs(QCG:RivalsOf(qid)) do
            if inPlan[other] or QCG:IsPicked(other) then return true end
        end
        return false
    end
    local inZone = "m" .. tostring(anchor.map) == QCG.db.guideZone
    for _, giver in pairs(inZone and QCG:GiversOnMap(anchor.map) or {}) do
        local sp = spot(anchor.map, giver.x, giver.y)
        if near(sp, PICKUP_AREA) then
            for _, qid in ipairs(giver.quests) do
                if not inPlan[qid] and QCG:Status(qid) == "available" and QCG:CategoryShown(qid) and not QCG:OutLevelled(qid)
                    and not (QCG:Fetch(qid) and (giver.kind == "obj" or QCG:FetchLeft(qid)))
                    and not closesPlanned(qid) and not QCG:NameInLog(qid) and not QCG:IsSkipped(qid) then
                    inPlan[qid] = true
                    sp.label = giver.kind == "npc" and QCG:NpcName(giver.id) or QCG:ObjectName(giver.id)
                    local x = { kind = "accept", qid = qid, spot = sp, extra = true, giver = giver.kind, why = "Also given out here" }
                    take(x, placeFor(x))
                end
            end
        end
    end
    -- A flight path you don't know yet is learned wherever you come past its flight master.
    for _, x in ipairs(QCG.FlightsToLearn and QCG:FlightsToLearn(anchor.map) or {}) do
        if near(x.spot, PICKUP_AREA) and not has["do" .. x.qid] and x ~= first then
            x.extra = true
            take(x)
        end
    end
    -- Quests in your log, done, handed in here. A zone's guide does that only in the zone itself: on a trip elsewhere
    -- the quests of other zones are for the guides of those.
    for qid in pairs((inZone or QCG:GuideMode() ~= "complete") and QCG.Quests or {}) do
        if not inPlan[qid] and QCG:IsInLog(qid) and QCG:IsLogComplete(qid) and not QCG:IsSkipped(qid) and opens({ kind = "turnin", qid = qid }) then
            local map, x, y, _, name = QCG:EnderOf(qid)
            local sp = spot(map, x, y, name)
            if near(sp, NEARBY) then
                local t = { kind = "turnin", qid = qid, spot = sp, extra = true, why = "Also handed in here" }
                take(t, placeFor(t))
            end
        end
    end

    if #stop.steps > 0 then
        stop.hub = anchor
        for i, run in ipairs(byPerson(hub and last.spot or stop.steps[1].spot)) do
            if i == 1 then stop.steps = run else for _, x in ipairs(run) do table.insert(stop.after, x) end end
        end
        for _, x in ipairs(stop.steps) do if x.kind == "accept" then stop.took[x.qid] = true end end
    elseif hub then
        return nextStop(steps) -- nobody left here: on to the next place
    else
        take(first)
        for _, x in ipairs(steps) do
            if not taken[x] and not isTalk(x) and doableNow(x) and sameAction(first, x) then
                -- An objective counts as here when any of its camps is.
                local target = x.target or x.starter
                local sp, away = target and nearestOf(target, anchor)
                if away and away <= NEARBY_DO then
                    local copy = take(x)
                    if x.kind == "do" then copy.spot = sp end
                end
            end
        end
    end
    stop.spot = stop.steps[1].spot

    local start = hereOn(stop.spot.map)
    for _, x in ipairs(steps) do
        local target = x.target or x.starter
        if not taken[x] and not isTalk(x) and target and doableNow(x) and gathers(x)
            and onTheWay(target, start, stop.spot) then
            if staysNear(target, stop.spot) then
                local copy = take(x)
                copy.optional = true
                local _, away = nearestOf(target, stop.spot)
                copy.there = away <= NEARBY_DO or overlaps(target, stop.spot)
            end
        end
    end
    return stop
end

-- The steps after the current stop as stops: those near each other that are one action (sameAction) are one.
-- A step also joins the stop before the last, unless it waits for something in between.
local function groupSteps(steps)
    local groups = {}
    for _, x in ipairs(steps) do
        local sp, talk = x.spot, isTalk(x)
        local home
        for back = 0, 1 do
            local g = groups[#groups - back]
            if not g or home then break end
            if g.talk == talk and sp and sp.cont and g.spot.cont and sameAction(g.steps[1], x)
                and (distance(g.spot, sp) or FAR) <= (talk and NEARBY or NEARBY_DO) then
                home = g
            else
                local waits = false
                for _, y in ipairs(g.steps) do waits = waits or y.qid == x.qid end
                if waits or g.talk == talk then break end
            end
        end
        if home then
            table.insert(home.steps, x)
        else
            groups[#groups + 1] = { steps = { x }, spot = sp or {}, talk = talk }
        end
    end
    return groups
end

-- The order is kept while you play it. It is made new when you pick the zone, press Re-plan, level up or
-- change the filters. Each time you finish a stop it is also checked against a new one (CheckPlan).
local currentStop
local planCache = { key = nil, sig = nil, steps = nil, number = 0 }
-- A quest can want several things of the same name: which one is in it too.
local function stepKey(x)
    local e = x.target and x.target.ents and x.target.ents[1]
    return x.kind .. x.qid .. ":" .. (x.target and x.target.label or "") .. (e and "#" .. e[2] or "")
end
QCG.StepKey = stepKey -- for World.lua

-- Each character's route in each guide, so that after something else (another zone, a log out) you go on
-- where you left off, and not with what happens to be near: { order = { step, ... }, at = place, hub = { hub =
-- place, spot = place, took = { [quest] = true } } }. A step is its stepKey, "|" and which of its places it is
-- done at; a place is { map, x, y }; `hub` is the stop before the current one, if there were others there.
local FORMULA = 3 -- goes up when routes are made in another way: an order saved before that isn't kept
local function savedRoute(key)
    local who = UnitGUID and UnitGUID("player") or "?"
    QCG.db.routes = QCG.db.routes or {}
    local mine = QCG.db.routes[who] or {}
    QCG.db.routes[who] = mine
    mine[key] = mine[key] or {}
    if mine[key].order and mine[key].made ~= FORMULA then mine[key].order = nil end
    return mine[key]
end
function QCG:ForgetRoute(key)
    local r = savedRoute(key)
    r.order, r.at, r.hub, r.left, r.begun = nil, nil, nil, nil, nil
end
function savedLeft(key, left)
    local r = savedRoute(key)
    if left then r.left = left end
    return r.left or {}
end
local function place(sp) return sp and sp.map and sp.x and { sp.map, sp.x, sp.y } or nil end
function QCG:SaveRoute()
    if not planCache.steps then return end
    -- Left with part of the stop done: the others at its place still come first.
    local stop, begun = currentStop, false
    for _, x in ipairs(stop and stop.zone == planCache.key and stop.hub and stop.steps or {}) do
        begun = begun or not x.optional and self:StepDone(x)
    end
    if begun then savedRoute(planCache.key).hub = { hub = place(stop.hub), spot = place(stop.spot), took = stop.took } end
    local order = {}
    for i, x in ipairs(planCache.steps) do
        local place = ""
        for n, sp in ipairs(x.kind == "do" and x.target.spots or {}) do
            if x.spot and sp.map == x.spot.map and sp.x == x.spot.x and sp.y == x.spot.y then place = n; break end
        end
        order[i] = stepKey(x) .. "|" .. place
    end
    savedRoute(planCache.key).order, savedRoute(planCache.key).made = order, FORMULA
end

-- The quests of a guide's route as it is now, or was when you left it: { [quest] = true }.
function QCG:InRoute(key)
    local out = {}
    if planCache.key == key and planCache.steps then
        for _, x in ipairs(planCache.steps) do if not x.errand then out[x.qid] = true end end
        return out
    end
    for _, entry in ipairs(savedRoute(key).order or {}) do
        local qid = tonumber(entry:match("^%l+(%d+):"))
        if qid and not entry:find("^do%l") then out[qid] = true end -- not a place, a rare or a flight master
    end
    return out
end

-- Whether you are past preparing and gathering in a guide: once you did something in its own zone.
function QCG:GuideBegun(key)
    local r = savedRoute(key)
    if r.begun == nil and r.at then return "m" .. r.at[1] == key end -- from before this was kept
    return r.begun or false
end
-- Whether you have been at the auction house for the guide. LeaveAuction: you have now, or skip it.
function QCG:BeenToAuction()
    local key = self.db.guideZone
    return not key or savedRoute(key).shopped or false
end
function QCG:LeaveAuction()
    if not self.db.guideZone or self:BeenToAuction() then return end
    savedRoute(self.db.guideZone).shopped = true
    self:Invalidate()
end

local function lastHub(key)
    local h = savedRoute(key).hub
    local hub, sp = h and h.hub and spot(unpack(h.hub)), h and h.spot and spot(unpack(h.spot))
    return hub and sp and { hub = hub, spot = sp, took = h.took } or nil
end

-- The steps in a saved order, or nil when there is something to do that it doesn't have.
function QCG.KeepOrder(steps, order)
    local at, where, out = {}, {}, {}
    for i, entry in ipairs(order) do
        local k, n = entry:match("^(.*)|(%d*)$")
        if k then at[k], where[k] = i, tonumber(n) end
    end
    for i, x in ipairs(steps) do
        if not at[stepKey(x)] then return nil end
        out[i] = x
    end
    table.sort(out, function(a, b) return at[stepKey(a)] < at[stepKey(b)] end)
    for _, x in ipairs(out) do
        local n = where[stepKey(x)]
        if n and x.kind == "do" and x.target.spots[n] then x.spot = x.target.spots[n] end
    end
    return out
end

-- The last step you did in a guide, to go on from; nil when that is where you are. When you are back in
-- its zone, `here` makes it where you are.
local function goOnFrom(key, here)
    local at = savedRoute(key).at
    local home = QCG:GuideMap(key)
    if at and not (here and home and C_Map.GetBestMapForUnit("player") == home) then
        local sp = spot(at[1], at[2], at[3])
        if sp and sp.cont then return sp end
    end
end

-- The plan leaves out what was done when it was made. If any of that turns out not done (details
-- that loaded late, an item destroyed, a quest abandoned), the plan is made again.
local function planStale()
    for _, x in ipairs(QCG.planAssumed or {}) do
        if not QCG:StepDone(x) then return true end
    end
    return false
end

local function planSignature()
    local parts = { UnitLevel("player") or 0 }
    for _, cat in ipairs(QCG.CATEGORIES) do parts[#parts + 1] = QCG.db.show[cat.key] and 1 or 0 end
    for _, option in ipairs(QCG.OPTIONS) do parts[#parts + 1] = QCG:Option(option.key) and 1 or 0 end
    parts[#parts + 1] = QCG.LeavingLeg and QCG:LeavingLeg() or ""
    return table.concat(parts, ",")
end

local think -- further down
local WORTH_A_CHANGE, WORTH_YARDS = 0.01, 100 -- a new route is changed for one this much better
-- `force`: true for a new route, "keep" to only leave out what is no longer in it.
function QCG:GuidePlan(key, force)
    if not key or not self:GuideGroup(key) then return nil end
    local sig = planSignature()
    if force or planCache.key ~= key or planCache.sig ~= sig or planStale() then
        -- What is owed (see holdToRoute) is still owed in a new plan for the same zone.
        planCache.owed = planCache.key == key and (currentStop and currentStop.owed or planCache.owed) or nil
        if planCache.key ~= key then wipe(leaning) end
        self:SaveRoute()
        planCache.key, planCache.sig = key, sig
        local new = force == true
        for _, entry in ipairs(not new and savedRoute(key).order or {}) do -- of a choice it had one already
            local qid = tonumber(entry:match("^%l+(%d+):")) -- not a place or a rare
            if entry:find("^do%l") then qid = nil end
            if qid then leaning[qid] = true end
        end
        local kept
        planCache.steps, kept = self:BuildGuide(key, goOnFrom(key, new), not new and savedRoute(key).order or nil)
        self.planWhy = kept and "none, it went on where you left off" or "made new"
        currentStop = nil
        planCache.last = not new and lastHub(key) or nil
        planCache.number = planCache.number + 1
        if not kept then think(self.THINK_ROUNDS, WORTH_A_CHANGE, WORTH_YARDS) end
    end
    return planCache.steps
end

-- How long a list of steps takes, from where you are or go on from, and what its order costs (LEVEL_YARDS).
local function wayThrough(steps, from)
    local far, turn, at = 0, 0, from or {}
    if not from then at.cont, at.north, at.west = QCG:PlayerWorldPos() end
    local levels = {}
    for i, x in ipairs(steps) do
        levels[i] = countsAs(x)
        for j = 1, levels[i] and i - 1 or 0 do turn = turn + math.max(0, levelCost(x, levels[i], steps[j], levels[j])) end
        if x.spot and x.spot.cont then
            far = far + wayTo(at, x.spot)
            at = x.spot
        end
    end
    return far, turn
end

-- Looks for a better route while the game goes on: a little in each frame, from where you are or go on from.
-- It is taken when it saves `share` of the way and `yards`, unless something was done or changed meanwhile.
-- `rounds`: see THINK_ROUNDS.
local SLICE = 4 -- milliseconds a frame
local function clock() return debugprofilestop and debugprofilestop() or 0 end
local thinking -- the search going on
function think(rounds, share, yards)
    if not QCG.THINK_ROUNDS then return end
    local key, from, plan, left = planCache.key, goOnFrom(planCache.key, true), planCache.number, #QCG:GuideSteps()
    local assumed, travel, till = QCG.planAssumed, QCG.lastTravel, 0
    local search = coroutine.create(function()
        return QCG:BuildGuide(key, from, nil, { rounds = rounds, breathe = function()
            if clock() > till then coroutine.yield() end
        end })
    end)
    thinking = search
    local function goOn()
        if thinking ~= search or planCache.key ~= key or planCache.number ~= plan then return end
        till = clock() + SLICE
        local ok, new = coroutine.resume(search)
        if not ok then thinking = nil; error(new, 0) end
        if coroutine.status(search) ~= "dead" then C_Timer.After(0, goOn); return end
        thinking = nil
        local old = QCG:GuideSteps()
        local before, turnBefore = wayThrough(old, from)
        local after, turnAfter = wayThrough(new, from)
        local gain = before + turnBefore - after - turnAfter
        if #old ~= left or #new ~= left or gain <= math.max(before * share, yards) then
            QCG.planAssumed, QCG.lastTravel = assumed, travel
            return
        end
        planCache.steps, planCache.number = new, plan + 1
        QCG.planWhy = string.format("%d yards better, %d of it less to travel", gain, before - after)
        planCache.owed, currentStop = currentStop and currentStop.owed or planCache.owed, nil
        planCache.last = lastHub(key)
        QCG:Invalidate()
    end
    C_Timer.After(0, goOn)
end

-- After a stop: plans again if what is left to do isn't what was planned (a quest opened up, closed or was
-- dropped). Otherwise the steps you were shown stay as they are, unless a clearly better way is found:
-- quicker, or more in level order. Returns why it planned again.
local BETTER, BETTER_YARDS = 0.2, 1000 -- of the way, and yards
function QCG:CheckPlan()
    -- Where the game gives no position (in some instances), there is nothing to measure from.
    if not (planCache.steps and self:PlayerWorldPos()) then return end
    local assumed, why = self.planAssumed, nil
    local planned = {}
    for _, x in ipairs(self:GuideSteps()) do planned[stepKey(x)] = true end
    for _, x in ipairs(self:BuildGuide(planCache.key, nil, nil, "list")) do
        local k = stepKey(x)
        if not planned[k] then why = "something new to do: " .. self:Name(x.qid); break end
        planned[k] = nil
    end
    local gone = next(planned)
    if not why and gone then why = "no longer to do: " .. gone end
    if not why then
        self.planAssumed = assumed
        think(0, BETTER, BETTER_YARDS)
        return
    end
    planCache.steps, planCache.number = self:BuildGuide(planCache.key, goOnFrom(planCache.key, true)), planCache.number + 1
    self.planWhy = why
    think(self.THINK_ROUNDS, WORTH_A_CHANGE, WORTH_YARDS)
    return why
end

-- Where you are, as a spot.
local function hereSpot()
    local at = { map = C_Map.GetBestMapForUnit("player") }
    at.cont, at.north, at.west = QCG:PlayerWorldPos()
    local pos = hereOn(at.map)
    if pos then at.x, at.y = pos.x, pos.y end
    return at
end

-- Moves the objectives in `owed` (by stepKey) up in the plan, to just before the route leaves them:
-- each stays where it is while its mobs are on the way to the next stop, and no longer.
-- `own` is the stop you're on, which comes first; `from` is where the rest of the route starts.
local function holdToRoute(owed, own, from)
    if not (planCache.steps and next(owed) and from.cont) then return end
    local out, rest, waiting = {}, {}, {}
    for _, x in ipairs(planCache.steps) do
        local k = stepKey(x)
        if own[k] or QCG:StepDone(x) then
            out[#out + 1] = x
        else
            rest[#rest + 1] = x
            if owed[k] and doableNow(x) and (x.target or x.starter) then waiting[#waiting + 1] = x end
        end
    end
    local moved = {}
    for _, g in ipairs(groupSteps(rest)) do
        if #waiting == 0 then break end
        local here, start = {}, from.map == g.spot.map and from.x and from or nil
        for _, x in ipairs(g.steps) do here[x] = true end
        for i = #waiting, 1, -1 do
            local x = waiting[i]
            if here[x] then
                table.remove(waiting, i)
            elseif not (staysNear(x.target or x.starter, g.spot) and onTheWay(x.target or x.starter, start, g.spot)) then
                local sp, away = nearestOf(x.target or x.starter, from)
                if away and away <= LEFT_BEHIND then -- further than that, you left it behind already
                    x.spot = sp
                    moved[x] = true
                    moved[#moved + 1] = { step = x, before = g.steps[1], away = away }
                end
                table.remove(waiting, i)
            end
        end
        if g.spot.cont then from = g.spot end
    end
    if #moved == 0 then return end
    table.sort(moved, function(a, b)
        if a.away ~= b.away then return a.away < b.away end
        return stepKey(a.step) < stepKey(b.step)
    end)
    for _, x in ipairs(rest) do
        for _, m in ipairs(moved) do
            if m.before == x then out[#out + 1] = m.step end
        end
        if not moved[x] then out[#out + 1] = x end
    end
    planCache.steps = out
end

-- The guide's steps still to do, in order.
function QCG:GuideSteps()
    local steps = self:GuidePlan(self.db.guideZone)
    local out = {}
    for _, x in ipairs(steps or {}) do
        if not self:StepDone(x) then out[#out + 1] = x end
    end
    return out
end

-- The places to discover and the rares to look for that the route still has.
function QCG:GuideErrands()
    local out = {}
    for _, x in ipairs(planCache.key == self.db.guideZone and planCache.steps or {}) do
        if x.errand and not self:StepDone(x) then out[#out + 1] = x end
    end
    return out
end

-- How far a guide is: how many of its quests are done, of how many, and how many of those were skipped. Nothing is
-- kept for it: it comes from your quests as they are. Its quests are those of its zone or dungeon and those that take
-- place there, with what leads to them in other zones, as far as they are done, in the guide now, or skipped. So a
-- quest that can't be done, or no longer, isn't in it.
function QCG:GuideProgress(key)
    local group, map = self:GuideGroup(key), key:sub(1, 1) == "m" and tonumber(key:sub(2)) or nil
    local open, mine, line, done, total, skipped = {}, {}, {}, 0, 0, 0
    for _, x in ipairs(self:GuidePlan(key) or {}) do
        if type(x.qid) == "number" and not self:StepDone(x) then open[x.qid] = "todo" end
    end
    for _, qid in ipairs(self:SkippedIn(key)) do
        if type(qid) == "number" then open[qid] = "skipped" end -- not a place or a rare
    end
    local function add(qid)
        if mine[qid] or not (open[qid] or self:Status(qid) == "done") then return end
        mine[qid], line[#line + 1] = true, qid
        total = total + 1
        if open[qid] == "skipped" then skipped = skipped + 1 elseif not open[qid] then done = done + 1 end
    end
    for _, qid in ipairs(group.quests) do
        local counts
        if group.counts then counts = group.counts(qid) else counts = self:CategoryShown(qid) end
        if open[qid] or counts then add(qid) end
    end
    for _, qid in ipairs(map and self:QuestsTakingPlaceOn(map) or {}) do
        if open[qid] or self:CategoryShown(qid) then add(qid) end
    end
    local at = 1
    while line[at] do
        local qid = line[at]
        local q = self.Quests[qid]
        for _, before in ipairs({ q[F.pre_all] or {}, q[F.pre_any] or {}, { q[F.parent] or q[F.after], q[F.parent] and q[F.after] },
            { q[F.off_by] }, self:DoBefore(qid), self:FinishBefore(qid), self:RivalsOf(qid) }) do
            for _, id in ipairs(before) do if self.Quests[id] then add(id) end end
        end
        at = at + 1
    end
    return done, total, skipped
end

-- The top of the window: a tab for each guide that is open, then how much of the one you are on is done.
local drawTabs, createTabs
do
    local TAB_MIN, TAB_MAX = 56, 150 -- how narrow a tab gets before some go into the menu, and how wide
    local TAB_PAD, TAB_ICON, TAB_CLOSE, TAB_BOX = SPACE.s10, 14, SPACE.s16, SPACE.s24 -- TAB_BOX: a button beside them
    local tabs, tabMenu = {}, nil

    local function paintTab(tab, colors)
        Widget.SetTextColor(tab.label, colors.label)
        Widget.SetColor(tab.icon, colors.label)
    end
    local function placeTab(tab) -- its text ends at the X, where that shows
        local x = TAB_PAD + (tab.icon:IsShown() and TAB_ICON + SPACE.s6 or 0)
        local closing = tab.selected or tab.hovered
        tab.close:SetShown(closing or false)
        tab.label:SetPoint("LEFT", x, 0)
        tab.label:SetWidth(math.max(1, tab:GetWidth() - x - (closing and TAB_CLOSE + SPACE.s6 or SPACE.s6)))
    end
    local function makeTab()
        local tab = CreateFrame("Button", nil, tabRow)
        tab:SetHeight(TABS)
        tab:RegisterForClicks("LeftButtonUp", "MiddleButtonUp")
        tab.fill = Widget.AddRound(tab, "BACKGROUND", 0, Widget.RADIUS)
        Widget.PaintSlices(tab.fill, COLORS.selected, COLORS.selectedDeep)
        tab.edge = Widget.Line(tab, "BORDER", 0, "RIGHT", 0, COLORS.rule)
        tab.line = Widget.CreateTexture(tab, "ARTWORK")
        tab.line:SetHeight(Widget.TAB_LINE)
        tab.line:SetPoint("BOTTOMLEFT")
        tab.line:SetPoint("BOTTOMRIGHT")
        Widget.SetAccentGradient(tab.line, "HORIZONTAL")
        tab.icon = Widget.CreateTexture(tab, "ARTWORK")
        tab.icon:SetSize(TAB_ICON, TAB_ICON)
        tab.icon:SetPoint("LEFT", TAB_PAD, 0)
        tab.label = Widget.CreateText(tab, "TheQuestOneFontBody")
        tab.close = Widget.IconButton:New(tab, Widget.CLOSE, function() QCG:CloseGuide(tab.index) end):SetIconSize(12):SetRestColor(COLORS.textMuted)
        tab.close:SetSize(TAB_CLOSE, TAB_CLOSE)
        tab.close:SetPoint("RIGHT", -SPACE.s4, 0)
        function tab:Paint()
            Widget.FadeColors(self, { label = (self.selected or self.hovered) and COLORS.text or COLORS.textMuted }, paintTab)
            placeTab(self)
        end
        local function enter()
            tab.hovered = true
            tab:Paint()
            GameTooltip:SetOwner(tab, "ANCHOR_TOP")
            GameTooltip:AddLine(tab.name, 1, 1, 1)
            if tab.kind ~= tab.name then GameTooltip:AddLine(tab.kind, 0.7, 0.7, 0.7) end
            GameTooltip:AddLine(tab.selected and "Middle-click: close it" or "Click: go on with this guide. Middle-click: close it", 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end
        local function away() -- from the tab to its X is still on it
            GameTooltip:Hide()
            if tab:IsMouseOver() then return end
            tab.hovered = false
            tab:Paint()
        end
        tab:SetScript("OnEnter", enter)
        tab:SetScript("OnLeave", away)
        tab.close:HookScript("OnEnter", enter)
        tab.close:HookScript("OnLeave", away)
        tab:SetScript("OnClick", function(self, mouse)
            GameTooltip:Hide()
            if mouse == "MiddleButton" then QCG:CloseGuide(self.index) else QCG:SelectGuide(self.index) end
        end)
        return tab
    end

    -- Each as wide as its name while there is room. After that the others get narrower, never the one you are on; and when
    -- that isn't enough either, all of them are in a menu too.
    function drawTabs()
        local guides, now = {}, nil
        if QCG.OpenGuides then guides, now = QCG:OpenGuides() end
        local room = tabRow:GetWidth() - 2 * TAB_BOX - EDGE -- the + and the window's X
        local widths, sum = {}, 0
        for i, guide in ipairs(guides) do
            local tab = tabs[i] or makeTab()
            tabs[i] = tab
            tab.index, tab.selected = i, i == now
            tab.name, tab.kind = QCG:TabName(guide)
            tab.label:SetFontObject(tab.selected and "TheQuestOneFontBodyMedium" or "TheQuestOneFontBody")
            tab.label:SetText(tab.name)
            tab.icon:SetShown(guide.mode ~= "complete")
            QCG.SetGuideIcon(tab.icon, guide.mode)
            widths[i] = math.min(TAB_MAX, math.ceil(tab.label:GetUnboundedStringWidth()) + TAB_PAD + (tab.icon:IsShown() and TAB_ICON + SPACE.s6 or 0)
                + (tab.selected and TAB_CLOSE + SPACE.s8 or TAB_PAD))
            sum = sum + widths[i]
        end
        local own = widths[now or 0] or 0
        local all = #guides * TAB_MIN - TAB_MIN + own <= room
        if not all then room = room - TAB_BOX end
        local fits = all and #guides or 1 + math.floor((room - own) / TAB_MIN)
        -- The widest give way first, down to one width for all of those.
        local most, others = TAB_MAX, math.min(fits, #guides) - 1
        local first = all and 1 or math.max(1, now - fits + 1)
        while others > 0 and most > TAB_MIN do
            local total = own
            for i = first, first + others do if i ~= now then total = total + math.min(widths[i], most) end end
            if total <= room then break end
            most = most - 1
        end
        local x = 0
        for i, tab in ipairs(tabs) do
            local shown = guides[i] ~= nil and i >= first and i < first + fits
            tab:SetShown(shown)
            if shown then
                tab:SetWidth(i == now and own or math.min(widths[i], most))
                tab:ClearAllPoints()
                tab:SetPoint("LEFT", x, 0)
                Widget.SetRoundCorners(tab.fill, { [1] = x == 0 }) -- the first one stands in the window's corner
                Widget.ShowSlices(tab.fill, tab.selected)
                x = x + tab:GetWidth()
                tab.line:SetShown(tab.selected)
                tab:Paint()
            end
        end
        tabRow.more:SetShown(not all)
        if not all then
            tabRow.more:ClearAllPoints()
            tabRow.more:SetPoint("LEFT", x, 0)
            x = x + TAB_BOX
        end
        tabRow.add:ClearAllPoints()
        tabRow.add:SetPoint("LEFT", x + SPACE.s2, 0)
    end

    function createTabs()
        tabRow = CreateFrame("Frame", nil, frame)
        tabRow:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
        tabRow:SetSize(WIDTH - 2 * Widget.OUTLINE, TABS)
        Widget.PaintSlices(Widget.AddRound(tabRow, "BACKGROUND", 0, Widget.RADIUS, { [1] = true, [3] = true }), COLORS.chrome)
        Widget.AddSeparator(tabRow, "BOTTOM")
        tabRow.add = Widget.IconButton:New(tabRow, Widget.CLOSE, function() if QCG.ToggleSetup then QCG:ToggleSetup() end end, "Start another guide")
            :SetIconSize(18):MakeAccent()
        tabRow.add.icon:SetRotation(math.pi / 4) -- the X, turned, is a +
        tabRow.more = Widget.IconButton:New(tabRow, Widget.CHEVRON, function(self)
            local items, guides, now = {}, QCG:OpenGuides()
            for i, guide in ipairs(guides) do
                items[i] = { text = (QCG:TabName(guide)), checked = i == now, onClick = function() QCG:SelectGuide(i) end }
            end
            tabMenu = tabMenu or Widget.Menu:New(frame, 180)
            tabMenu:Toggle(self, "BOTTOMRIGHT", items)
        end, "All open guides"):SetIconSize(12):MakeAccent()
    end
    QCG.GuideTabs = function() return tabs, tabRow end -- for tools/test
end

local function setTitle(withBar)
    track:SetShown(withBar)
    local height = HEAD + (withBar and BAR_ROOM or 0)
    if height == TITLE then return end
    TITLE, TOP = height, height + EDGE
    frame.titleBar:SetHeight(TITLE - Widget.OUTLINE)
    pane:SetPoint("TOPLEFT", EDGE, -TOP)
    pane:SetHeight(HEIGHT - TOP - EDGE)
end
local function drawHeader()
    local key, mode = QCG.db.guideZone, QCG:GuideMode()
    local group = key and QCG:GuideGroup(key)
    drawTabs()
    setTitle(group ~= nil and mode ~= "level")
    if not group then
        sub:SetText(mode ~= "complete" and QCG:LegState() or "No guide open. The + above starts one")
        return
    end
    if mode == "level" then -- it takes what is worth it now, so there is nothing to count up to
        local quests, n = {}, 0
        for _, x in ipairs(QCG:GuideSteps()) do
            if not quests[x.qid] then quests[x.qid], n = true, n + 1 end
        end
        sub:SetText(n > 0 and string.format("Levelling, %d %s to do here", n, n == 1 and "quest" or "quests") or QCG:LegState() or "Levelling")
        return
    end
    local done, total, skipped = QCG:GuideProgress(key)
    local part = total > 0 and done / total or 1
    sub:SetText((mode == "dungeon" and "Dungeon guide, " or "") .. (total == 0 and "No quests to do here"
        or done == total and string.format("All %d quests done", total) or string.format("%d of %d quests done", done, total))
        .. (skipped > 0 and ", " .. skipped .. " skipped" or ""))
    bar:SetShown(part > 0)
    bar:SetWidth(math.max(BAR_WIDTH * part, Widget.BAR_THICKNESS))
    Widget.PaintSlices(bar.round, COLORS.accent, Widget.MixColors(COLORS.accent, COLORS.accentDeep, part), true)
end

-- The stop the guide is on: kept until its own steps are done, so it doesn't jump while you work.
-- Then the plan is checked, and its first stop is the next one.
-- The window and the compass both use it.
function QCG:CurrentStop()
    local key = self.db.guideZone
    local stop = currentStop
    if stop and stop.zone == key then
        local taking, going, lost = {}, false, false
        for _, x in ipairs(stop.steps) do
            if x.kind == "accept" then
                taking[x.qid] = true
                lost = lost or self:TakenInstead(x.qid) ~= nil -- you took the other one: what follows is different
                lost = lost or self.CANT_TAKE[self:Status(x.qid)] ~= nil -- its giver didn't offer it
            end
            if not x.optional and not self:StepDone(x) then
                going = true
                -- The quest failed or was dropped: it has to be taken again before this can be done.
                lost = lost or x.kind ~= "accept" and not x.fetch and not taking[x.qid] and self:Status(x.qid) ~= "active"
            end
        end
        if going and not lost then
            for i, x in ipairs(stop.steps) do -- the next place to look for a rare
                if x.errand and self:MoveErrand(x) and i == 1 then stop.spot = x.spot end
            end
            return stop
        end
        if not lost then
            local route = savedRoute(key)
            route.begun = self:GuideBegun(key) or stop.spot.map ~= nil and stop.spot.map == self:GuideMap(key)
            route.at = place(stop.spot) or route.at
        end
        self:CheckPlan()
    end
    if key then self:GuidePlan(key) end -- now, so that what is put in order below stays
    -- What was on the way and isn't done is due before the route leaves it.
    local before = stop and stop.zone == key and stop.owed or planCache.owed or {}
    planCache.owed = nil
    holdToRoute(before, {}, hereSpot())
    -- The others at the place you're at come before anything else.
    local last = stop and stop.zone == key and stop or planCache.last
    planCache.last = nil
    if not (last and last.hub) then last = nil end
    stop = key and nextStop(self:GuideSteps(), last) or nil
    if key then savedRoute(key).hub = last and { hub = place(last.hub), spot = place(last.spot), took = last.took } or nil end
    if stop then
        stop.zone, stop.owed = key, {}
        local own = {}
        for _, x in ipairs(stop.steps) do
            if x.optional then stop.owed[stepKey(x)] = true else own[stepKey(x)] = true end
        end
        for k in pairs(before) do
            if not own[k] then stop.owed[k] = true end
        end
        holdToRoute(stop.owed, own, stop.spot)
    end
    currentStop = stop
    return stop
end

-- The step to go to now: the first one of the current stop not yet done that has a place.
function QCG:CurrentStep()
    local stop = self.db.guideZone and self:CurrentStop()
    for _, x in ipairs(stop and stop.steps or {}) do
        if not x.optional and not self:StepDone(x) and x.spot and x.spot.map then return x, stop end
    end
    return nil, stop
end

-- A trip you skipped stays away while its step is the current one, and until you're in the zone it goes to.
local tripSkipped
-- The way from here to the current step when it is a trip: rides, and the walk to its zone (Travel.lua). Second value: on a flight now.
function QCG:TravelNow()
    local step, stop = self:CurrentStep()
    if step and step.spot and step.spot.inside and IsInInstance and IsInInstance() then return {} end -- you're in
    if tripSkipped then
        if stop and (stop == tripSkipped.stop or stop.spot.map == tripSkipped.map
            and C_Map.GetBestMapForUnit("player") ~= tripSkipped.map) then return {} end
        tripSkipped = nil
    end
    if not self.RouteFromHere then return {} end -- a new file: missing until the game is restarted
    local rides, flying = self:RouteFromHere(step and step.spot)
    return step and self:WithWalk(rides, hereSpot(), step.spot) or rides, flying
end

-- Later objectives whose mobs you are among are done with the step you're on, for as long as you are
-- there. They stay in the plan, and the step is done without them. Whether that changed anything.
function QCG:JoinHere()
    local step, stop = self:CurrentStep()
    if not step then return false end
    local legs, flying = self:TravelNow()
    local away = flying or #legs > 0
    local changed, has = false, {}
    for i = #stop.steps, 1, -1 do
        local x = stop.steps[i]
        local stays
        if x.errand then stays = x.joined and self:RareSeen(x.target.ents[1][2]) else stays = x.joined and not away and self:InStepArea(x.target or x.starter, true) end
        if x.joined and not stays then
            table.remove(stop.steps, i)
            changed = true
        else
            has[stepKey(x)] = true
        end
    end
    if away then return changed end
    for _, x in ipairs(self:GuideSteps()) do
        local target = x.target or x.starter
        local here
        if x.errand == "rare" then here = self:RareSeen(target.ents[1][2]) -- it turned up
        else here = target and not isTalk(x) and gathers(x) and self:InStepArea(target) end
        if here and not has[stepKey(x)] and doableNow(x) then
            local copy = {}
            for k, v in pairs(x) do copy[k] = v end
            copy.optional, copy.there, copy.joined = true, true, true
            stop.steps[#stop.steps + 1] = copy
            changed = true
        end
    end
    return changed
end

-- Whether a step of the stop you're on is part of the step itself, and not only near it or on the way there.
local function isMain(stop, x)
    return not x.optional or x.there and stop.steps[1] and gathers(stop.steps[1])
end

-- What there is to do for some steps on a map, as the maps show it (Map.lua): a section for each person, and
-- for each group of mobs or things, { id, icon, steps, spots, at }. `spots` are the places to search when they
-- spread out, `at` the one place when they aren't. `pin` is where the game itself puts the quest.
local ONE_PLACE = 30 -- yards: this near each other, spawns are one place
local FAR_OFF = 400 -- yards: the game's place this far from all of ours says that ours are wrong

-- Where the game's own map has each quest of the log: { [quest] = place }. Asked at most once a second.
local gamePins = {}
local function pinsOn(map)
    local kept = gamePins[map]
    if kept and GetTime() - kept.at < 1 then return kept.pins end
    local pins = {}
    local ok, list = pcall(function() return C_QuestLog.GetQuestsOnMap(map) end)
    for _, p in ipairs(ok and list or {}) do
        if p.questID and p.x and p.y and p.x > 0 and p.x < 1 and p.y > 0 and p.y < 1 then
            pins[p.questID] = spot(map, p.x * 100, p.y * 100)
        end
    end
    gamePins[map] = { at = GetTime(), pins = pins }
    return pins
end

-- The game has one place per quest, for one of its objectives: the one that is done nearest to it.
-- Nil when that isn't this step's. Second value: how far that is.
local function pinFor(x, map)
    local pin = not x.errand and x.target and pinsOn(map)[x.qid]
    if not (pin and pin.cont) then return end
    local best, bestD
    for _, target in ipairs(objectiveTargets(x.qid)) do
        if not QCG:ObjectiveDone(x.qid, target) then
            for _, sp in ipairs(target.spots) do
                local d = sp.map == map and distance(pin, sp)
                if d and (not bestD or d < bestD) then best, bestD = target, d end
            end
        end
    end
    if best and best.label == x.target.label then return pin, bestD end
end

local function sectionsOf(steps, map)
    local out, byId = {}, {}
    local function add(id, icon, x, spots, at)
        local s = byId[id]
        if not s then
            s = { id = id, icon = icon, steps = {}, spots = spots, at = at }
            byId[id], out[#out + 1] = s, s
        elseif s.icon ~= icon then
            s.icon = at and isTalk(x) and "talk" or "loot" -- hands in and takes, or kills and loots
        end
        s.steps[#s.steps + 1] = x
    end
    for _, x in ipairs(steps) do
        local target = x.target or x.starter
        if x.spot and x.spot.inside then
            if x.spot.map == map then add("door", "goto", x, nil, x.spot); byId.door.icon = "goto" end
        elseif isTalk(x) then
            local kind = x.kind == "turnin" and select(6, QCG:EnderOf(x.qid)) or x.kind == "accept" and (x.giver or (QCG:StarterOf(x.qid)))
            if x.spot and x.spot.map == map and x.spot.cont then
                add("at " .. x.spot.x .. " " .. x.spot.y, kind == "obj" and "use" or x.kind == "turnin" and "turnin" or "talk", x, nil, x.spot)
            end
        elseif target and not (x.starter and QCG:ItemCount(x.starter.item) > 0) then
            local here, one, ents = {}, true, {}
            for _, sp in ipairs(target.spots) do
                if sp.map == map and sp.cont then
                    here[#here + 1] = sp
                    one = one and distance(here[1], sp) <= ONE_PLACE
                end
            end
            for i, e in ipairs(target.ents or {}) do ents[i] = e[1] .. e[2] end
            table.sort(ents)
            if #here > 0 then
                local pin, off = pinFor(x, map)
                if pin and off > FAR_OFF then here[#here + 1], one = pin, false end
                local id = ents[1] and table.concat(ents, " ") or stepKey(x)
                add(id, howFor(x, target).icon, x, not one and here or nil, one and here[1] or nil)
                if not one then byId[id].pin = byId[id].pin or pin end
                if x.errand == "rare" then byId[id].paths = QCG:RarePaths(target.ents[1][2], map) end
            end
        end
    end
    return out
end

-- The step you're on, for the maps: a key that says whether it changed, the map, and its sections. Nil when
-- there is nothing to show.
function QCG:StepPlaces()
    local stop = frame and frame:IsShown() and self.db.guideZone and self:CurrentStop()
    if not stop then return end
    local legs, flying = self:TravelNow()
    local leg = legs[1]
    if flying then return end
    if leg and leg.how ~= "Walk" then
        if not (leg.from.map and leg.from.cont) then return end
        return "trip " .. leg.from.name .. leg.from.map, leg.from.map,
            { { id = "trip", icon = leg.how:lower(), title = leg.from.name, steps = {}, at = leg.from } }
    end
    local map = stop.spot.map
    if not map then return end
    local steps, extra = {}, {}
    for _, x in ipairs(stop.steps) do
        if not self:StepDone(x) then table.insert(isMain(stop, x) and steps or extra, x) end
    end
    local sections, key, byId = sectionsOf(steps, map), "m" .. map, {}
    for _, s in ipairs(sections) do byId[s.id] = s end
    -- What is on the way, or to do while you're here, is shown too, but the compass doesn't go by it. The same mobs
    -- or person as for the step itself have one icon.
    for _, s in ipairs(sectionsOf(extra, map)) do
        local same = byId[s.id]
        if same then
            for _, x in ipairs(s.steps) do table.insert(same.steps, x) end
        else
            s.extra = true
            sections[#sections + 1] = s
        end
    end
    if #sections == 0 then return end
    for _, s in ipairs(sections) do
        if s.extra then key = key .. " +" end
        for _, x in ipairs(s.steps) do key = key .. " " .. stepKey(x) end
        if s.pin then key = key .. "@" .. s.pin.x .. "," .. s.pin.y end
    end
    return key, map, sections
end

-- What a section is, in a tooltip: the person and what to do there, or each quest and its line in the guide.
-- Returns a name for it.
function QCG:SectionTooltip(tt, s)
    if s.title then tt:AddLine(s.title, 1, 1, 1); return s.title end
    local name, last
    local r, g, b = unpack(COLORS.textMuted)
    for _, x in ipairs(s.steps) do
        for _, line in ipairs(self:StopLines({ steps = { x }, spot = x.spot or s.at }, false)) do
            if line.giver then
                if last ~= line.text then tt:AddLine(line.text, 1, 1, 1); last = line.text end
            else
                if not isTalk(x) and not x.errand and last ~= x.qid then tt:AddLine(painted("quest", self:Name(x.qid))); last = x.qid end
                tt:AddLine(line.text or line.heading, r, g, b, true)
            end
        end
        name = name or isTalk(x) and x.spot.label or self:Name(x.qid)
    end
    return name
end

-- The mobs, people and objects everything you're to do now is done with, on the way too: what the radar looks
-- out for (Compass.lua). A set of "n" and NPC ids, and "o" and object ids.
function QCG:WantedNear()
    local out, stop = {}, self.db.guideZone and self:CurrentStop()
    for _, x in ipairs(stop and stop.steps or {}) do
        local target = x.target or x.starter
        if target and not isTalk(x) and not self:StepDone(x) then
            for _, e in ipairs(target.ents or {}) do out[e[1] .. e[2]] = true end
        end
    end
    return out
end

-- Points the compass at the current step, or at the flight master or boat that takes you there.
function QCG:UpdateGuideTarget()
    if not (self.db and self.db.arrow and frame and frame:IsShown()) then return end
    local step, stop = self:CurrentStep()
    local cur = self:GetTarget()
    if not step then -- nothing to point at
        if cur and cur.source == "guide" then self:ClearTarget() end
        return
    end
    local legs, flying = self:TravelNow()
    local leg = not flying and legs[1]
    if leg and leg.how == "Walk" then leg = nil end -- on foot: straight to the step
    local key = tostring(stop) .. ":" .. step.kind .. step.qid .. (step.target and step.target.label .. (step.target.ents and step.target.ents[1] and step.target.ents[1][2] or "") or "")
        .. (leg and (":" .. leg.how .. leg.from.name .. leg.to.name) or "")
    if step.errand then key = key .. ":" .. step.spot.x .. ":" .. step.spot.y end -- a rare has several places to look
    if cur and cur.source == "guide" and cur.step == key then return end
    if leg then
        local text = self:BoardText(leg)
        self:SetTarget(leg.from.map, leg.from.x, leg.from.y, text:sub(1, 1):upper() .. text:sub(2), self:RideText(leg), "guide")
        self:GetTarget().step = key
        return
    end
    local title = nextAction(step)
    local sub = stepText(step)
    self:SetTarget(step.spot.map, step.spot.x, step.spot.y, title, sub, "guide", step.target or step.starter)
    self:GetTarget().step = key
end

---------------------------------------------------------------------- prep
-- Whether an item can be sold from one player to another. The game says so once it has loaded the item
-- (not when it binds when picked up, or is a quest item); until then it goes by the class: not a quest item (12).
local BINDS, BOUND = 14, { [1] = true, [4] = true } -- which value of GetItemInfo it is, and the kinds of binding
local loading = {}
local function tradable(id)
    local item, get = QCG.Items[id], C_Item and C_Item.GetItemInfo or GetItemInfo
    local binds = get and select(BINDS, get(id))
    if type(binds) == "number" then return not BOUND[binds] end
    if not loading[id] and C_Item and C_Item.RequestLoadItemDataByID then
        loading[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
    return item ~= nil and item[5] ~= 12 and item[5] ~= -1
end

-- Items the steps need that can be bought instead of found: what an objective wants, what a quest starts from
-- and what else it needs. { prep = itemID, count (nil when not known), quests = {names}, vendor }. Left out
-- once your bags hold enough. Without the auction house, only what a vendor sells.
function QCG:PrepItems(steps)
    local need, order, seen = {}, {}, {}
    local function add(id, count, qid)
        if not (self.Items[id] and tradable(id)) then return end
        local e = need[id]
        if not e then
            local vendors = self.Items[id][6]
            e = { prep = id, count = 0, quests = {}, vendor = vendors and vendors[1] }
            need[id] = e
            order[#order + 1] = e
        end
        e.count = e.count + (count or 1)
        e.unknown = e.unknown or not count
        e.quests[#e.quests + 1] = self:Name(qid)
    end
    for _, x in ipairs(steps) do
        local t = x.kind == "do" and x.target or x.starter
        if t and t.item then add(t.item, t.count or 1, x.qid) end
        if not x.errand and x.kind ~= "turnin" and not seen[x.qid] then
            seen[x.qid] = true
            for _, id in ipairs(self:Get(x.qid, "need") or {}) do add(id, nil, x.qid) end
        end
    end
    local out = {}
    for _, e in ipairs(order) do
        if QCG:ItemCount(e.prep) < e.count and (e.vendor or QCG:Option("auction")) then out[#out + 1] = e end
    end
    return out
end

---------------------------------------------------------------------- clean-up
-- Quest items in your bags that nothing needs any more: every quest that uses them is done, closed or
-- not for this character, and none of them can be done again. Only true quest items, never gear or goods.
local usersOf -- quest item -> the quests that use it, built once
local SPENT = { done = true, missed = true, other = true, unavailable = true }
function QCG:LeftoverItems()
    if not usersOf then
        usersOf = {}
        for qid, q in pairs(self.Quests) do
            for _, id in ipairs(q[F.qitems] or {}) do
                if self:IsQuestItem(id) then
                    usersOf[id] = usersOf[id] or {}
                    table.insert(usersOf[id], qid)
                end
            end
        end
    end
    local out = {}
    for id, quests in pairs(usersOf) do
        local count = self:ItemCount(id)
        if count > 0 then
            local finished, keep
            for _, qid in ipairs(quests) do
                local s = self:Status(qid)
                if s == "done" then finished = finished or qid end
                if not SPENT[s] or self:IsInLog(qid) or self:IsRepeatable(qid) then keep = true; break end
            end
            if finished and not keep then out[#out + 1] = { destroy = id, count = count, qid = finished } end
        end
    end
    table.sort(out, function(a, b) return a.destroy < b.destroy end)
    return out
end

-- Destroys one stack of a leftover quest item. The game allows one for each click, and only from the
-- click itself, so nothing here waits or asks. Checked again first: it must still be a leftover, and
-- what is on the cursor must be that item. Returns whether it went, and what to say if not.
function QCG:DestroyLeftover(id)
    if InCombatLockdown() then return false, "not in combat" end
    if GetCursorInfo() or (SpellIsTargeting and SpellIsTargeting()) then return false, "put down what's on your cursor first" end
    local still
    for _, e in ipairs(self:LeftoverItems()) do still = still or e.destroy == id end
    if not still then return false, "a quest needs it, or it's gone" end
    for bag = 0, 5 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == id and not info.isLocked then
                C_Container.PickupContainerItem(bag, slot)
                local kind, held = GetCursorInfo()
                if kind == "item" and held == id then DeleteCursorItem() end
                if not GetCursorInfo() then return kind == "item" and held == id, "the game didn't let go of it" end
                ClearCursor() -- refused: back in the bag
                return false, "the game won't let it be destroyed"
            end
        end
    end
    return false, "it isn't in your bags"
end

-- The NPCs or mobs an objective is done with, nearest first: whom its line targets.
local TARGETS = 4
local function targetNames(x, target)
    if not (x.who and x.who.spot == x.spot) then
        local how = howTo(target, x.spot, TARGETS)
        x.who = { spot = x.spot, names = how.kind ~= "object" and #how.names > 0 and how.names or false }
    end
    return x.who.names or nil
end

---------------------------------------------------------------------- the actions of a stop
local LINE_ICON = { monster = "kill", item = "loot", object = "use" } -- the game's objective types

-- "4/10" for an objective that needs more than one, or nil.
local function countText(have, need)
    have, need = tonumber(have), tonumber(need)
    return need and need > 1 and math.min(have or 0, need) .. "/" .. need or nil
end

-- The game's own words for an objective, with its count apart: "Kobold Vermin slain", "4", "10".
local function splitCount(text)
    local have, need = text:match("(%d+)%s*/%s*(%d+)")
    if not have then return text end
    local rest = text:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
    return rest, have, need
end

-- An objective in a few words: "Kill A or B for C", "Kill A and others for C", "Collect C from D".
local function objectiveText(x, t)
    local h = howFor(x, t)
    if t.verb == "go" then return t.name end
    if not h.how then return t.label end
    local many = h.more or #h.names > 2
    return doText({ target = t, spot = x.spot }, 2, painted,
        { how = h.how, kind = h.kind, names = many and { h.names[1] } or h.names, more = many })
end

-- The lines for an objective step: one, "Kill Kobold Vermin 4/10", or one for each of the quest's
-- objectives in the game's words when the data can't say which of them it is.
local function objectiveLines(x, add)
    -- A finished one has its whole count: the game can be late with its own, or never move it.
    local function line(icon, text, have, need, done)
        if need then text = text .. " " .. (done and need or have) .. "/" .. need end
        add({ icon = icon, text = text, done = done })
    end
    local t, done = x.target or x.starter, QCG:StepDone(x)
    if x.errand then return line(howFor(x, t).icon, objectiveText(x, t), nil, nil, done) end
    local live = QCG:IsInLog(x.qid) and QCG:LiveObjectives(x.qid) or {}
    if t and t.name then
        local own, have, need = x.target and lineFor(live, t.name), nil, nil
        if own then _, have, need = splitCount(own[1]) end
        if not need and t.verb ~= "go" then
            need = t.count or 1
            have = t.item and math.min(QCG:ItemCount(t.item), need) or 0
        end
        if x.starter then done = done or have >= need end
        line(howFor(x, t).icon, objectiveText(x, t), have, need, done)
        return
    end
    for _, o in ipairs(live) do
        local text, have, need = splitCount(o[1])
        line(LINE_ICON[o[3] or ""] or "explore", text, have, need, o[2] and true or done)
    end
    if #live == 0 then
        local text = QCG:Get(x.qid, "obj_text")
        line("explore", text and text[1] or t and t.label or "Do the quest's objectives", nil, nil, done)
    end
end

-- Who gives a quest, or what it starts from.
local function giverName(qid)
    local kind, id = QCG:StarterOf(qid)
    if kind == "npc" then return QCG:NpcName(id) elseif kind == "obj" then return QCG:ObjectName(id) end
    return kind == "item" and "Starts from " .. QCG:ItemName(id) or "Not known who gives it"
end

-- A button to skip each quest of the step that is one for a group, under that quest's lines. Not in the
-- guide of a dungeon or raid, where they all are, and not when it is all the step is for: then the button
-- in the header does that.
local function skipLines(stop, lines)
    local seen, only = {}, nil
    for _, x in ipairs(stop.steps) do
        if not x.optional and not QCG:StepDone(x) then only = (only == nil or only == x.qid) and x.qid end
    end
    if only then seen[only] = true end
    for _, x in ipairs(stop.steps) do
        local kind = not seen[x.qid] and x.kind ~= "turnin" and not QCG:StepDone(x) and QCG:GroupKind(x.qid)
        if kind and (kind == "elite" or kind == "group" or (QCG.db.guideZone or ""):sub(1, 1) == "m") then
            seen[x.qid] = true
            local at = #lines
            for n, line in ipairs(lines) do
                if line.choice == x.qid or not line.choice and not line.giver and line.x and line.x.qid == x.qid then at = n end
            end
            table.insert(lines, at + 1, { skip = x.qid, x = { qid = x.qid }, text = "Skip " .. kind .. " quest" })
        end
    end
end

-- One line for each action at a stop, in order: { icon, text, count, done, note, x }. What several
-- quests at one giver need comes under a header with the name, ticked once all of it is done. Objectives
-- have a line each, with who to kill or what to use and the count.
-- `current`: the stop you're on, which has notes too.
function QCG:StopLines(stop, current)
    local lines, giver = {}, nil
    -- The quests to choose between, under the other lines of the one who gives it. A click picks one.
    local toChoose = {}
    local function choices()
        for _, c in ipairs(toChoose) do
            lines[#lines + 1] = { heading = "Choose one. Taking it closes the others." }
            local opens, differ = {}, false
            for i, qid in ipairs(c.ids) do
                opens[i] = onlyThrough(qid)
                differ = differ or opens[i] ~= opens[1]
            end
            for i, qid in ipairs(c.ids) do
                local _, _, _, _, _, area = self:StarterOf(qid)
                local from = giverName(qid) .. (area and ", " .. self:ZoneName(area) or "")
                local st, reason = self:Status(qid)
                lines[#lines + 1] = { icon = "accept", text = painted("quest", self:Name(qid)), x = c.x, choice = qid, under = true,
                    note = from .. (st ~= "available" and reason and ". " .. reason or "")
                        .. (differ and ". Leads to " .. (opens[i] == 0 and "no" or opens[i]) .. " more quest" .. (opens[i] == 1 and "" or "s") or ""),
                    count = self:IsPicked(qid) and "picked" or nil }
            end
        end
        toChoose = {}
    end
    -- Returns what to say when the data doesn't know who it is.
    local function giverLine(x, kind, unknown)
        local name = x.spot and x.spot.label
        if not (kind and name and name ~= "?") then giver = nil; return unknown end
        if not (giver and giver.giver == kind .. name) then
            choices()
            local lost = not (x.spot and x.spot.map) -- in a dungeon, or not in the data
            giver = { note = lost and (x.spot.area and "In " .. self:ZoneName(x.spot.area) or "Not known where") or nil, icon = kind == "obj" and "use" or "talk", giver = kind .. name, done = true, x = x, names = kind == "npc" and { name } or nil,
                text = painted(kind == "obj" and "object" or "friend", name) }
            lines[#lines + 1] = giver
        end
        giver.done = giver.done and self:StepDone(x)
    end
    for _, x in ipairs(stop.steps) do
        if x.kind == "accept" and self:IsFailed(x.qid) then
            lines[#lines + 1] = { icon = "cross", text = "Abandon " .. painted("quest", self:Name(x.qid)), x = x,
                note = current and "It failed: take it again" or nil }
        end
    end
    -- What is done is gone, except among several things to kill, loot or gather for: there it is ticked.
    local todo = {}
    for _, x in ipairs(stop.steps) do
        if not self:StepDone(x) or x.kind == "do" and gathers(x) then todo[#todo + 1] = x end
    end
    for _, x in ipairs(todo) do
        -- Another one taken in its place is what was accepted.
        local done, quest = self:StepDone(x), painted("quest", self:Name(x.kind == "accept" and self:TakenInstead(x.qid) or x.qid))
        local function add(line)
            line.x, line.under = x, giver ~= nil or nil
            line.names = line.names or giver and giver.names
            lines[#lines + 1] = line
            return line
        end
        local why -- why it is in the guide is in its tooltip
        if x.kind == "accept" then
            local loot = x.starter and not done and self:ItemCount(x.starter.item) == 0
            if x.starter then giver = nil else why = giverLine(x, x.giver or (self:StarterOf(x.qid)), "Not known who gives it") end
            local ids = not done and not loot and self:ChoicesOf(x.qid)
            if loot then -- the item first; with it in your bags, taking the quest is what is left
                objectiveLines(x, function(line)
                    line.names = targetNames(x, x.starter)
                    line.note = current and "Starts a quest" or nil
                    add(line)
                end)
            elseif ids then toChoose[#toChoose + 1] = { x = x, ids = ids }
            else add({ icon = "accept", text = "Accept " .. quest, done = done, note = why }) end
        elseif x.kind == "turnin" then
            why = giverLine(x, (select(6, self:EnderOf(x.qid))), "Not known who takes it")
            local early = current and not done and self:IsInLog(x.qid) and not self:IsLogComplete(x.qid)
            add({ icon = "turnin", text = "Turn in " .. quest, done = done,
                note = early and "Its objectives aren't done yet" or why, warn = early })
        elseif x.errand == "flight" then
            giverLine(x, "npc")
            add({ icon = "fly", text = x.target.does:gsub("flight %l+", function(what) return painted("object", what) end), done = done })
        else
            giver = nil
            objectiveLines(x, function(line)
                line.names = not line.done and x.target and targetNames(x, x.target) or nil
                if x.errand == "auction" then line.names, line.note = { x.spot.label }, "What is on the list above" end
                add(line)
            end)
        end
    end
    choices()
    if current then skipLines(stop, lines) end
    return lines
end

-- The stop you're on as the steps it is shown as, each a section: { steps, title }. They are all to be done
-- now, but only what you kill, loot or gather for at the same place at the same time shares one.
local function parts(stop)
    local main, ready, here, way = { steps = {} }, {}, { steps = {}, title = "While you're here" }, { steps = {}, title = "On the way" }
    local killing = stop.steps[1] and gathers(stop.steps[1])
    for _, x in ipairs(stop.steps) do
        if x.starter and not QCG:StepDone(x) and QCG:ItemCount(x.starter.item) > 0 then
            ready[#ready + 1] = { steps = { x } } -- the item is in your bags: only the quest to take
        else
            local part = (not x.optional or killing and x.there) and main or x.there and here or way
            table.insert(part.steps, x)
        end
    end
    local out = {}
    if #main.steps > 0 then out[1] = main end
    for _, part in ipairs(ready) do out[#out + 1] = part end
    for _, part in ipairs({ here, way }) do
        local left = false
        for _, x in ipairs(part.steps) do left = left or not QCG:StepDone(x) end
        if left then out[#out + 1] = part end
    end
    return out
end

-- The rides of one trip as lines. `flying`: already in the air on the first.
local function rideLines(legs, flying)
    local lines = {}
    for i, leg in ipairs(legs) do
        local walk = leg.how == "Walk"
        if not walk and not (flying and i == 1) then
            lines[#lines + 1] = { icon = "goto", text = "Go to " .. QCG:BoardText(leg, painted), note = leg.how == "Fly" and leg.from.name or nil,
                leg = leg, names = leg.how == "Fly" and leg.from.npc and { leg.from.npc } or nil }
        end
        lines[#lines + 1] = { icon = walk and "goto" or leg.how:lower(), text = QCG:RideText(leg, painted), leg = leg }
        if leg.unread then break end -- where to fly is known once you have seen it
    end
    return lines
end

-- A long shopping list is cut short until you open it, so it doesn't push the current step away.
local PREP_LINES = 4
local prepOpen, skippedOpen = false, false

-- What the window shows, as sections: what to buy first, the step you're on (a trip is a step of its
-- own), quest items to destroy, then the steps after that in order.
local function sections(steps, stop)
    local out = {}
    local prep = QCG:PrepItems(steps)
    if #prep > 0 then
        local lines = {}
        for i, e in ipairs(prep) do
            if not prepOpen and i == PREP_LINES and #prep > PREP_LINES then
                lines[i] = { text = "Show " .. #prep - i + 1 .. " more to buy", open = "prep" }
                break
            end
            lines[i] = { icon = "buy", text = "Buy " .. painted("item", QCG:ItemName(e.prep)), prep = e,
                count = countText(QCG:ItemCount(e.prep), e.count),
                note = e.vendor and "Sold by " .. QCG:NpcName(e.vendor) or nil, names = e.vendor and { QCG:NpcName(e.vendor) } or nil }
        end
        out[#out + 1] = { title = "Prep: buy before you start", lines = lines }
    end
    local function trip(legs, flying, current)
        out[#out + 1] = { title = "Travel to " .. legs[#legs].to.name, current = current, lines = rideLines(legs, flying) }
    end
    local place
    function place(g, current)
        if g == stop then
            for _, part in ipairs(parts(stop)) do
                part.spot, part.now = stop.spot, true
                place(part, current)
            end
            return
        end
        local away, lines = awayZone(g.spot), QCG:StopLines(g, g.now)
        if g.title then
            out[#out + 1] = { title = g.title, aside = true, current = current, lines = lines }
            return
        end
        if lines[1] and lines[1].giver then -- the name is the header, with the zone under it
            lines[1].note, lines[1].warn = away or lines[1].note, true
            out[#out + 1] = { current = current, lines = lines }
            return
        end
        out[#out + 1] = { title = away, outside = away ~= nil, tag = g.steps[1].finishElsewhere and "ends elsewhere" or nil,
            current = current, lines = lines }
    end
    local legs, flying = QCG:TravelNow()
    if stop and #legs > 0 then trip(legs, flying, true) end
    if stop then place(stop, #legs == 0) end
    local lines = {}
    for i, e in ipairs(QCG:LeftoverItems()) do
        lines[i] = { icon = "destroy", text = "Destroy " .. painted("item", QCG:ItemName(e.destroy)),
            count = e.count > 1 and "x" .. e.count or nil, note = "From " .. QCG:Name(e.qid), destroy = e.destroy, x = { qid = e.qid } }
    end
    if #lines > 0 then out[#out + 1] = { title = "Clean up: click an item to destroy it", lines = lines } end
    -- What comes after, with the flights and boats worth taking between.
    local onIt, rest = {}, {}
    for _, x in ipairs(stop and stop.steps or {}) do
        onIt[stepKey(x)] = true -- what's on the way too: it only becomes a step if you leave it unfinished
    end
    for _, x in ipairs(stop and stop.after or {}) do -- the others at this place come next
        if not QCG:StepDone(x) then rest[#rest + 1] = x; onIt[stepKey(x)] = true end
    end
    for _, x in ipairs(steps) do
        if not onIt[stepKey(x)] then rest[#rest + 1] = x end
    end
    local at = stop and stop.spot
    for _, g in ipairs(groupSteps(rest)) do
        local ride = at and at.cont and QCG.Route and QCG:WithWalk(QCG:Route(at, g.spot), at, g.spot) or {}
        if #ride > 0 then trip(ride) end
        place(g)
        if g.spot.cont then at = g.spot end
    end
    local skipped = QCG:SkippedIn(QCG.db.guideZone)
    if #skipped > 0 then
        local put = {}
        if skippedOpen then
            for i, qid in ipairs(skipped) do
                put[i] = { icon = "replan", text = "Put back " .. painted("quest", QCG:Name(qid)), unskip = qid }
            end
        else
            put[1] = { text = #skipped .. " skipped", open = "skipped" }
        end
        out[#out + 1] = { lines = put }
    end
    return out
end

-- Marks what is to be done now in a section you're on, which is what is highlighted: of a talk or a trip
-- the first line not done yet (all of a choice), of objectives all of them.
local function markActive(s)
    local first, inTurn
    for _, line in ipairs(s.lines) do
        if not line.giver and not line.skip and not line.done then
            inTurn = line.leg or line.x and isTalk(line.x) or line.heading
            line.active = not inTurn or not first or first.choice and line.choice and first.x == line.x or false
            first = first or not line.heading and line or nil
        end
    end
    s.active = not inTurn -- its title too
end

---------------------------------------------------------------------- drawing
-- Cells of Media/GuideIcons.tga (tools/media/make_icon_sheets.py draws it), and each icon's colour.
local ICONS = {}
for i, name in ipairs({ "talk", "accept", "turnin", "kill", "loot", "use", "explore", "fly",
    "boat", "zeppelin", "tram", "goto", "buy", "destroy", "tick", "cross", "replan", "skip", "place", "rare",
    "route", "complete", "dungeon", "level", "automation" }) do
    local col, row = (i - 1) % 8, math.floor((i - 1) / 8)
    ICONS[name] = { col / 8, (col + 1) / 8, row / 4, (row + 1) / 4 }
end
ICONS.skycutter = ICONS.zeppelin
local SHEET = "Interface\\AddOns\\TheQuestOne\\Media\\GuideIcons"
local function setIcon(tex, name)
    tex:SetTexture(SHEET)
    tex:SetTexCoord(unpack(ICONS[name] or ICONS["goto"]))
end
QCG.SetGuideIcon, QCG.GUIDE_SHEET = setIcon, SHEET -- for the maps, the radar and the guide setup

local HEAD_HEIGHT, LINE_MIN, SKIP_HEIGHT = SPACE.s32, SPACE.s28, 24
local CARD_GAP = SPACE.s10
local RIM, BAR = 2, 3 -- from a card's edge to its rows, clear of its round corners; the bar beside what is to be done now
local INSET, ICON = Widget.CARD_PAD, 16 -- a row's room at each end, and the size of its icon
local TEXT_X, RIGHT = INSET + ICON + SPACE.s8, 56 -- where a line's text starts, and the room kept for its count or tick
local ROW = PANE - 2 * RIM
local rows, cards, drawn = {}, {}, {} -- frames in use, and the flat list they show
local BAND_PAD = SPACE.s8 -- over and under the item buttons, in the band along the bottom
local strip = 0 -- the height of the buttons in it (Buttons.lua)
local heights = {} -- by text: measuring is the slow part
local measure

local function lineHeight(line)
    if line.giver then return HEAD_HEIGHT end
    if line.heading then return LINE_MIN end
    if line.skip then return SKIP_HEIGHT + SPACE.s12 end
    local width = ROW - TEXT_X - RIGHT
    local key = line.text .. "\n" .. (line.note or "")
    if not heights[key] then
        measure.text:SetWidth(width)
        measure.note:SetWidth(width)
        measure.text:SetText(line.text)
        measure.note:SetText(line.note or "")
        heights[key] = math.max(LINE_MIN, math.ceil(measure.text:GetStringHeight())
            + (line.note and math.ceil(measure.note:GetStringHeight()) + 2 or 0) + SPACE.s12)
    end
    return heights[key]
end

local function rowHeight(r)
    if r.line then return lineHeight(r.line) end
    return RIM + (r.last and CARD_GAP or r.head and HEAD_HEIGHT or 0)
end

local rowEnter, rowClick, showSkip
local function makeRow()
    local row = CreateFrame("Button", nil, pane)
    row:SetScript("OnEnter", rowEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", rowClick)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetWidth(ROW)
    Widget.SetFlat(row, COLORS.clear) -- what is to be done now is filled
    Widget.AddRowHighlight(row)
    row.rule = Widget.Line(row, "BORDER", 0, "TOP", 0, COLORS.rule) -- between the rows of a card
    row.bar = Widget.Line(row, "BORDER", 1, "LEFT", 0, COLORS.accent)
    row.bar:SetWidth(BAR)
    row.icon = Widget.CreateTexture(row, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.name = Widget.CreateText(row, "TheQuestOneFontH1") -- a card's heading: who it is with, or its title
    row.name:SetPoint("LEFT", TEXT_X, 0)
    row.place = Widget.CreateText(row, "TheQuestOneFontSmall")
    row.place:SetPoint("LEFT", row.name, "RIGHT", SPACE.s8, 0)
    row.place:SetPoint("RIGHT", -INSET, 0)
    row.text = Widget.CreateText(row, "TheQuestOneFontBody")
    row.text:SetPoint("TOPLEFT", TEXT_X, -SPACE.s8)
    row.text:SetSpacing(4)
    row.note = Widget.CreateText(row, "TheQuestOneFontSmall")
    row.note:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -2)
    for _, fs in ipairs({ row.text, row.note }) do
        fs:SetWidth(ROW - TEXT_X - RIGHT)
        fs:SetWordWrap(true)
    end
    row.right = Widget.CreateText(row, "TheQuestOneFontBody", "RIGHT")
    row.right:SetPoint("TOPRIGHT", -INSET, -SPACE.s8)
    row.tick = Widget.CreateTexture(row, "ARTWORK", 0, Widget.CHECK)
    row.tick:SetSize(12, 12)
    row.tick:SetPoint("TOPRIGHT", -INSET, -SPACE.s8)
    Widget.SetColor(row.tick, COLORS.positive)
    return row
end

-- Plans again after a quest was skipped or put back.
local function planAgain(how)
    GameTooltip:Hide()
    if QCG.ForgetRoutes then QCG:ForgetRoutes() end
    QCG:GuidePlan(QCG.db.guideZone, how == "keep" and how or true)
    QCG:RefreshGuide()
    QCG:UpdateGuideTarget()
end

-- Leaves quests out of the guide, with those that need them.
local function skip(...)
    local before, gone, names = {}, 0, {}
    for _, x in ipairs(QCG:GuideSteps()) do before[x.qid] = true end
    for i, qid in ipairs({ ... }) do
        QCG:SkipQuest(qid, QCG.db.guideZone)
        names[i] = QCG:Name(qid)
    end
    planAgain("keep")
    for _, x in ipairs(QCG:GuideSteps()) do before[x.qid] = nil end
    for _, qid in ipairs({ ... }) do before[qid] = nil end
    for _ in pairs(before) do gone = gone + 1 end
    local it = #names == 1 and "it" or "them"
    print("|cffffd100The Quest One|r skipped " .. table.concat(names, ", ")
        .. (gone > 0 and ", and " .. gone .. (gone == 1 and " quest that needs " or " quests that need ") .. it or "")
        .. ". Put " .. it .. " back at the bottom of the guide.")
end
QCG.SkipInGuide = skip -- for tools/test

-- The quests the current step is for: what is on the way isn't, and of a choice it is all of them.
local function stepQuests(stop)
    local out, seen = {}, {}
    local function add(qid) if not seen[qid] then seen[qid] = true; out[#out + 1] = qid end end
    for _, x in ipairs(stop and stop.steps or {}) do
        if not x.optional and not QCG:StepDone(x) then
            add(x.qid)
            for _, qid in ipairs(x.kind == "accept" and QCG:ChoicesOf(x.qid) or {}) do add(qid) end
        end
    end
    return out
end

-- Skips the step you're on. A trip gives way to the step it goes to: you get there your own way.
function QCG:SkipStep()
    local stop = self:CurrentStop()
    if not stop then return end
    if #self:TravelNow() > 0 then
        tripSkipped = { stop = stop, map = stop.spot.map }
        GameTooltip:Hide()
        self:RefreshGuide()
        self:UpdateGuideTarget()
        return
    end
    if stop.steps[1].errand == "auction" then
        self:LeaveAuction()
        self:RefreshGuide()
        self:UpdateGuideTarget()
        return
    end
    skip(unpack(stepQuests(stop)))
end

-- The skip button on a row of its own, made when first needed.
function showSkip(row, line)
    local b = row.button
    if not b then
        b = Widget.Button:New(row, line.text, nil, SKIP_HEIGHT, function(self) skip(self.skip) end)
        b:SetPoint("LEFT", TEXT_X, 0)
        b:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
            QCG:QuestTooltip(GameTooltip, self.skip)
            GameTooltip:AddLine("Click: leave this quest, and those that need it, out of the guide. You can put it back at the bottom of the guide.", 1, 0.6, 0.2, true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", GameTooltip_Hide)
        row.button = b
    end
    b.skip = line.skip
    b:SetLabel(line.text)
    b:Show()
end

-- Brass is only for what is to be done now: a quest's name elsewhere is in the plain text colour.
local BRASS, PLAIN = Widget.ColorCode(COLORS.accent), Widget.ColorCode(COLORS.text)
local WARNING = { 0.88, 0.64, 0.23, 1 } -- Figma "Warning"

local function fillHead(row, s)
    row.name:SetPoint("LEFT", INSET, 0)
    row.name:SetText(s.title or "")
    row.place:SetText(s.tag or "")
end

local function fillLine(row, line, active)
    if line.skip then return showSkip(row, line) end
    if line.heading then
        row.place:SetPoint("LEFT", TEXT_X, 0)
        row.place:SetText(line.heading)
        return
    end
    if line.icon then
        setIcon(row.icon, line.icon)
        Widget.SetColor(row.icon, active and COLORS.accent or COLORS.textMuted)
    end
    if line.giver then
        row.name:SetPoint("LEFT", TEXT_X, 0)
        row.name:SetText(line.text)
        row.place:SetText(line.note or "")
        return
    end
    local text = line.text:gsub(" (%d+/%d+)$", " " .. PLAIN .. "%1|r")
    row.text:SetText(active and text or (text:gsub(BRASS, PLAIN)))
    row.note:SetText(line.note or "")
    Widget.SetTextColor(row.text, active and COLORS.text or COLORS.textMuted)
    Widget.SetTextColor(row.note, line.warn and WARNING or COLORS.textMuted)
    row.right:SetText(not line.done and line.count or "")
end

local shownRows = 0
local function placeButtons()
    if QCG.CoverRows then QCG:CoverRows(rows, shownRows, pane:GetBottom() or 0) end
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    if strip > 0 and left and bottom then QCG:PlaceButtons(left + EDGE, bottom + BAND_PAD + strip) end
end

local function draw()
    local below = strip > 0 and strip + 2 * BAND_PAD or 0
    -- The window is as tall as what it shows, up to HEIGHT; past that it scrolls.
    local room = 0
    for _, r in ipairs(drawn) do room = room + rowHeight(r) end
    room = math.min(math.max(room - CARD_GAP, 1), HEIGHT - TOP - EDGE - below)
    -- The buttons can't move in a fight, so with them the window keeps its size until it is over.
    if strip > 0 and InCombatLockdown() then room = pane:GetHeight() end
    pane:SetHeight(room)
    frame:SetHeight(TITLE + (#drawn > 0 and room + 2 * EDGE or 0) + below)
    band:SetHeight(math.max(below, 1))
    band:SetShown(below > 0)
    -- The furthest it scrolls: the last rows that fill the window.
    local last, left = #drawn, room + CARD_GAP
    while last > 0 do
        left = left - rowHeight(drawn[last])
        if left < (drawn[last].line and RIM or 0) then break end
        last = last - 1
    end
    offset = math.max(0, math.min(offset, last))

    local y, used, usedCards, card, first = 0, 0, 0, nil, true
    for i = offset + 1, #drawn do
        if y >= room then break end
        local r, height = drawn[i], rowHeight(drawn[i])
        if not card or card.section ~= r.section then
            usedCards = usedCards + 1
            card = cards[usedCards]
            if not card then
                card = Widget.Card:New(pane)
                card:SetFrameLevel(pane:GetFrameLevel()) -- under the rows
                card:SetWidth(PANE)
                cards[usedCards] = card
            end
            card.section, card.top, first = r.section, y, true
            if r.line then y = y + RIM end -- scrolled to inside this card
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", 0, -y)
            card:Show()
        end
        if r.line or r.head then
            used = used + 1
            local row, line = rows[used] or makeRow(), r.line
            rows[used] = row
            row.entry = r
            row:SetHeight(line and height or HEAD_HEIGHT)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", RIM, -y - (line and 0 or RIM))
            if r.active then
                Widget.SetFlatGradient(row, COLORS.selected, COLORS.selectedDeep)
            elseif not line or line.giver then
                Widget.SetFlatGradient(row, COLORS.group, COLORS.groupDeep)
            else
                Widget.SetFlatColor(row, COLORS.clear)
            end
            row.bar:SetShown(r.active or false)
            row.rule:SetShown(not first)
            first = false
            for _, fs in ipairs({ row.text, row.name, row.note, row.place, row.right }) do fs:SetText("") end
            row.place:SetPoint("LEFT", row.name, "RIGHT", SPACE.s8, 0)
            local plain = line and not line.heading and not line.skip
            row.icon:SetShown(plain and line.icon and true or false)
            row.icon:ClearAllPoints()
            if plain and line.giver then row.icon:SetPoint("LEFT", INSET, 0) else row.icon:SetPoint("TOPLEFT", INSET, -SPACE.s6 - 1) end
            row.tick:SetShown(plain and line.done and not line.giver or false)
            for _, part in ipairs({ row.icon, row.text, row.note }) do part:SetAlpha(line and line.done and not line.giver and 0.5 or 1) end
            if row.button then row.button:Hide() end
            row:EnableMouse(plain or false)
            if r.head then fillHead(row, r.section) else fillLine(row, line, r.active) end
            row:Show()
        end
        y = y + height
        -- A card cut off by the window goes on under its edge.
        card:SetHeight(r.last and y - CARD_GAP - card.top or y + SPACE.s8 - card.top)
    end
    for i = used + 1, #rows do rows[i]:Hide() end
    for i = usedCards + 1, #cards do cards[i]:Hide() end
    shownRows = used
    placeButtons()
    Widget.UpdateThumb(thumb, view, 0, room, offset, last, used, #drawn, SPACE.s8)
end

-- The whole window: works out what is left, and scrolls back to the top when the step changes.
local lastNow
function QCG:RefreshGuide()
    if not (frame and frame:IsShown()) then return end
    local stop = self:CurrentStop() -- first: finishing one plans the rest again
    local steps = self:GuideSteps()
    drawHeader()
    headButtons[1]:SetShown(self.db.guideZone ~= nil)
    skipButton:SetShown(stop ~= nil)
    local right = 0
    for _, button in ipairs(headButtons) do
        button:ClearAllPoints()
        button:SetPoint("RIGHT", frame.header, "TOPRIGHT", -right, -(TABS + SPACE.s16))
        if button:IsShown() then right = right + button:GetWidth() + SPACE.s4 end
    end
    wipe(drawn)
    for _, s in ipairs(sections(steps, stop)) do
        -- A heading only where it says something: another zone, a trip, prep or clean-up.
        local titled = s.title or s.tag
        if s.current then markActive(s) end
        local first, last = s.lines[1], s.lines[#s.lines]
        drawn[#drawn + 1] = { head = titled and true, pad = not titled, section = s, active = s.current and (titled and s.active or not titled and first and first.active) }
        for _, line in ipairs(s.lines) do drawn[#drawn + 1] = { line = line, section = s, active = line.active } end
        drawn[#drawn + 1] = { last = true, section = s, active = last and last.active }
    end
    if stop ~= lastNow then lastNow, offset = stop, 0 end
    strip = self:SetButtons(self:StopItems(stop), PANE)
    draw()
end
QCG.guideRows = drawn -- for tools/test

-- What a left click does on a line that names someone. Away from the step you're on they are seldom
-- near, and then the compass points there.
local function targetHint(entry)
    local names = entry.line.names
    return "Click: target " .. (#names > 1 and "the nearest of them" or names[1])
        .. (entry.section.current and "" or ", or point the compass there")
end

function rowEnter(row)
    local line = row.entry and row.entry.line
    if not line or line.heading or line.open then return end
    local tt = GameTooltip
    tt:SetOwner(row, "ANCHOR_NONE")
    tt:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
    local hint = "Click: point the compass here"
    if line.prep then
        local e = line.prep
        tt:AddLine("Buy " .. (e.unknown and "" or e.count .. " x ") .. QCG:ItemName(e.prep), 1, 0.82, 0)
        tt:AddLine("Needed for: " .. table.concat(e.quests, ", "), 1, 1, 1, true)
        tt:AddLine(e.vendor and ("Sold by " .. QCG:NpcName(e.vendor) .. ", or the Auction House") or "Auction House", 0.7, 0.7, 0.7, true)
        hint = e.vendor and "Click: point the compass at the vendor"
    elseif line.leg then
        tt:AddLine(QCG:RideText(line.leg), 1, 0.82, 0)
        if line.leg.from then tt:AddLine("From " .. QCG:BoardText(line.leg) .. " (" .. line.leg.from.name .. ")", 1, 1, 1, true) end
        if line.leg.unread then
            tt:AddLine("The flight map shows which flight paths you know on this continent. The guide remembers them, and plans the rest of the trip with those.", 1, 1, 1, true)
        end
    elseif line.unskip then
        QCG:QuestTooltip(tt, line.unskip)
        hint = "Click: put it back in the guide"
    elseif line.choice then
        QCG:QuestTooltip(tt, line.choice)
        hint = "Click: pick this one. The route is planned again with it."
    else
        local t = line.x.kind == "do" and line.x.target or line.x.starter
        if t and not line.x.errand then tt:AddLine(doText({ target = t, spot = line.x.spot }, 6, painted), 1, 1, 1, true) end
        QCG:QuestTooltip(tt, line.x.qid)
        if line.x.why then tt:AddLine(line.x.why, 1, 0.6, 0.2, true) end
        if not (line.x.spot and line.x.spot.map) then hint = nil end
    end
    if line.destroy then
        tt:AddLine("No quest needs " .. QCG:ItemName(line.destroy) .. " any more.", 1, 1, 1, true)
        tt:AddLine("Click: destroy it for good, one stack at a time", 1, 0.6, 0.2, true)
    else
        if line.names then
            tt:AddLine(targetHint(row.entry), 0.5, 0.5, 0.5)
            hint = hint and hint:gsub("^Click", "Right-click")
        end
        if hint then tt:AddLine(hint, 0.5, 0.5, 0.5) end
    end
    tt:Show()
end

-- A left click on a line that names someone targets them: Buttons.lua lays a button over it for that,
-- but not in a fight. So on the step you're on, the compass is on the right button there.
function rowClick(row, mouse)
    local line = row.entry and row.entry.line
    if not line or line.names and row.entry.section.current and mouse ~= "RightButton" then return end
    if line.open then
        if line.open == "prep" then prepOpen = true else skippedOpen = true end
        QCG:RefreshGuide()
    elseif line.unskip then
        QCG:UnskipQuest(line.unskip)
        planAgain()
    elseif line.choice then
        local key, planned = QCG.db.guideZone, false
        QCG:PickQuest(line.choice, key)
        for _, x in ipairs(QCG:GuidePlan(key, true)) do planned = planned or x.qid == line.choice end
        if not planned then -- your level is too low for it, or for what it needs
            QCG:UnpickQuest(line.choice)
            QCG:GuidePlan(key, true)
            print("|cffffd100The Quest One|r you can't do " .. QCG:Name(line.choice) .. " yet. "
                .. (select(2, QCG:Status(line.choice)) or "Not open to you") .. ". It stays open as long as you don't take another one of the choice.")
        end
        GameTooltip:Hide()
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    elseif line.destroy then
        local gone, why = QCG:DestroyLeftover(line.destroy)
        local name = QCG:ItemName(line.destroy)
        print("|cffffd100The Quest One|r " .. (gone and "destroyed " .. name or "didn't destroy " .. name .. ": " .. why))
        GameTooltip:Hide() -- the line under the pointer changes
    elseif line.prep then
        local vendor = line.prep.vendor
        local map, x, y
        if vendor then map, x, y = QCG:SpawnOf("npc", vendor) end
        if map then QCG:SetTarget(map, x, y, QCG:NpcName(vendor), "Buy " .. QCG:ItemName(line.prep.prep), "manual") end
    elseif line.leg then
        local from, ride = line.leg.from, QCG:RideText(line.leg)
        local go = from or line.leg.to -- no `from`: on foot
        QCG:SetTarget(go.map, go.x, go.y, from and QCG:BoardText(line.leg) or ride, from and ride, "manual")
    elseif line.x and line.x.kind then
        local sp = line.x.spot
        if not (sp and sp.map and QCG:SetTarget(sp.map, sp.x, sp.y, nextAction(line.x), stepText(line.x), "manual")) then
            print("|cffffd100The Quest One|r no map location for this step of " .. QCG:Name(line.x.qid))
        end
    end
end

QCG.GuideRowEnter, QCG.GuideRowClick = rowEnter, rowClick -- for Buttons.lua

local function createFrame()
    local replan = { icon = "refresh", onClick = function()
        if QCG.LookAgain then QCG:LookAgain() end
        local route = savedRoute(QCG.db.guideZone or "")
        route.begun, route.shopped = false, nil -- from the start: what is to be bought and gathered first
        planAgain()
    end }
    local options = { icon = "general", tooltip = "Settings", onClick = function() if QCG.ToggleOptions then QCG:ToggleOptions() end end }
    local skipInfo = { icon = SHEET, onClick = function() QCG:SkipStep() end }
    frame = Widget.Window:New(UIParent, { name = "TheQuestOneGuide", width = WIDTH, height = HEIGHT,
        buttons = { options, skipInfo, replan }, footer = false, plain = true, pad = EDGE, stayInCombat = true })
    -- It comes and goes at once, stays where you put it, and Esc leaves it open: only its close button
    -- (or /quest guide) closes it. It never comes to the front by itself, over the buttons on its lines.
    frame.Show, frame.Hide = frame.FrameShow, frame.FrameHide
    frame:SetEscapeCloses(false)
    frame:SetToplevel(false)
    -- Held by its top left corner, so it grows and shrinks downwards.
    local function hold()
        local left, top = frame:GetLeft(), frame:GetTop()
        if not (left and top) then return end
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        QCG.db.guideCorner = { left, top }
    end
    local corner, pos = QCG.db.guideCorner, QCG.db.guidePos -- guidePos: from before it changed height
    if corner then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", corner[1], corner[2])
    else
        if pos then frame:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3]) else frame:SetPoint("CENTER", 0, 20) end
        hold()
    end
    local moving = false
    local function drop()
        if not moving then return end
        moving = false
        frame:SetScript("OnUpdate", nil)
        frame:StopMovingOrSizing()
        hold()
        placeButtons()
    end
    frame:SetScript("OnDragStart", function(self)
        if strip > 0 and InCombatLockdown() then return end -- the buttons couldn't come along
        moving = true
        self:StartMoving()
        self:SetScript("OnUpdate", placeButtons)
    end)
    frame:SetScript("OnDragStop", drop)
    QCG.HoldGuide = drop

    -- The title bar: the tabs with the window's X, then how much of the guide is done and the buttons for it.
    frame.title:Hide()
    createTabs()
    frame.close:SetParent(tabRow)
    frame.close:ClearAllPoints()
    frame.close:SetPoint("RIGHT", -(EDGE - Widget.OUTLINE), 0)
    headButtons = { replan.button, skipInfo.button, options.button }
    sub = Widget.CreateText(frame.header, "TheQuestOneFontSmall")
    sub:SetPoint("LEFT", frame.header, "TOPLEFT", 0, -(TABS + SPACE.s16))
    -- How far it is, as Quartermaster shows a profession's skill: a rounded track, tan up to there.
    frame.titleBar:SetHeight(TITLE - Widget.OUTLINE)
    local thick = Widget.BAR_THICKNESS
    track = CreateFrame("Frame", nil, frame.header)
    track:SetSize(BAR_WIDTH, thick)
    track:SetPoint("TOPLEFT", frame.header, "TOPLEFT", 0, -(TITLE - SPACE.s8 - thick))
    local round = Widget.CreateRound(track, "ARTWORK", 0, thick / 2)
    Widget.PlaceSlices(round, track)
    Widget.PaintSlices(round, COLORS.field)
    bar = CreateFrame("Frame", nil, track)
    bar:SetHeight(thick)
    bar:SetPoint("LEFT")
    bar.round = Widget.CreateRound(bar, "ARTWORK", 1, thick / 2)
    Widget.PlaceSlices(bar.round, bar)
    frame.close:SetScript("OnClick", function()
        QCG.db.guideOpen = false
        frame:Hide()
    end)
    local function tip(button, fill)
        button:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            fill(GameTooltip)
            GameTooltip:Show()
        end)
    end
    tip(frame.close, function(tt) tt:AddLine("Close") end)
    tip(replan.button, function(tt)
        tt:AddLine("Re-plan")
        tt:AddLine("Works the route out again from the start: what to buy, what to gather in other zones, then the zone. Looks again for rares that weren't there.", 1, 1, 1, true)
        tt:AddLine(string.format("Planned route: about %d yards. A step that names a zone is outside this one.", QCG.lastTravel or 0), 0.7, 0.7, 0.7, true)
    end)
    skipButton = skipInfo.button
    setIcon(skipButton.icon, "skip")
    tip(skipButton, function(tt)
        tt:AddLine("Skip this step")
        if #QCG:TravelNow() > 0 then
            tt:AddLine("Get there your own way.", 1, 1, 1, true)
            return
        end
        for _, qid in ipairs(stepQuests(QCG:CurrentStop())) do tt:AddLine(QCG:Name(qid), 1, 1, 1, true) end
        tt:AddLine("Leaves this out of the guide, with the quests that need it. You can put it back at the bottom of the guide.", 0.7, 0.7, 0.7, true)
    end)
    QCG.guideSkipButton = skipButton -- for tools/test
    sub:SetPoint("RIGHT", options.button, "LEFT", -SPACE.s8, 0)

    -- The steps, a card each.
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", EDGE, -TOP)
    pane:SetSize(PANE, HEIGHT - TOP - EDGE)
    pane:SetClipsChildren(true)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 2; draw() end)
    measure = makeRow()
    measure:Hide()
    view = CreateFrame("Frame", nil, frame) -- the same place, where nothing cuts off the scroll bar beside it
    view:SetAllPoints(pane)
    thumb = Widget.CreateThumb(view)

    -- The band along the bottom, for the items to use (Buttons.lua).
    band = CreateFrame("Frame", nil, frame)
    band:SetPoint("BOTTOMLEFT", Widget.OUTLINE, Widget.OUTLINE)
    band:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
    Widget.PaintSlices(Widget.AddRound(band, "BACKGROUND", 0, Widget.RADIUS, { [7] = true, [9] = true }), COLORS.chrome)
    Widget.AddSeparator(band, "TOP")

    frame:SetScript("OnShow", function()
        if QCG.CheckLeg then QCG:CheckLeg() end
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    end)
    -- The compass goes with the window, but for a waypoint you set yourself.
    frame:SetScript("OnHide", function()
        if frame:IsShown() then return end -- the whole interface was hidden, not the guide
        local t = QCG:GetTarget()
        if t and t.source == "guide" then QCG:ClearTarget() end
        QCG:HideButtons()
    end)
end

function QCG:HoldGuide() end -- ends a drag of the window; set once there is one
function QCG:GuideShown() return frame and frame:IsShown() or false end

-- The guide went on to another zone or dungeon (Modes.lua).
function QCG:GuideMoved()
    prepOpen, skippedOpen, offset = false, false, 0
end

-- Opens the window, on another guide if a key is given (see StartGuide in Modes.lua, which is what starts one).
function QCG:OpenGuide(key)
    if not frame then createFrame() end
    if key and key ~= self.db.guideZone then
        prepOpen, skippedOpen = false, false
        self.db.guideZone = key
        self:GuidePlan(key)
        offset = 0
    end
    self.db.guideOpen = true
    if frame:IsShown() then self:RefreshGuide() else frame:Show() end
    self:UpdateGuideTarget()
end

function QCG:ToggleGuide()
    if not frame then createFrame() end
    if frame:IsShown() then frame:Hide() else frame:Show() end
    self.db.guideOpen = frame:IsShown()
end

-- Open again after login or /reload unless it was closed with the close button.
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_ENTERING_WORLD")
login:SetScript("OnEvent", function()
    if QCG.db and QCG.db.guideOpen ~= false then
        if not frame then createFrame() end
        frame:Show()
    end
end)

-- What you have done and where you are in it is kept for next time.
local logout = CreateFrame("Frame")
logout:RegisterEvent("PLAYER_LOGOUT")
logout:SetScript("OnEvent", function() QCG:SaveRoute() end)

-- Moving about fires no event: look every two seconds whether the way to the current step changed
-- (a flight landed, a boat crossed, or you passed the point where flying stops being worth it).
local lastRide
C_Timer.NewTicker(2, function()
    if not (frame and frame:IsShown() and QCG.db.guideZone) then return end
    -- A quest taken, handed in or dropped without us hearing of it is caught here too.
    QCG:CurrentStop()
    local asked = {}
    for _, x in ipairs(QCG:GuideSteps()) do
        if not asked[x.qid] and QCG:QuestChanged(x.qid) then QCG:LogChanged(); break end
        asked[x.qid] = true
    end
    local joined = QCG:JoinHere()
    local legs, flying = QCG:TravelNow()
    local ride = flying and "flying" or ""
    for _, leg in ipairs(legs) do ride = ride .. ":" .. leg.how .. (leg.from and leg.from.name or "") .. leg.to.name end
    if ride ~= lastRide or joined then
        lastRide = ride
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    end
end)

QCG:OnRefresh(function()
    QCG:RefreshGuide()
    QCG:UpdateGuideTarget()
end)
