--[[ The completion guide. Pick a zone or dungeon on the left; the right side lists, in order,
every quest there you have not done, plus the quests that must come first wherever they are:
prerequisites earlier in a chain and breadcrumbs that lead in from other zones. ]]--
local _, QCG = ...
local F = QCG.QuestFields

local WIDTH, HEIGHT = 500, 420
local PANE = WIDTH - 50 -- the steps pane's inner width
local ZONE_ROWS, STEP_ROWS, ROW_HEIGHT = 30, 30, 16
local PROGRESS_LINES, PROGRESS_HEIGHT = 9, 158

local SKIP = { done = true, other = true, unavailable = true, unknown = true, missed = true,
    lowlevel = true, noskill = true, offseason = true }

---------------------------------------------------------------------- building a guide
local function giverKey(qid)
    local kind, id = QCG:StarterOf(qid)
    return kind and (kind .. (id or 0)) or ""
end

-- Turn-in NPC or object location: uiMapID, x, y, area, name.
function QCG:EnderOf(qid)
    local q = QCG.Quests[qid]
    if not q then return end
    for _, id in ipairs(q[F.en_npc] or {}) do
        local map, x, y, area = self:SpawnOf("npc", id)
        if map or area then return map, x, y, area, self:NpcName(id) end
    end
    for _, id in ipairs(q[F.en_obj] or {}) do
        local map, x, y, area = self:SpawnOf("obj", id)
        if map or area then return map, x, y, area, self:ObjectName(id) end
    end
    local npc = q[F.en_npc] and q[F.en_npc][1]
    if npc then return nil, nil, nil, nil, self:NpcName(npc) end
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

