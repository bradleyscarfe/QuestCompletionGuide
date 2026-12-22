--[[ The completion guide for the zone or dungeon picked in the quest list. It lists, in order,
every quest there you have not done, plus the quests that must come first wherever they are:
prerequisites earlier in a chain and breadcrumbs that lead in from other zones. ]]--
local _, QCG = ...
local F = QCG.QuestFields

local WIDTH, HEIGHT = 380, 460
local EDGE, TOP = 12, 58 -- the margin round the steps, and the room above them
local PANE = WIDTH - 2 * EDGE

local SKIP = { done = true, other = true, unavailable = true, unknown = true, missed = true,
    lowlevel = true, noskill = true, offseason = true }

---------------------------------------------------------------------- building a guide
local function giverKey(qid)
    local kind, id = QCG:StarterOf(qid)
    return kind and (kind .. (id or 0)) or ""
end

-- Turn-in NPC or object location: uiMapID, x, y, area, name, and "npc" or "obj".
function QCG:EnderOf(qid)
    local q = QCG.Quests[qid]
    if not q then return end
    for _, id in ipairs(q[F.en_npc] or {}) do
        local map, x, y, area = self:SpawnOf("npc", id)
        if map or area then return map, x, y, area, self:NpcName(id), "npc" end
    end
    for _, id in ipairs(q[F.en_obj] or {}) do
        local map, x, y, area = self:SpawnOf("obj", id)
        if map or area then return map, x, y, area, self:ObjectName(id), "obj" end
    end
    local npc = q[F.en_npc] and q[F.en_npc][1]
    if npc then return nil, nil, nil, nil, self:NpcName(npc), "npc" end
end

-- Returns the ordered steps for a zone group: { qid, why, outside } each, and the quests left out
-- because another quest closes them (other branches of a choice).
-- Quests whose objectives are in a map, whatever zone they're listed under (given in one zone,
-- done in another). Only objectives tied to a few maps count. Built once.
local objectivesOnMap
function QCG:QuestsWithObjectivesOn(map)
    if not objectivesOnMap then
        objectivesOnMap = {}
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
            for i = 1, #(objs or {}), 2 do mapsOf("o", objs[i], maps) end
            for i = 1, #(items or {}), 2 do
                local item = self.Items[items[i]]
                for n, id in ipairs(item and item[2] or {}) do if n <= 6 then mapsOf("n", id, maps) end end
                for n, id in ipairs(item and item[3] or {}) do if n <= 6 then mapsOf("o", id, maps) end end
            end
            local n = 0
            for _ in pairs(maps) do n = n + 1 end
            if n <= 2 then
                for m in pairs(maps) do
                    objectivesOnMap[m] = objectivesOnMap[m] or {}
                    table.insert(objectivesOnMap[m], qid)
                end
            end
        end
    end
    return objectivesOnMap[map] or {}
end

-- Both the giver and the hand-in have a known place, and neither is an enemy-faction NPC.
local function canVisit(qid)
    local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local _, _, startMap = QCG:StarterOf(qid)
    if not (startMap and QCG:EnderOf(qid)) then return false end
    for _, field in ipairs({ F.st_npc, F.en_npc }) do
        for _, id in ipairs(QCG.Quests[qid][field] or {}) do
            local react = QCG.Npcs[id] and QCG.Npcs[id][4]
            if react and react ~= "" and not react:find(side, 1, true) then return false end
        end
    end
    return true
end