-- The objective lines of a quest in the log: { text, finished } each.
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
                if text ~= "" then out[#out + 1] = { text, o.finished } end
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
        out[#out + 1] = { label = "Kill " .. name, name = name, spots = allSpawns("npc", kill[i]), ents = { { "n", kill[i] } } }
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
        out[#out + 1] = { label = "Use " .. name, name = name, spots = allSpawns("obj", objs[i]), ents = { { "o", objs[i] } } }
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

-- Whether the game says one objective of a quest is done (matched by name), or the whole quest is.
function QCG:ObjectiveDone(qid, target)
    if self:IsLogComplete(qid) then return true end
    if not self:IsInLog(qid) then return false end
    local live, loaded = self:LiveObjectives(qid)
    if target.name then
        -- The game's line for it. Of several that fit, the one with least besides the name.
        local stem = target.name:sub(1, math.max(4, #target.name - 2)):lower()
        local best
        for _, o in ipairs(live) do
            if o[1]:lower():find(stem, 1, true) and (not best or #o[1] < #best[1]) then best = o end
        end
        if best then return best[2] and true or false end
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

local KIND_TEXT = { accept = "Pick up", ["do"] = "Do", turnin = "Turn in" }
local KIND_COLOR = { accept = "|cffffd100", ["do"] = "|cffffffff", turnin = "|cff66ff66" }

-- What to do for a step: text, where, and the spot.
-- What to do for an objective at the place the step picked: the mobs that are really there, nearest
-- first. "Kill" for mobs and "from" for friendly NPCs, so a drop doesn't read as a hand-out.
local SOURCES_HERE = 250 -- yards
local function doText(x, most)
    local t = x.target
    if not (t.item and t.ents and #t.ents > 0) then return t.label end
    local here = {}
    for n, e in ipairs(t.ents) do
        local best
        for _, sp in ipairs(allSpawns(e[1] == "n" and "npc" or "obj", e[2])) do
            local d = x.spot and x.spot.cont and distance(x.spot, sp)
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
    local how, names, more, listed = verb(here[1]), {}, 0, {}
    for k, e in ipairs(here) do
        local name = e.kind == "n" and QCG:NpcName(e.id) or QCG:ObjectName(e.id)
        if (k == 1 or e.d <= SOURCES_HERE) and verb(e) == how and not listed[name] then
            listed[name] = true
            if #names < (most or 3) then names[#names + 1] = name else more = more + 1 end
        end
    end
    local last = #names > 1 and more == 0 and table.remove(names)
    local who = table.concat(names, ", ") .. (last and " or " .. last or "") .. (more > 0 and " and others" or "")
    if how == "Kill" then return "Kill " .. who .. " for " .. t.name end
    return who == t.name and how .. " " .. t.name or how .. " " .. t.name .. " from " .. who
end

local function nextAction(x)
    local s = x.spot
    local where = ""
    if s and s.map then local info = C_Map.GetMapInfo(s.map); where = (info and info.name or "") .. string.format(" %.0f, %.0f", s.x, s.y) end
    local verb = x.kind == "accept" and (x.starter and "" or "Pick up from ") or x.kind == "turnin" and "Turn in to " or ""
    if x.kind == "do" and x.target then return doText(x, 1), where, s end
    return verb .. (s and s.label or "?"), where, s
end


---------------------------------------------------------------------- window
local frame, zoneRows, stepRows, zoneSlider, stepSlider, header, sub, progress
local zoneView, stepView = {}, {}
local zoneOffset, stepOffset = 0, 0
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

local function buildZoneView()
    wipe(zoneView)
    local bySection = {}
    for _, g in pairs(QCG:GetGroups()) do
        local left, total = remaining(g)
        if total > 0 and g.section ~= "Classes" and g.section ~= "Professions" and g.section ~= "Seasonal and other" then
            bySection[g.section] = bySection[g.section] or {}
            table.insert(bySection[g.section], { key = g.key, name = g.name, left = left, total = total })
        end
    end
    for _, section in ipairs(QCG.SECTIONS) do
        local list = bySection[section]
        if list then
            table.sort(list, function(a, b) return a.name < b.name end)
            zoneView[#zoneView + 1] = { header = section }
            for _, z in ipairs(list) do zoneView[#zoneView + 1] = z end
        end
    end
end

local function drawList(rows, view, offset, slider, fill)
    local maxOffset = math.max(0, #view - #rows)
    if offset > maxOffset then offset = maxOffset end
    slider:SetMinMaxValues(0, maxOffset)
    slider:SetValue(offset)
    if maxOffset == 0 then slider:Hide() else slider:Show() end
    for i, row in ipairs(rows) do
        local entry = view[offset + i]
        if entry then fill(row, entry, offset + i); row:Show() else row:Hide() end
    end
    return offset
end

local function fillZone(row, e)
    row.entry = e
    if e.header then
        row.left:SetText("|cffffd100" .. e.header .. "|r")
        row.right:SetText("")
    else
        local sel = QCG.db.guideZone == e.key
        row.left:SetText((sel and "|cff66bbff> " or "  |cffffffff") .. e.name .. "|r")
        row.right:SetText(e.left == 0 and "|cff40c040done|r" or ("|cffaaaaaa" .. e.left .. "|r"))
    end
end

-- Whether a step can be done right now, from the character's state.
local function doableNow(x)
    if x.kind == "accept" then return QCG:Status(x.qid) == "available" end
    if x.kind == "do" then return QCG:IsInLog(x.qid) and not QCG:StepDone(x) end
    return QCG:IsLogComplete(x.qid)
end

-- Builds the first stop from everything that can be done near the first step now: later steps of
-- this guide, quests from other zones whose giver is there, and quests in your log handed in there.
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
                    out[#out + 1] = { kind = "accept", qid = qid, spot = sp, extra = true,
                        why = "Also here, from " .. QCG:ZoneName(QCG:Get(qid, "zone")) }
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

local function stepText(x)
    local text = KIND_TEXT[x.kind]
    if x.kind == "do" and x.target then text = doText(x, 1) end
    return KIND_COLOR[x.kind] .. text .. ":|r " .. QCG:Name(x.qid)
end

local function fillStep(row, e, index)
    row.entry = e
    if e.prep then
        local have = QCG:ItemCount(e.prep)
        row.left:SetText(string.format("  |cffaaaaaa0.|r |cffffd100Buy|r %d x %s |cff888888(have %d) for %s|r", e.count, QCG:ItemName(e.prep),
            have, table.concat(e.quests, ", ")))
        row.right:SetText("|cffaaaaaa" .. (e.vendor and QCG:NpcName(e.vendor) or "Auction House") .. "|r")
        return
    end
    if e.header then
        row.left:SetText("|cffffd100" .. e.header .. "|r")
        row.right:SetText("")
        return
    end
    if e.travel then
        local leg = e.travel
        row.left:SetText(string.format("%s |cffaaaaaa%d.|r |cff66ccff%s|r", e.shownNo == 1 and "|cff66ff66>|r" or " ", e.shownNo or index,
            QCG:RideText(leg)))
        row.right:SetText("|cffaaaaaafrom " .. leg.from.name .. "|r")
        return
    end
    local qid = e.qid
    if e.skipped then
        row.left:SetText("|cff888888- " .. QCG:Name(qid) .. "|r")
        row.right:SetText("|cff888888other branch of " .. QCG:Name(e.by) .. "|r")
        return
    end
    index = e.shownNo or e.stopNo or index
    local mark = index == 1 and "|cff66ff66>|r" or " "
    local parts = {}
    local n = 0
    local steps = e.left or e.steps
    for _, x in ipairs(steps) do
        if not x.optional then parts[#parts + 1] = stepText(x); n = n + 1 end
    end
    local count = n > 1 and string.format("|cff66bbff(%d here)|r ", n) or ""
    row.left:SetText(string.format("%s |cffaaaaaa%d.|r %s%s", mark, index, count, table.concat(parts, "|cff888888, |r")))
    local _, where = nextAction(steps[1])
    local away = steps[1].finishElsewhere and "|cffff9933(ends elsewhere) |r" or ""
    row.right:SetText(away .. (e.outside and "|cffff9933" or "|cffaaaaaa") .. where .. "|r")
end

local function drawZones() zoneOffset = drawList(zoneRows, zoneView, zoneOffset, zoneSlider, fillZone) end
-- What the list shows: finished steps and stops drop off as soon as the game says they're done.
local shownSteps = {}
local function drawSteps()
    wipe(shownSteps)
    local stopNo = 0
    -- Step 0 and its headers go once your bags hold every prep item.
    local prepLeft = false
    for _, e in ipairs(stepView) do
        if e.prep and QCG:ItemCount(e.prep) < e.count then prepLeft = true end
    end
    local rides = {} -- shown only once the stop they lead to is
    for _, e in ipairs(stepView) do
        if e.prepHeader and not prepLeft then
            -- hidden
        elseif e.travel then
            rides[#rides + 1] = e
        elseif e.steps then
            local left = {}
            for _, x in ipairs(e.steps) do
                if not QCG:StepDone(x) then left[#left + 1] = x end
            end
            if #left > 0 then
                for _, r in ipairs(rides) do
                    stopNo = stopNo + 1
                    r.shownNo = stopNo
                    shownSteps[#shownSteps + 1] = r
                end
                stopNo = stopNo + 1
                e.left, e.shownNo = left, stopNo
                shownSteps[#shownSteps + 1] = e
            end
            rides = {}
        elseif e.prep then
            if QCG:ItemCount(e.prep) < e.count then shownSteps[#shownSteps + 1] = e end
        else
            shownSteps[#shownSteps + 1] = e
        end
    end
    stepOffset = drawList(stepRows, shownSteps, stepOffset, stepSlider, fillStep)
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

local function rebuildSteps()
    wipe(stepView)
    local key = QCG.db.guideZone
    local group = key and QCG:GetGroups()[key]
    if not group then
        header:SetText("Pick a zone or dungeon")
        sub:SetText("")
        return
    end
    local _, skipped = QCG:GuidePlan(key)
    local steps = QCG:GuideSteps()
    local outside = 0
    for _, x in ipairs(steps) do
        if x.outside and x.kind == "accept" then outside = outside + 1 end
    end
    -- Step 0: items quests want handed in that can be bought (auction house or a vendor).
    local prep = QCG:PrepItems(steps)
    if #prep > 0 then
        stepView[#stepView + 1] = { header = "Step 0: prep - buy these before you start", prepHeader = true }
        for _, p in ipairs(prep) do stepView[#stepView + 1] = p end
        stepView[#stepView + 1] = { header = "Route", prepHeader = true }
    end
    local stops = groupSteps(gatherFirstStop(steps))
    -- Between stops, the flights and boats worth taking; before the first, from where you are now.
    local at
    for k, g in ipairs(stops) do
        g.stopNo = k
        local legs = k == 1 and QCG:TravelNow() or at and QCG.Route and QCG:Route(at, g.spot) or {}
        for _, leg in ipairs(legs) do stepView[#stepView + 1] = { travel = leg } end
        stepView[#stepView + 1] = g
        if g.spot and g.spot.cont then at = g.spot end
    end
    if skipped and #skipped > 0 then
        stepView[#stepView + 1] = { header = "Can't do both: closed by a quest above" }
        for _, x in ipairs(skipped) do stepView[#stepView + 1] = { qid = x.qid, by = x.by, skipped = true } end
    end
    local left, total = remaining(group)
    header:SetText(group.name)
    if #steps == 0 then
        sub:SetText(string.format("All %d quests done here (with your filters)", total))
    else
        sub:SetText(string.format("%d stops (%d steps): %d of %d quests here left, %d from other zones first. Planned route about %d yards. Orange = outside this zone.",
            #stops, #steps, left, total, outside, QCG.lastTravel or 0))
    end
end

-- Points the arrow at the guide's next step, unless you picked somewhere else or hid it for this step.
-- The stop the guide is on: kept until its own steps are done, so it doesn't jump while you work.
-- The progress panel and the arrow both use it.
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

---------------------------------------------------------------------- current stop
local DONE_ICON = "|TInterface\\RAIDFRAME\\ReadyCheck-Ready:12|t "
local TODO_ICON = "|TInterface\\RAIDFRAME\\ReadyCheck-Waiting:12|t "

local function objectives(qid) return QCG:LiveObjectives(qid) end

-- Lines for the current stop: each step, and the objective counts of every quest being done there.
function QCG:StopProgress(stop)
    local lines = {}
    local function add(done, text) lines[#lines + 1] = (done and DONE_ICON or TODO_ICON) .. text end
    for _, x in ipairs(stop.steps) do
        local name = "|cffffffff" .. self:Name(x.qid) .. "|r"
        local label = x.spot and x.spot.label or "?"
        if x.kind == "accept" and x.starter then
            add(self:StepDone(x), "|cffaaaaaa" .. label .. "|r to start " .. name ..
                (x.optional and "  |cff66bbff(drops here: farm while you're here)|r" or ""))
        elseif x.kind == "accept" then
            add(self:StepDone(x), "Pick up " .. name .. " |cffaaaaaafrom " .. label .. "|r" ..
                (x.extra and "  |cff66bbff(other zone)|r" or ""))
        elseif x.kind == "turnin" then
            local ready = self:IsLogComplete(x.qid)
            add(self:StepDone(x), "Turn in " .. name .. " |cffaaaaaato " .. label .. "|r" ..
                (ready and "  |cff40c040ready|r" or (self:IsInLog(x.qid) and "  |cffff9933objectives not done|r" or "")))
        else
            local objs = objectives(x.qid)
            add(self:StepDone(x), name .. ": |cffaaaaaa" .. (x.target and doText(x) or label) .. "|r" ..
                (x.optional and "  |cff66bbff(mobs around here too: can finish later)|r" or ""))
            if #objs == 0 then
                -- Not in the log yet: the objectives from the data, one per line.
                local q = self.Quests[x.qid]
                local kill, item, obj = q[F.obj_kill], q[F.obj_item], q[F.obj_obj]
                for i = 1, #(kill or {}), 2 do objs[#objs + 1] = { self:NpcName(kill[i]) .. ": 0/" .. (kill[i + 1] or 1), false } end
                for i = 1, #(item or {}), 2 do objs[#objs + 1] = { self:ItemName(item[i]) .. ": 0/" .. (item[i + 1] or 1), false } end
                for i = 1, #(obj or {}), 2 do objs[#objs + 1] = { self:ObjectName(obj[i]) .. ": 0/" .. (obj[i + 1] or 1), false } end
                if #objs == 0 then
                    local text = self:Get(x.qid, "obj_text")
                    if text and text[1] then objs[1] = { text[1], false } end
                end
            end
            -- Only this step's objective, where it can be told apart.
            local mine = objs
            if x.target and x.target.name then
                local stem = x.target.name:sub(1, math.max(4, #x.target.name - 2)):lower()
                local only = {}
                for _, o in ipairs(objs) do
                    if o[1]:lower():find(stem, 1, true) then only[#only + 1] = o end
                end
                if #only > 0 then mine = only end
            end
            for _, o in ipairs(mine) do
                lines[#lines + 1] = "      " .. (o[2] and "|cff40c040" or "|cffffffff") .. o[1] .. "|r"
            end
        end
        local items = x.kind == "turnin" and self:Get(x.qid, "qitems")
        if items and #items > 0 then
            local names = {}
            for _, id in ipairs(items) do names[#names + 1] = self:ItemName(id) end
            lines[#lines + 1] = "      |cff888888After: destroy " .. table.concat(names, ", ") .. " if still in your bags|r"
        end
    end
    return lines
end

-- The stop stays on show, ticked step by step, until every step of it is done.
local function drawProgress()
    if not progress then return end
    local stop = QCG:CurrentStop()
    for _, fs in ipairs(progress.lines) do fs:SetText("") end
    if not stop then
        progress.title:SetText("Current stop: nothing left")
        return
    end
    local _, where = nextAction(stop.steps[1])
    local lines = QCG:StopProgress(stop)
    local legs, flying = QCG:TravelNow()
    if #legs > 0 then
        progress.title:SetText("Current step: |cff66ccff" .. QCG:RideText(legs[1]) .. "|r")
        table.insert(lines, 1, "|cffffd100Then" .. (where ~= "" and (": |cffffffff" .. where .. "|r") or "|r"))
        for i = #legs, 1, -1 do
            table.insert(lines, 1, TODO_ICON .. QCG:RideText(legs[i]) .. (flying and i == 1 and "  |cff66bbff(on the way)|r" or ""))
            if not (flying and i == 1) then
                table.insert(lines, 1, TODO_ICON .. "Go to " .. QCG:BoardText(legs[i]) .. " |cffaaaaaa(" .. legs[i].from.name .. ")|r")
            end
        end
    else
        progress.title:SetText("Current stop" .. (where ~= "" and (": |cffffffff" .. where .. "|r") or ""))
    end
    for i, fs in ipairs(progress.lines) do
        if i == PROGRESS_LINES and #lines > PROGRESS_LINES then
            fs:SetText("|cff888888... " .. (#lines - PROGRESS_LINES + 1) .. " more lines (hover the step)|r")
        else
            fs:SetText(lines[i] or "")
        end
    end
end

function QCG:RefreshGuide()
    if not (frame and frame:IsShown()) then return end
    rebuildSteps()
    drawSteps()
    drawProgress()
end

local function makeSlider(parent, top, bottom, x, onChange)
    local s = CreateFrame("Slider", nil, parent)
    s:SetPoint("TOPLEFT", x, top)
    s:SetPoint("BOTTOMLEFT", x, bottom)
    s:SetWidth(16)
    s:SetOrientation("VERTICAL")
    s:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    s:SetValueStep(1)
    s:SetObeyStepOnDrag(true)
    s:SetScript("OnValueChanged", function(_, v) onChange(math.floor(v + 0.5)) end)
    return s
end

local function makeRows(parent, n, x, y, width)
    local rows = {}
    for i = 1, n do
        local row = CreateFrame("Button", nil, parent)
        row:SetSize(width, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", x, y - (i - 1) * ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.left:SetPoint("LEFT", 2, 0)
        row.left:SetJustifyH("LEFT")
        row.left:SetWordWrap(false)
        row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.right:SetPoint("RIGHT", -2, 0)
        row.right:SetJustifyH("RIGHT")
        row.right:SetWordWrap(false)
        rows[i] = row
    end
    return rows
end

local function stepEnter(row)
    local e = row.entry
    if e and e.prep then
        GameTooltip:SetOwner(row, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
        GameTooltip:AddLine("Buy " .. e.count .. " x " .. QCG:ItemName(e.prep), 1, 0.82, 0)
        GameTooltip:AddLine("Handed in for: " .. table.concat(e.quests, ", "), 1, 1, 1, true)
        GameTooltip:AddLine(e.vendor and ("Sold by " .. QCG:NpcName(e.vendor) .. ", or the Auction House") or "Auction House", 0.7, 0.7, 0.7, true)
        if e.vendor then GameTooltip:AddLine("Click: point the arrow at the vendor", 0.5, 0.5, 0.5) end
        GameTooltip:Show()
        return
    end
    if e and e.travel then
        local leg = e.travel
        GameTooltip:SetOwner(row, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
        GameTooltip:AddLine(QCG:RideText(leg), 0.4, 0.8, 1)
        GameTooltip:AddLine("From " .. QCG:BoardText(leg) .. " (" .. leg.from.name .. ")", 1, 1, 1, true)
        if leg.how == "Fly" and not QCG.flightsKnown then
            GameTooltip:AddLine("The game didn't say which flight paths you know, so this may be one you don't.", 1, 0.6, 0.2, true)
        end
        GameTooltip:AddLine("Click: point the arrow there", 0.5, 0.5, 0.5)
        GameTooltip:Show()
        return
    end
    if not (e and e.qid) then return end
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
    if e.skipped then
        QCG:QuestTooltip(GameTooltip, e.qid)
        GameTooltip:Show()
        return
    end
    local _, where = nextAction(e.steps[1])
    if #e.steps > 1 then GameTooltip:AddLine(#e.steps .. " steps here, within " .. NEARBY .. " yards", 0.4, 0.73, 1) end
    if where ~= "" then GameTooltip:AddLine(where, 1, 1, 1) end
    for _, x in ipairs(e.steps) do
        local text = nextAction(x)
        GameTooltip:AddLine(stepText(x) .. "  |cffaaaaaa" .. text .. "|r", 1, 1, 1, true)
        if x.why then GameTooltip:AddLine("   " .. x.why, 1, 0.6, 0.2) end
    end
    if #e.steps == 1 then
        GameTooltip:AddLine(" ")
        QCG:QuestTooltip(GameTooltip, e.qid)
    else
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click: point the arrow here", 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

local function stepClick(row)
    local e = row.entry
    if e and e.prep and e.vendor then
        local map, x, y = QCG:SpawnOf("npc", e.vendor)
        if map then QCG:SetTarget(map, x, y, QCG:NpcName(e.vendor), "Buy " .. QCG:ItemName(e.prep), "manual") end
        return
    end
    if e and e.travel then
        local from = e.travel.from
        QCG:SetTarget(from.map, from.x, from.y, QCG:BoardText(e.travel), QCG:RideText(e.travel), "manual")
        return
    end
    if not (e and e.steps) then return end
    local first = e.steps[1]
    local text, _, sp = nextAction(first)
    if not (sp and sp.map and QCG:SetTarget(sp.map, sp.x, sp.y, text, KIND_TEXT[first.kind] .. ": " .. QCG:Name(first.qid), "manual")) then
        print("|cffffd100QuestCompletionGuide|r no map location for this step of " .. QCG:Name(first.qid))
    end
end

local function createFrame()
    frame = CreateFrame("Frame", "QuestCompletionGuideGuide", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    local pos = QCG.db.guidePos
    if pos then frame:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3]) else frame:SetPoint("CENTER", 0, 20) end
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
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

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Quest Completion Guide: guide")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() QCG.db.guideOpen = false; frame:Hide() end)

    -- The steps. The zone is picked in the quest list; its Guide button opens it here.
    local stepsPane = CreateFrame("Frame", nil, frame)
    stepsPane:SetPoint("TOPLEFT", 12, -34)
    stepsPane:SetPoint("BOTTOMRIGHT", -12, 12)
    header = stepsPane:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", 4, -4)
    local replan = CreateFrame("Button", nil, stepsPane, "UIPanelButtonTemplate")
    replan:SetSize(80, 20)
    replan:SetPoint("TOPRIGHT", -24, -2)
    replan:SetText("Re-plan")
    replan:SetScript("OnClick", function()
        QCG:GuidePlan(QCG.db.guideZone, true)
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    end)
    sub = stepsPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 4, -26)
    sub:SetWidth(PANE + 10)
    sub:SetJustifyH("LEFT")
    local rowsTop = -46 - PROGRESS_HEIGHT - 6
    stepRows = makeRows(stepsPane, math.floor((HEIGHT - 46 + rowsTop - 8) / ROW_HEIGHT), 0, rowsTop, PANE)
    for _, row in ipairs(stepRows) do
        row.left:SetPoint("RIGHT", -170, 0)
        row.right:SetWidth(166)
        row:SetScript("OnEnter", stepEnter)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnClick", stepClick)
    end
    stepSlider = makeSlider(stepsPane, rowsTop, 4, PANE + 4, function(v) if v ~= stepOffset then stepOffset = v; drawSteps() end end)

    -- Top: the current stop's progress, above the steps.
    progress = CreateFrame("Frame", nil, stepsPane, "BackdropTemplate")
    progress:SetPoint("TOPLEFT", 0, -44)
    progress:SetPoint("TOPRIGHT", 0, -44)
    progress:SetHeight(PROGRESS_HEIGHT)
    progress:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    progress:SetBackdropColor(0, 0, 0, 0.6)
    progress.title = progress:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    progress.title:SetPoint("TOPLEFT", 8, -7)
    progress.lines = {}
    for i = 1, PROGRESS_LINES do
        local fs = progress:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 10, -10 - i * 14)
        fs:SetPoint("RIGHT", -8, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        progress.lines[i] = fs
    end
    stepsPane:EnableMouseWheel(true)
    stepsPane:SetScript("OnMouseWheel", function(_, d) stepOffset = math.max(0, stepOffset - d * 3); drawSteps() end)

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
        self.db.guideZone = key
        self:GuidePlan(key, true)
        stepOffset = 0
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

-- Bags change: redraw so prep rows drop off as soon as you have the items.
local bags = CreateFrame("Frame")
bags:RegisterEvent("BAG_UPDATE_DELAYED")
bags:SetScript("OnEvent", function()
    if frame and frame:IsShown() then drawSteps() end
end)

QCG:OnRefresh(function()
    QCG:RefreshGuide()
    QCG:UpdateGuideTarget()
end)