function QCG:BuildGuide(key)
    local group = self:GetGroups()[key]
    if not group then return {}, {} end
    local inGroup = {}
    for _, qid in ipairs(group.quests) do inGroup[qid] = true end

    local chosen, why, deps = {}, {}, {}
    local function want(qid, reason)
        if chosen[qid] ~= nil then return chosen[qid] end
        if SKIP[(self:Status(qid))] then chosen[qid] = false; return false end
        chosen[qid] = true
        why[qid] = reason
        local q = self.Quests[qid]
        local d = {}
        deps[qid] = d
        local name = self:Name(qid)
        -- A quest whose prerequisite can't be done yet can't be done either: leave it out.
        local function drop() chosen[qid] = false; deps[qid] = nil; return false end
        for _, p in ipairs(q[F.pre_all] or {}) do
            if want(p, "Needed for " .. name) then d[#d + 1] = p
            elseif not self:IsCompleted(p) then return drop() end
        end
        local any = q[F.pre_any]
        if any and #any > 0 then
            local met = false
            for _, p in ipairs(any) do if self:IsCompleted(p) then met = true; break end end
            if not met then
                -- One of them is enough: prefer one in this zone, else the first that can be done.
                local pick
                for _, p in ipairs(any) do if inGroup[p] and not SKIP[(self:Status(p))] then pick = p; break end end
                if not pick then for _, p in ipairs(any) do if not SKIP[(self:Status(p))] then pick = p; break end end end
                if pick and want(pick, "Needed for " .. name) then d[#d + 1] = pick else return drop() end
            end
        end
        -- Every breadcrumb into a quest has to be done before that quest is taken, or it is lost.
        for _, b in ipairs(q[F.bcs] or {}) do
            if want(b, "Breadcrumb to " .. name) then d[#d + 1] = b end
        end
        return true
    end

    local targets = {}
    for _, qid in ipairs(group.quests) do
        if self:CategoryShown(qid) then targets[#targets + 1] = qid end
    end
    -- Quests from other zones whose objectives are done here, that you have or can take now:
    -- picked up on the way in (the trip leads back here), handed in at the end of the route.
    local map = key:sub(1, 1) == "m" and tonumber(key:sub(2)) or nil
    if map then
        for _, qid in ipairs(self:QuestsWithObjectivesOn(map)) do
            local st = self:Status(qid)
            if not inGroup[qid] and self:CategoryShown(qid)
                and (st == "active" or st == "available" and canVisit(qid)) then
                targets[#targets + 1] = qid
                why[qid] = "Objectives in this zone"
            end
        end
    end
    table.sort(targets, function(a, b)
        local la, lb = self:Get(a, "level") or 0, self:Get(b, "level") or 0
        if la ~= lb then return la < lb end
        return a < b
    end)
    for _, qid in ipairs(targets) do want(qid, nil) end

    -- Two quests that close each other cannot both be done: keep the first, list the other.
    local closed = {}
    for _, qid in ipairs(targets) do
        if chosen[qid] and not closed[qid] then
            for _, other in ipairs(self.Quests[qid][F.excl] or {}) do
                if chosen[other] and not closed[other] then closed[other] = qid end
            end
        end
    end

    local plan = {}
    for qid, on in pairs(chosen) do
        if on and not closed[qid] then plan[#plan + 1] = qid end
    end
    local steps = self:OrderActions(plan, deps, why, inGroup)
    local zoneMap = key:sub(1, 1) == "m" and tonumber(key:sub(2)) or nil
    if zoneMap then steps = self:PlaceOutsideSteps(steps, deps, zoneMap) end
    steps = self:KeepStepOrder(steps, deps)

    local skipped = {}
    for qid, by in pairs(closed) do skipped[#skipped + 1] = { qid = qid, by = by } end
    table.sort(skipped, function(a, b) return a.qid < b.qid end)
    return steps, skipped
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
    local kind, id, map, x, y = QCG:StarterOf(qid)
    if kind == "item" then
        local item = QCG.Items[id]
        local npc = item and item[2] and item[2][1]
        local s = npc and nearestSpawn("npc", npc)
        local label = "Loot " .. QCG:ItemName(id) .. (npc and (" from " .. QCG:NpcName(npc)) or "")
        if s then s.label = label; return s end
        return { label = label }
    end
    local name = kind == "npc" and QCG:NpcName(id) or kind == "obj" and QCG:ObjectName(id) or "?"
    return spot(map, x, y, name) or { label = name }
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
    local spawns = rec and rec[kind == "npc" and 3 or 2]
    for area, points in pairs(spawns or {}) do
        local map = QCG.AreaToMap[area]
        if map then
            for i = 1, #points - 1, 2 do
                local sp = spot(map, points[i], points[i + 1])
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
    local kill, items, objs = q[F.obj_kill], q[F.obj_item], q[F.obj_obj]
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
    if #out == 0 then
        -- No kill, loot or use objective: an exploration quest still has something to do first,
        -- though the data has no place for it; a delivery or talk quest goes straight to turn-in.
        local text = q[F.obj_text] and q[F.obj_text][1] or ""
        local lower = text:lower()
        if lower:find("explore") or lower:find("scout") or lower:find("search") or lower:find("find ") then
            out[1] = { label = "Explore", name = nil, spots = {} }
        end
    end
    return out
end
function QCG:ObjectiveTargets(qid) return objectiveTargets(qid) end -- for tools/test/run.lua

-- Map squares where an NPC ("n") or object ("o") spawns on a map, as a set; from Data/Areas.lua.
local cellCache = {}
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
QCG.ObjectiveOverlaps = function(_, target, sp) return overlaps(target, sp) end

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
        local d = here and distance(here, sp) or 0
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
    if not self:IsInLog(qid) then return false end
    local live, loaded = self:LiveObjectives(qid)
    if target.name then
        local own = lineFor(live, target.name)
        if own then return own[2] and true or false end
    end
    -- No line for it. An item then counts only when it is in the bags; anything else only when the
    -- game has the quest's details and lists nothing to do. Never because details are missing.
    if target.item then return self:ItemCount(target.item) >= (target.count or 1) end
    return loaded and #live == 0
end

local function turnInSpot(qid)
    local map, x, y, _, name = QCG:EnderOf(qid)
    return spot(map, x, y, name or "?") or { label = name or "?" }
end

---------------------------------------------------------------------- ordering
local LOG_LIMIT = 20
local FAR = 20000 -- yards: another continent, or no known place
local NEARBY = 100 -- yards: steps this close together are one stop
local NEARBY_DO = 150 -- yards: objectives whose mobs are this close are done at the same stop
local PICKUP_AREA = 250 -- yards: quests given out this close are picked up at the stop

-- Orders pick up, objective and turn-in steps for a set of quests with as little travel as it can.
--  1. Whole chains first, longest first: each quest's steps (after its prerequisites') go into the
--     route where they add the least travel, each objective at whichever of its camps adds least.
--  2. Other quests are fitted in the same way, so they land where the route already passes.
--  3. The route is improved by moving single steps to cheaper places (prerequisites kept first).
--  4. The quest log is kept under LOG_LIMIT by moving a pick-up after the next hand-in.
-- Steps with no known place cost nothing, so they sit next to their quest's other steps.
function QCG:OrderActions(plan, deps, why, inGroup)
    local byQuest, inPlan = {}, {}
    for _, qid in ipairs(plan) do inPlan[qid] = true end
    for _, qid in ipairs(plan) do
        local a = { kind = "accept", qid = qid, spot = pickUpSpot(qid), starter = starterTarget(qid) }
        local t = { kind = "turnin", qid = qid, spot = turnInSpot(qid) }
        a.done = self:Status(qid) == "active"
        local dos = {}
        for _, target in ipairs(objectiveTargets(qid)) do
            local o = { kind = "do", qid = qid, target = target }
            o.done = self:ObjectiveDone(qid, target)
            dos[#dos + 1] = o
        end
        byQuest[qid] = { accept = a, dos = dos, turnin = t }
        for _, x in ipairs({ a, t }) do x.why, x.outside = why[qid], not inGroup[qid] end
        for _, x in ipairs(dos) do x.why, x.outside = why[qid], not inGroup[qid] end
    end
    self.planAssumed = {}
    for _, qid in ipairs(plan) do
        local b = byQuest[qid]
        if b.accept.done then table.insert(self.planAssumed, b.accept) end
        for _, x in ipairs(b.dos) do if x.done then table.insert(self.planAssumed, x) end end
    end

    -- Quests that need a quest turned in first.
    local dependents = {}
    for _, qid in ipairs(plan) do
        for _, p in ipairs(deps[qid] or {}) do
            if inPlan[p] then
                dependents[p] = dependents[p] or {}
                table.insert(dependents[p], qid)
            end
        end
    end

    local start = {}
    start.cont, start.north, start.west = self:PlayerWorldPos()
    local START = { spot = start.cont and start or nil }
    local route, index = {}, {}
    local function reindex() for i, x in ipairs(route) do index[x] = i end end
    local function d(a, b)
        local sa, sb = a and a.spot, b and b.spot
        if not (sa and sa.cont and sb and sb.cont) then return 0 end
        return distance(sa, sb) or FAR
    end
    local function at(i) if i == 0 then return START end return route[i] end

    -- The steps that must come before a step, and after it, among those in the route.
    local function preds(x)
        local q, out = byQuest[x.qid], {}
        if x.kind == "accept" then
            for _, p in ipairs(deps[x.qid] or {}) do
                if byQuest[p] then out[#out + 1] = byQuest[p].turnin end
            end
        else
            out[1] = q.accept
            if x.kind == "turnin" then for _, o in ipairs(q.dos) do out[#out + 1] = o end end
        end
        return out
    end
    local function succs(x)
        local q, out = byQuest[x.qid], {}
        if x.kind == "accept" then
            for _, o in ipairs(q.dos) do out[#out + 1] = o end
            out[#out + 1] = q.turnin
        elseif x.kind == "do" then
            out[1] = q.turnin
        else
            for _, dq in ipairs(dependents[x.qid] or {}) do out[#out + 1] = byQuest[dq].accept end
        end
        return out
    end
    local function range(x)
        local lo, hi = 0, #route
        for _, p in ipairs(preds(x)) do
            local i = index[p]
            if i and i > lo then lo = i end
        end
        for _, s2 in ipairs(succs(x)) do
            local i = index[s2]
            if i and i - 1 < hi then hi = i - 1 end
        end
        return lo, hi
    end

    -- Puts a step where it adds least travel, after position lo and up to hi.
    local function bestPlace(x, lo, hi, spots)
        local bestP, bestC, bestS
        for _, sp in ipairs(spots) do
            x.spot = sp or nil
            for p = lo, hi do
                local prev, nxt = at(p), route[p + 1]
                local c = d(prev, x) + (nxt and (d(x, nxt) - d(prev, nxt)) or 0)
                if not bestC or c < bestC then bestP, bestC, bestS = p, c, sp end
            end
        end
        x.spot = bestS or nil
        return bestP, bestC
    end

    -- A do step's candidate places: its camps nearest the quest's pick-up, a handful.
    local function candidates(x)
        if x.kind == "accept" and x.starter and #x.starter.spots > 0 then
            -- Farm the starting item at whichever of its camps the route passes.
            local out = {}
            for i = 1, math.min(#x.starter.spots, 12) do
                local sp = x.starter.spots[i]
                out[i] = { map = sp.map, x = sp.x, y = sp.y, cont = sp.cont, north = sp.north, west = sp.west,
                    label = x.spot and x.spot.label }
            end
            return out
        end
        if x.kind ~= "do" then return { x.spot or false } end
        local spots = x.target.spots
        if #spots == 0 then return { false } end
        local ref = byQuest[x.qid].accept.spot
        if #spots <= 6 or not (ref and ref.cont) then
            local out = {}
            for i = 1, math.min(#spots, 12) do out[i] = spots[i] end
            return out
        end
        local sorted = {}
        for i, sp in ipairs(spots) do sorted[i] = { sp, distance(ref, sp) or FAR } end
        table.sort(sorted, function(a, b) return a[2] < b[2] end)
        local out = {}
        for i = 1, 6 do out[i] = sorted[i][1] end
        return out
    end

    local function insert(x)
        if x.done or index[x] then return end
        local lo = range(x)
        local p = bestPlace(x, lo, #route, candidates(x))
        table.insert(route, p + 1, x)
        reindex()
    end

    local placed = {}
    local function insertQuest(qid)
        if placed[qid] or not byQuest[qid] then return end
        placed[qid] = true
        for _, p in ipairs(deps[qid] or {}) do insertQuest(p) end
        local q = byQuest[qid]
        insert(q.accept)
        for _, o in ipairs(q.dos) do insert(o) end
        insert(q.turnin)
    end

    -- Chains, longest first; the quests of each in chain order.
    local chains, order = {}, {}
    for _, qid in ipairs(plan) do
        local head = self:Get(qid, "head") or qid
        if not chains[head] then chains[head] = {}; order[#order + 1] = head end
        table.insert(chains[head], qid)
    end
    table.sort(order, function(a, b)
        if #chains[a] ~= #chains[b] then return #chains[a] > #chains[b] end
        return a < b
    end)
    for _, head in ipairs(order) do
        local list = chains[head]
        table.sort(list, function(a, b)
            local la, lb = self:Get(a, "level") or 0, self:Get(b, "level") or 0
            if la ~= lb then return la < lb end
            return a < b
        end)
        for _, qid in ipairs(list) do insertQuest(qid) end
    end

    -- Improve: move single steps to where they cost least, a few passes.
    for _ = 1, 3 do
        local moved = false
        for i = 1, #route do
            local x = route[i]
            if not x then break end
            local prev, nxt = at(i - 1), route[i + 1]
            local saving = d(prev, x) + (nxt and (d(x, nxt) - d(prev, nxt)) or 0)
            if saving > 50 then
                table.remove(route, i)
                reindex(); index[x] = nil
                local lo, hi = range(x)
                local old = x.spot
                local p, c = bestPlace(x, lo, hi, candidates(x))
                if p and c < saving - 25 then
                    table.insert(route, p + 1, x)
                    moved = true
                else
                    x.spot = old
                    table.insert(route, i, x)
                end
                reindex()
            end
        end
        if not moved then break end
    end

    -- Keep the log under the limit: a pick-up that would overfill it waits for the next hand-in.
    -- The game's own log size (Forever allows more than Classic's 20).
    local logLimit = (C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept())
        or MAX_QUESTS or LOG_LIMIT
    local active = self:LogCount()
    local i = 1
    local moves = 0
    while i <= #route do
        local x = route[i]
        if x.kind == "accept" and active >= logLimit and moves < #route * 2 then
            moves = moves + 1
            -- The next hand-in of another quest frees a slot.
            local j = i + 1
            while route[j] and not (route[j].kind == "turnin" and route[j].qid ~= x.qid) do j = j + 1 end
            if not route[j] then break end
            -- Move the pick-up, and this quest's other steps before that hand-in, after it.
            local moving = { x }
            for k = i + 1, j - 1 do
                if route[k].qid == x.qid then moving[#moving + 1] = route[k] end
            end
            local keep = {}
            for k = i, j do
                local y = route[k]
                if y.qid ~= x.qid then keep[#keep + 1] = y end
            end
            for k = j, i, -1 do table.remove(route, k) end
            local pos = i
            for _, y in ipairs(keep) do table.insert(route, pos, y); pos = pos + 1 end
            for _, y in ipairs(moving) do table.insert(route, pos, y); pos = pos + 1 end
            -- Recount from the start of the moved block.
            active = self:LogCount()
            for k = 1, i - 1 do
                if route[k].kind == "accept" then active = active + 1 elseif route[k].kind == "turnin" then active = active - 1 end
            end
        else
            if x.kind == "accept" then active = active + 1 elseif x.kind == "turnin" then active = active - 1 end
            i = i + 1
        end
    end

    local travel = 0
    for k = 1, #route do travel = travel + d(at(k - 1), route[k]) end
    self.lastTravel = travel
    return route
end

-- Steps in other zones: a trip that leads back here (the quest, or a quest that needs it, has steps
-- in this zone) is done as soon as it can be; one whose chain ends elsewhere goes to the end.
function QCG:PlaceOutsideSteps(steps, deps, zoneMap)
    local function outside(x) return x.spot and x.spot.map and x.spot.map ~= zoneMap end
    local inside, dependents = {}, {}
    for _, x in ipairs(steps) do
        if not outside(x) then inside[x.qid] = true end
    end
    for _, x in ipairs(steps) do
        if x.kind == "accept" then
            for _, p in ipairs(deps[x.qid] or {}) do
                dependents[p] = dependents[p] or {}
                dependents[p][x.qid] = true
            end
        end
    end
    -- Whether a quest, or any quest after it in its chain, has steps in this zone.
    local back = {}
    local function leadsBack(qid, seen)
        if back[qid] ~= nil then return back[qid] end
        seen = seen or {}
        if seen[qid] then return false end
        seen[qid] = true
        local r = inside[qid] or false
        if not r then
            for dq in pairs(dependents[qid] or {}) do
                if leadsBack(dq, seen) then r = true; break end
            end
        end
        back[qid] = r
        return r
    end

    local now, rest, last = {}, {}, {}
    for _, x in ipairs(steps) do
        if outside(x) then
            if leadsBack(x.qid) then now[x] = true; rest[#rest + 1] = x else last[#last + 1] = x end
        else
            rest[#rest + 1] = x
        end
    end
    -- Pull each "now" step forward to just after the last step it waits for.
    local function waitsFor(x, y)
        if x.qid == y.qid then
            if x.kind == "do" then return y.kind == "accept" end
            if x.kind == "turnin" then return y.kind ~= "turnin" end
            return false
        end
        if x.kind == "accept" and y.kind == "turnin" then
            for _, p in ipairs(deps[x.qid] or {}) do if p == y.qid then return true end end
        end
        return false
    end
    local i = 1
    while i <= #rest do
        local x = rest[i]
        if now[x] then
            now[x] = nil
            local j = i - 1
            while j >= 1 and not waitsFor(x, rest[j]) do j = j - 1 end
            if j + 1 < i then
                table.remove(rest, i)
                table.insert(rest, j + 1, x)
            end
        end
        i = i + 1
    end
    for _, x in ipairs(last) do x.finishElsewhere = true; rest[#rest + 1] = x end
    return rest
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
                if (x.kind == "do" and y.kind == "accept") or (x.kind == "turnin" and y.kind ~= "turnin") then return false end
            end
        end
        if x.kind == "accept" then
            for _, p in ipairs(deps[x.qid] or {}) do
                for _, y in ipairs(byQuest[p] or {}) do
                    if y.kind == "turnin" and not emitted[y] then return false end
                end
            end
        end
        return true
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
    local status = self:Status(x.qid)
    if status == "done" or status == "missed" then return true end
    if x.kind == "accept" then return status == "active" end
    if x.kind == "do" then return x.target and self:ObjectiveDone(x.qid, x.target) or self:IsLogComplete(x.qid) end
    return false
end

---------------------------------------------------------------------- wording
-- Names are coloured by what they are, as the game's own name plates and quest text have it.
local PAINT = { quest = "|cffffd100", friend = "|cff7fd97f", foe = "|cffff9070", item = "|cff8cc8ff", object = "|cffe6c48c" }
local function painted(kind, name) return PAINT[kind] .. name .. "|r" end
local function plain(_, name) return name end

-- How an objective is done at the place the step picked: { how, names, kind, more, icon }, naming the
-- mobs that are really there, nearest first. "Kill" for mobs and "Get" from friendly NPCs, so a drop
-- doesn't read as a hand-out. The icon is swords for a plain kill, the bag for anything looted.
local SOURCES_HERE = 250 -- yards
local function howTo(t, at, most)
    if t.verb == "kill" then return { how = "Kill", names = { t.name }, kind = "foe", icon = "kill" } end
    if t.verb == "use" then return { how = "Use", names = { t.name }, kind = "object", icon = "use" } end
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
    local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local function verb(e)
        if e.kind == "o" then return "Collect" end
        local react = QCG.Npcs[e.id] and QCG.Npcs[e.id][4]
        return react and react:find(side, 1, true) and "Get" or "Kill"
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

-- "A, B and C", or "A, B and others".
local function listNames(names, kind, paint, word, more)
    local out = {}
    for i, name in ipairs(names) do out[i] = paint(kind, name) end
    if more then return table.concat(out, ", ") .. " and others" end
    local last = #out > 1 and table.remove(out)
    return table.concat(out, ", ") .. (last and " " .. word .. " " .. last or "")
end

-- One objective in a sentence, for the arrow and the tooltips.
local function doText(x, most, paint)
    paint = paint or plain
    local t = x.target
    local h = howTo(t, x.spot, most)
    if not h.how then return t.label end
    local who = listNames(h.names, h.kind, paint, "or", h.more)
    if not t.item then return h.how .. " " .. who end
    local item = paint("item", t.name)
    if h.how == "Kill" then return "Kill " .. who .. " for " .. item end
    return h.how .. " " .. item .. (who ~= "" and not (#h.names == 1 and h.names[1] == t.name) and " from " .. who or "")
end

-- The zone a step is in, when it isn't the guide's own.
local function awayZone(s)
    if not (s and s.map) or "m" .. s.map == QCG.db.guideZone then return end
    local info = C_Map.GetMapInfo(s.map)
    return info and info.name
end

-- A step in a few words, for the arrow: who or what to go to.
local function nextAction(x)
    if x.kind == "do" and x.target then return (doText(x, 1)) end
    local verb = x.kind == "accept" and (x.starter and "" or "Accept from ") or x.kind == "turnin" and "Turn in to " or ""
    return verb .. (x.spot and x.spot.label or "?")
end

local function stepText(x)
    local quest = painted("quest", QCG:Name(x.qid))
    if x.kind == "do" then return (x.target and doText(x, 1, painted) or "Do") .. ": " .. quest end
    return (x.kind == "accept" and "Accept: " or "Turn in: ") .. quest
end

---------------------------------------------------------------------- window
local frame, pane, slider, header, sub, bar
local stepView = {} -- what is left, in order: prep items, rides, stops, quests closed by others
local offset = 0 -- rows scrolled past
QCG.guideSteps = stepView -- for tools/test/run.lua

local function remaining(group)
    local left, total = 0, 0
    for _, qid in ipairs(group.quests) do
        local s = QCG:Status(qid)
        if not (s == "other" or s == "unavailable" or s == "unknown" or QCG.CANT_TAKE[s]) and QCG:CategoryShown(qid) then
            total = total + 1
            if s ~= "done" and s ~= "missed" then left = left + 1 end
        end
    end
    return left, total
end

-- Whether a step can be done right now, from the character's state.
local function doableNow(x)
    if x.kind == "accept" then return QCG:Status(x.qid) == "available" end
    if x.kind == "do" then return QCG:IsInLog(x.qid) and not QCG:StepDone(x) end
    return QCG:IsLogComplete(x.qid)
end

-- A breadcrumb into this quest is still open: pick that up first, or it is lost.
local function breadcrumbPending(qid)
    for _, b in ipairs(QCG:Get(qid, "bcs") or {}) do
        local st = QCG:Status(b)
        if st ~= "done" and st ~= "missed" and st ~= "other" and st ~= "unavailable" then return true end
    end
    return false
end

-- Builds the first stop from everything that can be done near the first step now: later steps of
-- this guide, quests from other zones given out there, and quests in your log handed in there.
-- Pick-ups within PICKUP_AREA join unless a breadcrumb into them is still open. Objectives whose
-- mobs are within NEARBY_DO are part of the stop; those whose mobs also spawn at the stop (by
-- Data/Areas.lua's map squares) are shown as optional ("can finish later"): the stop is done without them.
-- Returns the steps, and the first and last index of the stop in them.
local function gatherFirstStop(steps)
    for _, x in ipairs(steps) do x.optional = nil end
    local first
    for i, x in ipairs(steps) do
        if x.spot and x.spot.cont then first = i; break end
    end
    if not first then return steps end
    local anchor = steps[first].spot
    local within = function(sp, yards) return sp and sp.cont and (distance(anchor, sp) or FAR) <= yards end
    local out, pulled, inPlan, optional = {}, {}, {}, {}
    for _, x in ipairs(steps) do inPlan[x.qid] = true end
    for i = 1, first - 1 do out[#out + 1] = steps[i] end
    local stopStart = #out + 1
    out[#out + 1] = steps[first]
    for i = first + 1, #steps do
        local x = steps[i]
        if doableNow(x) then
            if x.kind == "do" and x.target and #x.target.spots > 0 then
                -- An objective counts as here when any of its camps is.
                local sp, d = nearestOf(x.target, anchor)
                if d and d <= NEARBY_DO then
                    x.spot = sp; out[#out + 1] = x; pulled[i] = true
                elseif overlaps(x.target, anchor) then
                    -- Its mobs spawn here too, though its best camp is elsewhere.
                    x.optional = true; optional[#optional + 1] = x; pulled[i] = true
                end
            elseif x.kind == "accept" then
                if within(x.spot, PICKUP_AREA) and not breadcrumbPending(x.qid) then
                    out[#out + 1] = x; pulled[i] = true
                elseif x.starter and overlaps(x.starter, anchor) and not breadcrumbPending(x.qid) then
                    -- Its starting item drops from mobs here: farm it while here.
                    x.optional = true; optional[#optional + 1] = x; pulled[i] = true
                end
            elseif within(x.spot, NEARBY) then
                out[#out + 1] = x; pulled[i] = true
            end
        end
    end
    -- Quests this guide doesn't cover, given out nearby.
    for _, giver in pairs(QCG:GiversOnMap(anchor.map)) do
        local sp = spot(anchor.map, giver.x, giver.y)
        if within(sp, PICKUP_AREA) then
            for _, qid in ipairs(giver.quests) do
                if not inPlan[qid] and QCG:Status(qid) == "available" and QCG:CategoryShown(qid)
                    and not QCG:NameInLog(qid) and not breadcrumbPending(qid) then
                    inPlan[qid] = true
                    sp.label = giver.kind == "npc" and QCG:NpcName(giver.id) or QCG:ObjectName(giver.id)
                    out[#out + 1] = { kind = "accept", qid = qid, spot = sp, extra = true, giver = giver.kind,
                        why = "Also given out here" }
                end
            end
        end
    end
    -- Quests in your log, done, handed in here.
    for qid in pairs(QCG.Quests) do
        if not inPlan[qid] and QCG:IsInLog(qid) and QCG:IsLogComplete(qid) then
            local map, x, y, _, name = QCG:EnderOf(qid)
            local sp = spot(map, x, y, name)
            if within(sp, NEARBY) then
                out[#out + 1] = { kind = "turnin", qid = qid, spot = sp, extra = true, why = "Also handed in here" }
            end
        end
    end
    for _, x in ipairs(optional) do out[#out + 1] = x end
    local stopEnd = #out
    for i = first + 1, #steps do
        if not pulled[i] then out[#out + 1] = steps[i] end
    end
    return out, stopStart, stopEnd
end

-- Joins steps in a row that are within NEARBY yards of the first one into one stop. Steps from
-- forceFrom to forceTo are one stop whatever their distance (the stop gatherFirstStop built).
local function groupSteps(steps, forceFrom, forceTo)
    local groups, cur = {}, nil
    for i, x in ipairs(steps) do
        local sp = x.spot
        local limit = (x.kind == "do" or cur and cur.kind == "do") and NEARBY_DO or NEARBY
        local forced = forceFrom and i > forceFrom and i <= forceTo
        local startForced = forceFrom and i == forceFrom
        if forced or (not startForced and cur and sp and sp.cont and cur.spot.cont
            and (distance(cur.spot, sp) or FAR) <= limit) then
            table.insert(cur.steps, x)
            if x.outside then cur.outside = true end
        else
            cur = { steps = { x }, spot = sp or {}, outside = x.outside, qid = x.qid, kind = x.kind }
            groups[#groups + 1] = cur
        end
    end
    return groups
end

-- The order is worked out once per zone and kept while you play it: it is worked out again when you
-- pick the zone, press Re-plan, level up, or change the filters. Steps you have done drop off.
local currentStop
local planCache = { key = nil, sig = nil, steps = nil, skipped = nil }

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
    return table.concat(parts, ",")
end

function QCG:GuidePlan(key, force)
    if not key or not self:GetGroups()[key] then return nil end
    local sig = planSignature()
    if force or planCache.key ~= key or planCache.sig ~= sig or planStale() then
        planCache.travel = nil
        planCache.key, planCache.sig = key, sig
        planCache.steps, planCache.skipped = self:BuildGuide(key)
        currentStop = nil
    end
    return planCache.steps, planCache.skipped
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

local function stepKey(x) return x.kind .. x.qid .. ":" .. (x.target and x.target.label or "") end

local function rebuildSteps()
    wipe(stepView)
    local key = QCG.db.guideZone
    local group = key and QCG:GetGroups()[key]
    bar:Hide()
    if not group then
        header:SetText("Quest guide")
        sub:SetText("Pick a zone or dungeon in the quest list (/qcg), then press Guide.")
        return
    end
    local _, skipped = QCG:GuidePlan(key)
    local steps = QCG:GuideSteps()
    -- Step 0: items quests want handed in that can be bought (auction house or a vendor).
    for _, p in ipairs(QCG:PrepItems(steps)) do stepView[#stepView + 1] = p end
    -- The stop you're on, kept whole so its finished actions stay ticked, then the rest in order.
    local stop = QCG:CurrentStop()
    local onIt, rest = {}, {}
    for _, x in ipairs(stop and stop.steps or {}) do onIt[stepKey(x)] = true end
    for _, x in ipairs(steps) do
        if not onIt[stepKey(x)] then x.optional = nil; rest[#rest + 1] = x end
    end
    local stops = groupSteps(rest)
    if stop then table.insert(stops, 1, stop) end
    local leftovers = QCG:LeftoverItems()
    -- Between stops, the flights and boats worth taking; before the first, from where you are now.
    local at
    local trips = 0
    for k, g in ipairs(stops) do
        local legs = k == 1 and QCG:TravelNow() or at and QCG.Route and QCG:Route(at, g.spot) or {}
        if #legs > 0 then trips = trips + 1 end
        for _, leg in ipairs(legs) do stepView[#stepView + 1] = { travel = leg } end
        stepView[#stepView + 1] = g
        if g.spot and g.spot.cont then at = g.spot end
        if k == 1 then
            for _, e in ipairs(leftovers) do stepView[#stepView + 1] = e end
        end
    end
    if #stops == 0 then
        for _, e in ipairs(leftovers) do stepView[#stepView + 1] = e end
    end
    for _, x in ipairs(skipped or {}) do stepView[#stepView + 1] = { qid = x.qid, by = x.by, skipped = true } end

    local left, total = remaining(group)
    header:SetText(group.name)
    if #steps == 0 then
        sub:SetText(string.format("All %d quests done here (with your filters)", total))
    else
        sub:SetText(string.format("%d of %d quests done, %d step%s to go", total - left, total, #stops + trips, #stops + trips == 1 and "" or "s"))
    end
    if total > 0 then
        bar:SetWidth(math.max(1, (WIDTH - 2 * EDGE) * (total - left) / total))
        bar:Show()
    end
end

-- Points the arrow at the guide's next step, unless you picked somewhere else or hid it for this step.
-- The stop the guide is on: kept until its own steps are done, so it doesn't jump while you work.
-- The window's first section and the arrow both use it.
function QCG:CurrentStop()
    local key = self.db.guideZone
    local stop = currentStop
    if stop and stop.zone == key then
        for _, x in ipairs(stop.steps) do
            if not x.optional and not self:StepDone(x) then return stop end
        end
    end
    stop = key and groupSteps(gatherFirstStop(self:GuideSteps()))[1] or nil
    if stop then
        stop.zone = key
        -- Its own copies: redrawing the list works out places and "optional" again on the plan's steps.
        for i, x in ipairs(stop.steps) do
            local copy = {}
            for k, v in pairs(x) do copy[k] = v end
            stop.steps[i] = copy
        end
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

-- The rides to take from here to the current step (Travel.lua). Second value: on a flight now.
function QCG:TravelNow()
    local step = self:CurrentStep()
    if not self.RouteFromHere then return {} end -- a new file: missing until the game is restarted
    return self:RouteFromHere(step and step.spot)
end

-- Points the arrow at the current step, or at the flight master or boat that takes you there.
function QCG:UpdateGuideTarget()
    if not (self.db and self.db.arrow and frame and frame:IsShown()) then return end
    local step, stop = self:CurrentStep()
    local cur = self:GetTarget()
    if not step then
        -- Nothing to point at: the arrow stays up and says so while the guide is open.
        if cur and cur.source == "guide" then self:ClearTarget() end
        if frame and frame:IsShown() then
            local x = stop and stop.steps[1]
            self:ShowIdleArrow(x and nextAction(x) or "Guide", x and stepText(x) or "Nothing left to do here")
        end
        return
    end
    local legs, flying = self:TravelNow()
    local leg = not flying and legs[1]
    local key = tostring(stop) .. ":" .. step.kind .. step.qid .. (step.target and step.target.label or "")
        .. (leg and (":" .. leg.how .. leg.from.name .. leg.to.name) or "")
    if cur and cur.source == "guide" and cur.step == key then return end
    if leg then
        local text = self:BoardText(leg)
        self:SetTarget(leg.from.map, leg.from.x, leg.from.y, text:sub(1, 1):upper() .. text:sub(2), "|cff66ccff" .. self:RideText(leg) .. "|r", "guide")
        self:GetTarget().step = key
        return
    end
    local title = nextAction(step)
    local sub = stepText(step)
    if #stop.steps > 1 then sub = sub .. string.format(" (%d at this stop)", #stop.steps) end
    self:SetTarget(step.spot.map, step.spot.x, step.spot.y, title, sub, "guide")
    self:GetTarget().step = key
end

---------------------------------------------------------------------- prep
-- Item classes that can't be bought: quest items (12). Unknown class (-1) is left out too.
local NOT_BUYABLE = { [12] = true, [-1] = true }

-- Items the remaining steps want collected that can be bought instead: { prep = itemID, count,
-- quests = {names}, vendor }. Left out once your bags hold enough.
function QCG:PrepItems(steps)
    local need, order = {}, {}
    for _, x in ipairs(steps) do
        local t = x.kind == "do" and x.target
        local item = t and t.item and self.Items[t.item]
        if item and not NOT_BUYABLE[item[5] or -1] then
            local e = need[t.item]
            if not e then
                e = { prep = t.item, count = 0, quests = {}, vendor = item[6] and item[6][1] }
                need[t.item] = e
                order[#order + 1] = e
            end
            e.count = e.count + (t.count or 1)
            e.quests[#e.quests + 1] = self:Name(x.qid)
        end
    end
    local out = {}
    for _, e in ipairs(order) do
        local have = QCG:ItemCount(e.prep)
        if have < e.count then out[#out + 1] = e end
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

---------------------------------------------------------------------- the actions of a stop
local LINE_ICON = { monster = "kill", item = "loot", object = "use" } -- the game's objective types

-- "4/10" for an objective that needs more than one, or nil.
local function countText(have, need)
    have, need = tonumber(have), tonumber(need)
    return need and need > 1 and math.min(have or 0, need) .. "/" .. need or nil
end

-- An objective line as the game's own tracker has it: "4/10 Kobold Vermin slain", count first.
local function trackerText(text)
    local have, need = text:match("(%d+)%s*/%s*(%d+)")
    if not have then return text end
    local rest = text:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
    return have .. "/" .. need .. " " .. rest
end

-- How a step's objective is done, worked out once for each place: it looks at every spawn of every source.
local function howFor(x, target)
    if not (x.how and x.how.spot == x.spot) then
        x.how = howTo(target, x.spot, 3)
        x.how.spot = x.spot
    end
    return x.how
end

-- The tracker lines for an objective step: one, or one for each of the quest's objectives when the
-- data can't say which of them it is. The game's own words and counts once the quest is in the log.
local function objectiveLines(x, add)
    local t = x.target
    local live = QCG:IsInLog(x.qid) and QCG:LiveObjectives(x.qid) or {}
    if t and t.name then
        local own = lineFor(live, t.name)
        local need = t.count or 1
        local text = own and trackerText(own[1])
            or t.item and math.min(QCG:ItemCount(t.item), need) .. "/" .. need .. " " .. t.name
            or "0/" .. need .. " " .. t.name .. (t.verb == "kill" and " slain" or "")
        add({ icon = howFor(x, t).icon, text = text, done = QCG:StepDone(x) })
        return
    end
    for _, o in ipairs(live) do
        add({ icon = LINE_ICON[o[3] or ""] or "explore", text = trackerText(o[1]), done = o[2] and true or QCG:StepDone(x) })
    end
    if #live == 0 then
        local text = QCG:Get(x.qid, "obj_text")
        add({ icon = "explore", text = text and text[1] or t and t.label or "Do the quest's objectives", done = QCG:StepDone(x) })
    end
end

-- What a run of objectives comes down to, from what each still needs: "Kill A, B and C. Loot D."
local ORDER = { "Kill", "Collect", "Use", "Get" }
local SUMMARY_WORD = { Kill = "Kill", Collect = "Loot", Use = "Use", Get = "Talk to" }
local function summaryText(hows)
    local groups = {}
    for _, h in ipairs(hows) do
        if h.how and #h.names > 0 then
            local g = groups[h.how]
            if not g then g = { names = {}, kind = h.kind }; groups[h.how] = g end
            g.word = g.word and "and" or "or" -- one objective's sources: any of them will do
            g.more = g.more or h.more
            for _, name in ipairs(h.names) do
                if not g[name] then g[name] = true; g.names[#g.names + 1] = name end
            end
        end
    end
    local out = {}
    for _, how in ipairs(ORDER) do
        local g = groups[how]
        if g then out[#out + 1] = SUMMARY_WORD[how] .. " " .. listNames(g.names, g.kind, painted, g.word, g.more) end
    end
    return #out > 0 and table.concat(out, ". ") or nil
end

-- One line for each action at a stop, in order: { icon, text, count, done, note, x }. What several
-- quests at one giver need comes under one "Talk to" line, ticked once all of it is done. Objectives
-- in a row get a summary of who to kill and what to use, and under it a line each with its count.
-- `current`: the stop you're on, which also says why a quest from elsewhere is there.
function QCG:StopLines(stop, current)
    local lines, giver = {}, nil
    local run -- the objectives in a row: their summary's line, and how each one left is done
    local function endRun()
        if not run then return end
        local text = summaryText(run)
        if text then table.insert(lines, run.at, { summary = true, text = text }) end
        run = nil
    end
    local function objective(x, target, done)
        giver = nil
        run = run or { at = #lines + 1 }
        if target and not done then run[#run + 1] = howFor(x, target) end
    end
    -- Returns what to say when the data doesn't know who it is.
    local function giverLine(x, kind, unknown)
        local name = x.spot and x.spot.label
        if not (kind and name and name ~= "?") then giver = nil; return unknown end
        if not (giver and giver.giver == kind .. name) then
            giver = { icon = kind == "obj" and "use" or "talk", giver = kind .. name, done = true, x = x,
                text = kind == "obj" and "Use " .. painted("object", name) or "Talk to " .. painted("friend", name) }
            lines[#lines + 1] = giver
        end
        giver.done = giver.done and self:StepDone(x)
    end
    local aside = false
    for _, x in ipairs(stop.steps) do
        local done, quest = self:StepDone(x), painted("quest", self:Name(x.qid))
        if x.kind ~= "do" and not x.starter or x.optional and not aside then endRun() end
        if x.optional and not aside then
            aside, giver = true, nil
            lines[#lines + 1] = { heading = "While you're here (can be finished later)" }
        end
        local function add(line)
            line.x, line.under = x, giver ~= nil
            lines[#lines + 1] = line
            return line
        end
        local why = current and (x.outside or x.extra) and x.why or nil
        if x.kind == "accept" then
            if x.starter then
                local have = done or self:ItemCount(x.starter.item) > 0
                objective(x, x.starter, have)
                add({ icon = howFor(x, x.starter).icon, text = (have and "1/1 " or "0/1 ") .. x.starter.name, done = have,
                    note = current and "Starts a quest" or nil })
                endRun()
            else
                why = giverLine(x, x.giver or (self:StarterOf(x.qid)), "Not known who gives it") or why
            end
            add({ icon = "accept", text = "Accept " .. quest, done = done, note = why })
        elseif x.kind == "turnin" then
            why = giverLine(x, (select(6, self:EnderOf(x.qid))), "Not known who takes it") or why
            local early = current and not done and self:IsInLog(x.qid) and not self:IsLogComplete(x.qid)
            add({ icon = "turnin", text = "Turn in " .. quest, done = done,
                note = early and "Its objectives aren't done yet" or why, warn = early })
        else
            objective(x, x.target, done)
            objectiveLines(x, add)
        end
    end
    endRun()
    return lines
end

-- The rides of one trip as lines. `flying`: already in the air on the first.
local function rideLines(legs, flying)
    local lines = {}
    for i, leg in ipairs(legs) do
        lines[#lines + 1] = { icon = "goto", text = "Go to " .. QCG:BoardText(leg), note = leg.how == "Fly" and leg.from.name or nil,
            done = flying and i == 1, leg = leg }
        lines[#lines + 1] = { icon = leg.how:lower(), text = QCG:RideText(leg), leg = leg }
    end
    return lines
end

-- A long shopping list is cut short until you open it, so it doesn't push the current step away.
local PREP_LINES = 4
local prepOpen = false

-- The guide as sections, one for each step, from what rebuildSteps left in stepView.
local function sections()
    local out, legs = {}, nil
    local no, stopNo = 0, 0
    local _, flying = QCG:TravelNow()
    local function section(s) out[#out + 1] = s; return s end
    for _, e in ipairs(stepView) do
        if not e.travel then legs = nil end
        if e.prep then
            local s = out[#out]
            if not (s and s.prep) then s = section({ title = "Prep: buy before you start", prep = true, lines = {} }) end
            s.lines[#s.lines + 1] = { icon = "buy", text = "Buy " .. painted("item", QCG:ItemName(e.prep)), prep = e,
                count = countText(QCG:ItemCount(e.prep), e.count),
                note = e.vendor and "Sold by " .. QCG:NpcName(e.vendor) or nil }
        elseif e.travel then
            if not legs then
                no, legs = no + 1, {}
                section({ legs = legs, current = no == 1 })
            end
            legs[#legs + 1] = e.travel
        elseif e.steps then
            no, stopNo = no + 1, stopNo + 1
            local away = awayZone(e.spot)
            section({ title = away, outside = away ~= nil, tag = e.steps[1].finishElsewhere and "ends elsewhere" or nil,
                current = no == 1, stop = e, detail = stopNo == 1 })
        elseif e.destroy then
            local s = out[#out]
            if not (s and s.clean) then s = section({ title = "Clean up: click an item to destroy it", clean = true, lines = {} }) end
            s.lines[#s.lines + 1] = { icon = "destroy", text = "Destroy " .. painted("item", QCG:ItemName(e.destroy)),
                count = e.count > 1 and "x" .. e.count or nil, note = "From " .. QCG:Name(e.qid), destroy = e.destroy, x = { qid = e.qid } }
        elseif e.skipped then
            local s = out[#out]
            if not (s and s.closed) then s = section({ title = "Can't do these too: closed by a quest above", closed = true, lines = {} }) end
            s.lines[#s.lines + 1] = { icon = "cross", text = painted("quest", QCG:Name(e.qid)), note = "Closed by " .. QCG:Name(e.by),
                x = { qid = e.qid }, off = true }
        end
    end
    for _, s in ipairs(out) do
        if s.prep and not prepOpen and #s.lines > PREP_LINES then
            local more = #s.lines - PREP_LINES + 1
            for i = #s.lines, PREP_LINES, -1 do s.lines[i] = nil end
            s.lines[PREP_LINES] = { text = "Show " .. more .. " more to buy", open = true }
        end
        if s.legs then
            s.title = "Travel to " .. s.legs[#s.legs].to.name
            s.lines = rideLines(s.legs, flying and s.current)
        elseif s.stop then
            s.lines = QCG:StopLines(s.stop, s.detail)
        end
    end
    return out
end

---------------------------------------------------------------------- drawing
-- Cells of Media/GuideIcons.tga (tools/media/make_guide_icons.py draws it), and each icon's colour.
local ICONS = {}
for i, name in ipairs({ "talk", "accept", "turnin", "kill", "loot", "use", "explore", "fly",
    "boat", "zeppelin", "tram", "goto", "buy", "destroy", "tick", "cross", "replan" }) do
    local col, row = (i - 1) % 8, math.floor((i - 1) / 8)
    ICONS[name] = { col / 8, (col + 1) / 8, row / 4, (row + 1) / 4 }
end
ICONS.skycutter = ICONS.zeppelin
local GOLD, GREEN, BONE = { 1, 0.82, 0 }, { 0.35, 0.85, 0.4 }, { 0.89, 0.85, 0.77 }
local MUTED, AMBER, LIGHT = "|cffb0a28c", "|cffffa040", "|cfff3ebdc"
local TINT = { accept = GOLD, turnin = GOLD, tick = GREEN }

local function setIcon(tex, name)
    tex:SetTexture("Interface\\AddOns\\QuestCompletionGuide\\Media\\GuideIcons")
    tex:SetTexCoord(unpack(ICONS[name] or ICONS["goto"]))
    tex:SetVertexColor(unpack(TINT[name] or BONE))
end

local HEAD_HEIGHT, PAD_HEIGHT, END_HEIGHT, CARD_GAP, LINE_MIN = 22, 5, 11, 6, 20
local TEXT_X, RIGHT = 32, 46 -- where a line's text starts, and the room kept for its count or tick
local INDENT = 14 -- for what is done at the giver on the "Talk to" line above
local rows, cards, drawn = {}, {}, {} -- frames in use, and the flat list they show
local heights = {} -- by text: measuring is the slow part
local measure

-- Where a line's text starts, and its width. A summary has no icon and no count: it takes the whole line.
local function textRoom(line)
    if line.summary then return 10, PANE - 20 end
    local x = TEXT_X + (line.under and INDENT or 0)
    return x, PANE - x - RIGHT
end

local function lineHeight(line)
    if line.heading then return LINE_MIN end
    local at, width = textRoom(line)
    local key = line.text .. "\n" .. (line.note or "") .. "\n" .. at
    if not heights[key] then
        measure.text:SetWidth(width)
        measure.note:SetWidth(width)
        measure.text:SetText(line.text)
        measure.note:SetText(line.note or "")
        heights[key] = math.max(LINE_MIN, math.ceil(measure.text:GetStringHeight())
            + (line.note and math.ceil(measure.note:GetStringHeight()) + 1 or 0) + 6)
    end
    return heights[key]
end

local function rowHeight(r)
    return r.line and lineHeight(r.line) or r.head and HEAD_HEIGHT or r.pad and PAD_HEIGHT or END_HEIGHT
end

local rowEnter, rowClick
local function makeRow()
    local row = CreateFrame("Button", nil, pane)
    row:SetScript("OnEnter", rowEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", rowClick)
    row:SetWidth(PANE)
    row.hover = row:CreateTexture(nil, "HIGHLIGHT")
    row.hover:SetAllPoints()
    row.hover:SetColorTexture(1, 1, 1, 0.05)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("TOPLEFT", 10, -2)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.text:SetPoint("TOPLEFT", TEXT_X, -3)
    row.text:SetWidth(PANE - TEXT_X - RIGHT)
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.note:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -1)
    row.note:SetWidth(PANE - TEXT_X - RIGHT)
    row.small = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- section titles
    row.small:SetPoint("LEFT", 10, 0)
    row.tag = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.tag:SetPoint("RIGHT", -10, 0)
    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.right:SetPoint("TOPRIGHT", -10, -3)
    row.right:SetJustifyH("RIGHT")
    for _, fs in ipairs({ row.text, row.note, row.small }) do fs:SetJustifyH("LEFT") end
    row.tick = row:CreateTexture(nil, "ARTWORK")
    row.tick:SetSize(14, 14)
    row.tick:SetPoint("TOPRIGHT", -10, -3)
    setIcon(row.tick, "tick")
    return row
end

local function fillHead(row, s)
    row.small:SetText((s.outside and AMBER or s.current and LIGHT or MUTED) .. (s.title or "") .. "|r")
    row.tag:SetText(s.tag and AMBER .. s.tag .. "|r" or "")
end

local function fillLine(row, line, s)
    if line.heading then
        row.small:SetText("|cffffd100" .. line.heading .. "|r")
        return
    end
    if line.icon then setIcon(row.icon, line.icon) end
    row.text:SetText(LIGHT .. line.text:gsub("|r", LIGHT))
    row.note:SetText(line.note and (line.warn and AMBER or MUTED) .. line.note .. "|r" or "")
    row.right:SetText(not line.done and line.count or "")
    local dim = (line.done or line.off) and 0.5 or 1
    row.icon:SetAlpha(dim)
    row.text:SetAlpha(dim)
    row.note:SetAlpha(dim)
end

local drawing = false
local function draw()
    if drawing then return end
    drawing = true
    local view = pane:GetHeight()
    -- The furthest it scrolls: the last rows that fill the window.
    local last, room = #drawn, view
    while last > 0 do
        room = room - rowHeight(drawn[last])
        if room < 0 then break end
        last = last - 1
    end
    offset = math.max(0, math.min(offset, last))
    slider:SetMinMaxValues(0, last)
    slider:SetValue(offset)
    slider:SetShown(last > 0)

    local y, used, card, usedCards = 0, 0, nil, 0
    for i = offset + 1, #drawn do
        if y >= view then break end
        local r, height = drawn[i], rowHeight(drawn[i])
        if not card or card.section ~= r.section then
            usedCards = usedCards + 1
            card = cards[usedCards]
            if not card then
                card = { back = pane:CreateTexture(nil, "BACKGROUND"), edge = pane:CreateTexture(nil, "BORDER") }
                card.edge:SetColorTexture(1, 0.82, 0, 0.9)
                card.edge:SetWidth(2)
                card.edge:SetPoint("TOPLEFT", card.back)
                card.edge:SetPoint("BOTTOMLEFT", card.back)
                cards[usedCards] = card
            end
            card.section, card.top = r.section, y
            card.back:ClearAllPoints()
            card.back:SetPoint("TOPLEFT", 0, -y)
            card.back:SetWidth(PANE)
            if r.section.current then card.back:SetColorTexture(1, 0.78, 0.42, 0.13) else card.back:SetColorTexture(1, 0.9, 0.75, 0.045) end
            card.back:Show()
            card.edge:SetShown(r.section.current or false)
        end
        if r.line or r.head then
            used = used + 1
            local row = rows[used] or makeRow()
            rows[used] = row
            row.entry = r
            row:SetHeight(height)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            for _, fs in ipairs({ row.text, row.note, row.small, row.tag, row.right }) do fs:SetText("") end
            local action = r.line and not r.line.heading and not r.line.summary
            if r.line and not r.line.heading then
                local at, width = textRoom(r.line)
                row.icon:SetPoint("TOPLEFT", at - 22, -2)
                row.text:SetPoint("TOPLEFT", at, -3)
                row.text:SetWidth(width)
                row.note:SetWidth(width)
            end
            row.icon:SetShown(action and r.line.icon and true or false)
            row.tick:SetShown(action and r.line.done or false)
            row:EnableMouse(action or false)
            if r.head then fillHead(row, r.section) else fillLine(row, r.line, r.section) end
            row:Show()
        end
        y = y + height
        card.back:SetHeight(math.max(1, math.min(y - (r.last and CARD_GAP or 0), view) - card.top))
    end
    for i = used + 1, #rows do rows[i]:Hide() end
    for i = usedCards + 1, #cards do cards[i].back:Hide(); cards[i].edge:Hide() end
    drawing = false
end

-- The whole window: works out what is left, and scrolls back to the top when the step changes.
local lastNow
function QCG:RefreshGuide()
    if not (frame and frame:IsShown()) then return end
    rebuildSteps()
    wipe(drawn)
    local list = sections()
    for _, s in ipairs(list) do
        -- A heading only where it says something: another zone, a trip, prep or clean-up.
        local titled = s.title or s.tag
        drawn[#drawn + 1] = { head = titled and true, pad = not titled, section = s }
        for _, line in ipairs(s.lines) do drawn[#drawn + 1] = { line = line, section = s } end
        drawn[#drawn + 1] = { last = true, section = s }
    end
    local now = self:CurrentStop()
    if now ~= lastNow then lastNow, offset = now, 0 end
    draw()
end
QCG.guideRows = drawn -- for tools/test

function rowEnter(row)
    local line = row.entry and row.entry.line
    if not line or line.heading or line.summary or line.open then return end
    local tt = GameTooltip
    tt:SetOwner(row, "ANCHOR_NONE")
    tt:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
    local hint = "Click: point the arrow here"
    if line.prep then
        local e = line.prep
        tt:AddLine("Buy " .. e.count .. " x " .. QCG:ItemName(e.prep), 1, 0.82, 0)
        tt:AddLine("Handed in for: " .. table.concat(e.quests, ", "), 1, 1, 1, true)
        tt:AddLine(e.vendor and ("Sold by " .. QCG:NpcName(e.vendor) .. ", or the Auction House") or "Auction House", 0.7, 0.7, 0.7, true)
        hint = e.vendor and "Click: point the arrow at the vendor"
    elseif line.leg then
        tt:AddLine(QCG:RideText(line.leg), 0.4, 0.8, 1)
        tt:AddLine("From " .. QCG:BoardText(line.leg) .. " (" .. line.leg.from.name .. ")", 1, 1, 1, true)
        if line.leg.how == "Fly" and not QCG.flightsKnown then
            tt:AddLine("The game didn't say which flight paths you know, so this may be one you don't.", 1, 0.6, 0.2, true)
        end
    else
        local t = line.x.kind == "do" and line.x.target or line.x.starter
        if t then tt:AddLine(doText({ target = t, spot = line.x.spot }, 6, painted), 1, 1, 1, true) end
        QCG:QuestTooltip(tt, line.x.qid)
        if line.x.why then tt:AddLine(line.x.why, 1, 0.6, 0.2, true) end
        if not (line.x.spot and line.x.spot.map) then hint = nil end
    end
    if line.destroy then
        tt:AddLine("No quest needs " .. QCG:ItemName(line.destroy) .. " any more.", 1, 1, 1, true)
        tt:AddLine("Click: destroy it for good, one stack at a time", 1, 0.6, 0.2, true)
    elseif hint then
        tt:AddLine(hint, 0.5, 0.5, 0.5)
    end
    tt:Show()
end

function rowClick(row)
    local line = row.entry and row.entry.line
    if not line then return end
    if line.open then
        prepOpen = true
        QCG:RefreshGuide()
    elseif line.destroy then
        local gone, why = QCG:DestroyLeftover(line.destroy)
        local name = QCG:ItemName(line.destroy)
        print("|cffffd100QuestCompletionGuide|r " .. (gone and "destroyed " .. name or "didn't destroy " .. name .. ": " .. why))
        GameTooltip:Hide() -- the line under the pointer changes
    elseif line.prep then
        local vendor = line.prep.vendor
        local map, x, y
        if vendor then map, x, y = QCG:SpawnOf("npc", vendor) end
        if map then QCG:SetTarget(map, x, y, QCG:NpcName(vendor), "Buy " .. QCG:ItemName(line.prep.prep), "manual") end
    elseif line.leg then
        local from = line.leg.from
        QCG:SetTarget(from.map, from.x, from.y, QCG:BoardText(line.leg), QCG:RideText(line.leg), "manual")
    elseif line.x and line.x.kind then
        local sp = line.x.spot
        if not (sp and sp.map and QCG:SetTarget(sp.map, sp.x, sp.y, nextAction(line.x), stepText(line.x), "manual")) then
            print("|cffffd100QuestCompletionGuide|r no map location for this step of " .. QCG:Name(line.x.qid))
        end
    end
end

-- A small button with one of our icons.
local function iconButton(name, size, tip, onClick)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    setIcon(b.icon, name)
    b:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(unpack(GOLD))
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        tip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        setIcon(self.icon, name)
        GameTooltip_Hide()
    end)
    b:SetScript("OnClick", onClick)
    return b
end

local function createFrame()
    frame = CreateFrame("Frame", "QuestCompletionGuideGuide", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    local pos = QCG.db.guidePos
    if pos then frame:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3]) else frame:SetPoint("CENTER", 0, 20) end
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(0.075, 0.060, 0.043, 0.95)
    frame:SetBackdropBorderColor(0.42, 0.32, 0.19, 1)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        QCG.db.guidePos = { point, x, y }
    end)
    frame:SetClampedToScreen(true)
    -- Not closed by Esc: only the close button (or /qcg guide) closes it.

    -- Top: the zone, how much of it is done, and the buttons. The zone is picked in the quest list.
    header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetTextColor(0.95, 0.92, 0.86) -- gold is kept for quests
    header:SetPoint("TOPLEFT", EDGE + 2, -10)
    header:SetWidth(WIDTH - 90)
    header:SetJustifyH("LEFT")
    header:SetWordWrap(false)
    sub = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", EDGE + 2, -30)
    sub:SetWidth(WIDTH - 2 * EDGE)
    sub:SetJustifyH("LEFT")
    sub:SetTextColor(0.69, 0.64, 0.55)
    local track = frame:CreateTexture(nil, "ARTWORK")
    track:SetColorTexture(1, 1, 1, 0.10)
    track:SetPoint("TOPLEFT", EDGE, -46)
    track:SetSize(WIDTH - 2 * EDGE, 3)
    bar = frame:CreateTexture(nil, "OVERLAY")
    bar:SetColorTexture(1, 0.82, 0, 0.9)
    bar:SetPoint("TOPLEFT", track)
    bar:SetHeight(3)
    iconButton("cross", 14, function(tt) tt:AddLine("Close") end, function()
        QCG.db.guideOpen = false
        frame:Hide()
    end):SetPoint("TOPRIGHT", -EDGE - 2, -11)
    iconButton("replan", 16, function(tt)
        tt:AddLine("Re-plan")
        tt:AddLine("Works the route out again from where you are.", 1, 1, 1, true)
        tt:AddLine(string.format("Planned route: about %d yards. A step in orange is outside this zone.", QCG.lastTravel or 0), 0.7, 0.7, 0.7, true)
    end, function()
        QCG:GuidePlan(QCG.db.guideZone, true)
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    end):SetPoint("TOPRIGHT", -EDGE - 26, -10)

    -- The steps, a section each.
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", EDGE, -TOP)
    pane:SetSize(PANE, HEIGHT - TOP - EDGE)
    pane:SetClipsChildren(true)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 2; draw() end)
    measure = makeRow()
    measure:Hide()

    slider = CreateFrame("Slider", nil, frame)
    slider:SetPoint("TOPRIGHT", -3, -TOP)
    slider:SetSize(6, HEIGHT - TOP - EDGE)
    slider:SetOrientation("VERTICAL")
    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(1, 1, 1, 0.28)
    thumb:SetSize(4, 48)
    slider:SetThumbTexture(thumb)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:SetScript("OnValueChanged", function(_, v)
        if drawing then return end
        offset = math.floor(v + 0.5)
        draw()
    end)

    frame:SetScript("OnShow", function()
        if not QCG.db.guideZone then QCG.db.guideZone = QCG:CurrentZoneKey() end
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    end)
    -- The guide's arrow goes with the window. A waypoint you set yourself stays.
    frame:SetScript("OnHide", function()
        if frame:IsShown() then return end -- the whole interface was hidden, not the guide
        local t = QCG:GetTarget()
        if not t then QCG:HideArrow() elseif t.source == "guide" then QCG:ClearTarget() end
    end)
    frame:Hide()
end

-- Opens the guide on a zone or dungeon (a key from the quest list's groups).
function QCG:OpenGuide(key)
    if not frame then createFrame() end
    key = key or self:CurrentZoneKey()
    if key and key ~= self.db.guideZone then
        prepOpen = false
        self.db.guideZone = key
        self:GuidePlan(key, true)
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

-- Moving about fires no event: look every two seconds whether the way to the current step changed
-- (a flight landed, a boat crossed, or you passed the point where flying stops being worth it).
local lastRide
C_Timer.NewTicker(2, function()
    if not (frame and frame:IsShown() and QCG.db.guideZone) then return end
    -- A quest taken, handed in or dropped without us hearing of it is caught here too.
    local stop = QCG:CurrentStop()
    for _, x in ipairs(stop and stop.steps or {}) do
        if QCG:QuestChanged(x.qid) then QCG:LogChanged(); break end
    end
    local legs, flying = QCG:TravelNow()
    local ride = flying and "flying" or ""
    for _, leg in ipairs(legs) do ride = ride .. ":" .. leg.how .. leg.from.name .. leg.to.name end
    if ride ~= lastRide then
        lastRide = ride
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    end
end)

QCG:OnRefresh(function()
    QCG:RefreshGuide()
    QCG:UpdateGuideTarget()
end)
