--[[ What the guide has besides quests: the places that uncover a zone's map, and its rare mobs. Each is an
"errand": a step of its own, put on the quests' route where it costs the least extra walking. A place is
done when the game has it uncovered. A rare is done when you kill it, or once you have looked in up to
MOST_STOPS of the places it can be and it wasn't there. An errand's id is a string where a quest's is a number: "place1411:3" (the
third of map 1411) or "rare3270" (the NPC), so everything that asks about a step by its id can tell. ]]--
local _, QCG = ...
if not (QCG.UI and QCG.Rares and QCG.Explore) then return end -- new files: missing until the game is restarted
local P, R, S = QCG.ExploreFields, QCG.RaresFields, QCG.RaresSeenFields
local SEEN = QCG.RaresSeen or {} -- only in a copy built with RareScanner's data

local HARDER = 3 -- levels above you that what is there may be; higher than that, it waits
local EARLY = 50 -- yards an errand has to save for each level its place is above the quests round it

for id, r in pairs(QCG.Rares) do
    if not QCG.Npcs[id] then QCG.Npcs[id] = { r[R.name] } end -- for its name; quests know nothing of it
end

---------------------------------------------------------------------- what is done
-- For each character: { killed = { [npc] = true }, looked = { [npc] = true }, been = { [errand id] = true } }.
local function mine()
    local who = UnitGUID and UnitGUID("player") or "?"
    QCG.db.world = QCG.db.world or {}
    local w = QCG.db.world[who]
    if not w then
        w = { killed = {}, looked = {}, been = {} }
        QCG.db.world[who] = w
    end
    return w
end

local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- Which places of a map the game has uncovered. It says so in two ways: the pieces of map art it draws, and
-- the areas it knows at a point. Once uncovered, always uncovered, so that is kept.
local uncovered, askedAt = {}, {} -- [map] = { [index] = true }, and when the game was last asked
local AGAIN = 2 -- seconds
local function readMap(map)
    local places = QCG.Explore[map]
    local known = uncovered[map] or {}
    uncovered[map], askedAt[map] = known, GetTime()
    local api = C_MapExplorationInfo
    if not (places and api) then return known end
    local art = {}
    for _, m in ipairs({ map, unpack(QCG.ExploreAlso and QCG.ExploreAlso[map] or {}) }) do
        for _, piece in ipairs(api.GetExploredMapTextures and readable(api.GetExploredMapTextures(m)) or {}) do
            for _, file in ipairs(piece.fileDataIDs or {}) do art[file] = true end
            if piece.offsetX then art[piece.offsetX .. ":" .. piece.offsetY] = true end
        end
    end
    for i, p in ipairs(places) do
        if not known[i] then
            known[i] = art[(p[P.ox] or 0) .. ":" .. (p[P.oy] or 0)] or nil
            for _, file in ipairs(p[P.files] or {}) do known[i] = known[i] or art[file] end
            local at = not known[i] and api.GetExploredAreaIDsAtPosition
            for _, area in ipairs(at and readable(at(map, CreateVector2D(p[P.x] / 100, p[P.y] / 100))) or {}) do
                for _, own in ipairs(p[P.areas] or {}) do known[i] = known[i] or area == own or nil end
            end
        end
    end
    return known
end

-- An errand's id apart: "place", map, index; or "rare", npc.
local function whatIs(id)
    local map, i = id:match("^place(%d+):(%d+)$")
    if map then return "place", tonumber(map), tonumber(i) end
    return "rare", tonumber(id:match("^rare(%d+)$"))
end

function QCG:ErrandDone(id)
    local kind, n, i = whatIs(id)
    if kind == "rare" then return mine().killed[n] or mine().looked[n] or false end
    if mine().been[id] or uncovered[n] and uncovered[n][i] then return true end
    if not askedAt[n] or GetTime() - askedAt[n] >= AGAIN then readMap(n) end
    return uncovered[n][i] or false
end

function QCG:ErrandName(id)
    local kind, n, i = whatIs(id)
    if kind == "rare" then return self:NpcName(n) end
    local p = self.Explore[n] and self.Explore[n][i]
    if not p then return "?" end
    local area = p[P.areas] and p[P.areas][1]
    local name = area and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)
    return name and name ~= "" and name or p[P.name]
end

---------------------------------------------------------------------- where a rare can be
-- The spots left to look at for a rare on a map, kept while you play. Being within `reach` of one is
-- having looked there: more for a rare that walks far, so that MOST_STOPS cover it where they can.
local REACH, MOST_STOPS, FURTHEST = 40, 3, 160
local hunts = {} -- [npc .. ":" .. map] = the errand's target (see objectiveTargets in Guide.lua)

local function spot(map, x, y, label)
    local cont, north, west = QCG:WorldPos(map, x, y)
    return cont and { map = map, x = x, y = y, cont = cont, north = north, west = west, label = label } or nil
end
local function yards(a, b) return QCG:Yards(a.cont, a.north, a.west, b.cont, b.north, b.west) or math.huge end

-- How many places to stand in cover them all.
local function stops(spots, reach)
    local at = {}
    for _, sp in ipairs(spots) do
        local near = false
        for _, a in ipairs(at) do near = near or yards(a, sp) <= reach end
        if not near then at[#at + 1] = sp end
    end
    return #at
end

local function huntFor(npc, map)
    local key = npc .. ":" .. map
    local t = hunts[key]
    if t and #t.spots > 0 and t.looks < MOST_STOPS then return t end
    local name, spots = QCG:NpcName(npc), {}
    for _, places in ipairs({ QCG.Rares[npc][R.places] or false, SEEN[npc] and SEEN[npc][S.places] or false }) do
        local points = places and places[map] or {}
        for i = 1, #points - 1, 2 do spots[#spots + 1] = spot(map, points[i], points[i + 1], name) end
    end
    if #spots == 0 then return end
    if t then t.lookedFrom = nil end
    local reach = REACH
    while reach < FURTHEST and stops(spots, reach) > MOST_STOPS do reach = math.min(FURTHEST, reach * 1.25) end
    t = t or {}
    t.label, t.name, t.verb, t.count, t.spots, t.reach, t.looks = "Look for " .. name, name, "rare", 1, spots, reach, 0
    t.ents = { { "n", npc } }
    hunts[key] = t
    return t
end

-- When each rare was last seen alive near you.
local seenAt = {}
local STILL_HERE = 10 -- seconds
function QCG:RareSeen(npc) return seenAt[npc] ~= nil and GetTime() - seenAt[npc] <= STILL_HERE end
-- Whether any is, for the radar to come up without anywhere to go.
function QCG:RareAbout()
    if not self.db.radarRares then return false end
    for npc in pairs(seenAt) do if self:RareSeen(npc) then return true end end
    return false
end

-- Whether a rare you haven't killed can be near here, for Compass.lua to turn nameplates on to see it by.
local PLATES_FROM = 100 -- yards from a place it has been seen: they walk about, and you walk on
local haunts, hauntsOf -- { spot, npc = } for each place on the map you're on
function QCG:RareCanBeNear()
    local map = C_Map.GetBestMapForUnit("player")
    local cont, north, west = self:PlayerWorldPos()
    if not (map and cont and self.db.radarRares) then return false end
    if hauntsOf ~= map then
        haunts, hauntsOf = {}, map
        for npc, r in pairs(QCG.Rares) do
            for _, places in ipairs(self:RarePrey()["n" .. npc] and { r[R.places] or false, SEEN[npc] and SEEN[npc][S.places] or false } or {}) do
                local points = places and places[map] or {}
                for i = 1, #points - 1, 2 do
                    local at = spot(map, points[i], points[i + 1])
                    if at then at.npc = npc; haunts[#haunts + 1] = at end
                end
            end
        end
    end
    if #haunts == 0 then hauntsOf = nil end -- asked again: the game may not have the map yet
    local killed = self:RaresKilled()
    for _, at in ipairs(haunts) do
        if not killed[at.npc] and (self:Yards(cont, north, west, at.cont, at.north, at.west) or math.huge) <= PLATES_FROM then return true end
    end
    return false
end

---------------------------------------------------------------------- on the world map
-- What is still to do on a map, for Map.lua, whatever your level and the step you're on: places to discover, and
-- rares. { { id = the errand's, kind = "place" or "rare", x, y, spots = where else a rare can be, paths } }
local APART, ON_PATH = 3, 2 -- percent of the map: less is the same spot, or on the way it walks
local function between(x, y, x1, y1, x2, y2) -- from a point to a piece of a path
    local dx, dy = x2 - x1, y2 - y1
    local along = dx * dx + dy * dy
    local t = along > 0 and math.max(0, math.min(1, ((x - x1) * dx + (y - y1) * dy) / along)) or 0
    return math.sqrt((x1 + dx * t - x) ^ 2 + (y1 + dy * t - y) ^ 2)
end
local function rareOnMap(npc, map)
    local r = QCG.Rares[npc]
    local paths = r[R.paths] and r[R.paths][map]
    local points = r[R.places] and r[R.places][map] or SEEN[npc] and SEEN[npc][S.places] and SEEN[npc][S.places][map]
    if not points then return end
    local mark = { id = "rare" .. npc, kind = "rare", paths = paths, spots = {} }
    local first = 1 -- where it spawns; without a path the spot in the middle of the others stands for them all
    if not paths then
        local best = math.huge
        for i = 1, #points - 1, 2 do
            local sum = 0
            for j = 1, #points - 1, 2 do sum = sum + math.abs(points[i] - points[j]) + math.abs(points[i + 1] - points[j + 1]) end
            if sum < best then first, best = i, sum end
        end
    end
    mark.x, mark.y = points[first], points[first + 1]
    local kept = { { mark.x, mark.y } }
    for i = 1, #points - 1, 2 do
        local x, y, new = points[i], points[i + 1], true
        for _, k in ipairs(kept) do new = new and between(x, y, k[1], k[2], k[1], k[2]) >= APART end
        for _, path in ipairs(paths or {}) do
            for j = 1, #path - 3, 2 do new = new and between(x, y, path[j], path[j + 1], path[j + 2], path[j + 3]) >= ON_PATH end
        end
        if new then
            kept[#kept + 1] = { x, y }
            mark.spots[#mark.spots + 1] = { x = x, y = y }
        end
    end
    return mark
end

local rareMarks = {} -- [map] = its rares, worked out once
local raresOn -- below
function QCG:WorldMarks(map)
    local out = {}
    for i, p in ipairs(self.db.mapPlaces and self.Explore[map] or {}) do
        local id = "place" .. map .. ":" .. i
        if not self:ErrandDone(id) then out[#out + 1] = { id = id, kind = "place", x = p[P.x], y = p[P.y] } end
    end
    if not self.db.mapRares then return out end
    if not rareMarks[map] then
        rareMarks[map] = {}
        for _, npc in ipairs(raresOn(map)) do table.insert(rareMarks[map], rareOnMap(npc, map)) end
    end
    for _, mark in ipairs(rareMarks[map]) do
        if not mine().killed[tonumber(mark.id:match("%d+"))] then out[#out + 1] = mark end
    end
    return out
end

---------------------------------------------------------------------- errands as steps
-- Whether a rare is one you can fight: not one of your own side, nor one friendly to both.
local function isPrey(r)
    local react = r[R.react]
    return not (react and react:find(UnitFactionGroup("player") == "Horde" and "H" or "A", 1, true))
end

local onMap -- [map] = the rares there, built once
function raresOn(map)
    if not onMap then
        onMap = {}
        for id, r in pairs(QCG.Rares) do
            local maps = {}
            for m in pairs(r[R.places] or {}) do maps[m] = true end
            for m in pairs(SEEN[id] and SEEN[id][S.places] or {}) do maps[m] = true end
            for m in pairs(maps) do
                onMap[m] = onMap[m] or {}
                table.insert(onMap[m], id)
            end
        end
        for _, list in pairs(onMap) do table.sort(list) end
    end
    return onMap[map] or {}
end

local function step(id, target, level, why)
    return { kind = "do", errand = whatIs(id), qid = id, target = target, spot = target.spots[1], level = level, why = why }
end

-- What there is to do on a guide's map besides quests, that your level and the filters allow.
local function errandsIn(key)
    local out, map = {}, tonumber(key:match("^m(%d+)$"))
    if not map then return out end
    local most, show = (UnitLevel("player") or 1) + HARDER, QCG.db.show
    local side = UnitFactionGroup("player") == "Horde" and P.lvlH or P.lvlA
    local function open(id) return not QCG:IsSkipped(id) and not QCG:ErrandDone(id) end
    for i, p in ipairs(show.places and QCG.Explore[map] or {}) do
        local id, level = "place" .. map .. ":" .. i, p[side] or 0
        if level <= most and open(id) then
            local name = QCG:ErrandName(id)
            local sp = spot(map, p[P.x], p[P.y], name)
            if sp then
                out[#out + 1] = step(id, { label = "Discover " .. name, name = name, verb = "place", count = 1, spots = { sp }, ents = {} }, level)
            end
        end
    end
    for _, npc in ipairs(show.rares and raresOn(map) or {}) do
        local r, id = QCG.Rares[npc], "rare" .. npc
        local level = r[R.level]
        if level and level <= most and (show.elite or not r[R.elite]) and isPrey(r) and open(id) then
            local target = huntFor(npc, map)
            if target then out[#out + 1] = step(id, target, level) end
        end
    end
    return out
end

local function nearest(target, from)
    local best, bestD
    for _, sp in ipairs(target.spots) do
        local d = from and yards(from, sp) or 0
        if not best or d < bestD then best, bestD = sp, d end
    end
    return best, bestD
end

-- The quests' steps with the errands between them. An errand the saved route `order` has stays behind the
-- step it came after; any other goes where it adds the least: the way there and on, and EARLY yards for
-- each level it is above the highest quest so far. `keyOf`: a step's name in the order (stepKey).
function QCG:WithErrands(steps, key, from, order, keyOf)
    local new = errandsIn(key)
    if #new == 0 then return steps end
    local out, byKey = {}, {}
    if order then
        local present, behind, last = {}, { [false] = {} }, false
        for _, x in ipairs(steps) do present[keyOf(x)] = x end
        for _, x in ipairs(new) do byKey[keyOf(x)] = x end
        for _, entry in ipairs(order) do
            local k = entry:match("^(.*)|%d*$")
            if byKey[k] then
                table.insert(behind[last], byKey[k])
                byKey[byKey[k]], byKey[k] = true, nil
            elseif present[k] then
                last = present[k]
                behind[last] = behind[last] or {}
            end
        end
        for _, x in ipairs(behind[false]) do out[#out + 1] = x end
        for _, x in ipairs(steps) do
            out[#out + 1] = x
            for _, e in ipairs(behind[x] or {}) do out[#out + 1] = e end
        end
    else
        for i, x in ipairs(steps) do out[i] = x end
    end
    if not (from and from.cont) then
        local cont, north, west = self:PlayerWorldPos()
        from = { cont = cont, north = north, west = west }
    end
    -- The cheapest place in the route as it is now: how much it adds, the index it goes before, its spot.
    local function cheapest(e)
        local best, at, where
        local before, high = from.cont and from or nil, 0
        for i = 1, #out + 1 do
            local x = out[i]
            local sp = x and x.spot
            if not x or sp and sp.cont then
                local own, way = nearest(e.target, before)
                if before or not x then
                    local cost = (before and way or 0) + (x and yards(own, sp) - yards(before, sp) or 0)
                    if cost == cost and x then cost = cost + EARLY * math.max(0, e.level - high) end -- (not a number: another continent)
                    if cost == cost and (not best or cost < best) then best, at, where = cost, i, own end
                end
                before = sp
            end
            local lvl = x and x.kind ~= "accept" and (x.level or self:Get(x.qid, "level"))
            if lvl and lvl > high then high = lvl end
        end
        return best or math.huge, at or #out + 1, where or e.target.spots[1]
    end
    local queue = {}
    for i, e in ipairs(new) do
        if not byKey[e] then queue[#queue + 1] = { e = e, n = i, cost = (cheapest(e)) } end
    end
    table.sort(queue, function(a, b) if a.cost ~= b.cost then return a.cost < b.cost end return a.n < b.n end)
    for _, q in ipairs(queue) do
        local _, at, where = cheapest(q.e)
        q.e.spot = where
        table.insert(out, at, q.e)
    end
    return out
end

-- The next place to look, once you have been at the one the step was at. Whether it moved.
function QCG:MoveErrand(x)
    for _, sp in ipairs(x.target.spots) do if sp == x.spot then return false end end
    local cont, north, west = self:PlayerWorldPos()
    x.spot = nearest(x.target, cont and { cont = cont, north = north, west = west }) or x.spot
    return true
end

-- Starts over with the rares you looked for and didn't find.
function QCG:LookAgain()
    wipe(mine().looked)
    wipe(hunts)
end

---------------------------------------------------------------------- finding out
local function changed() QCG:Invalidate() end

-- Rares near you, alive or dead: Compass.lua looks at everything that has a name plate or a mark.
local prey -- the ids to look for, as WantedNear in Guide.lua has them
function QCG:RarePrey()
    if not prey then
        prey = {}
        for id, r in pairs(QCG.Rares) do if isPrey(r) then prey["n" .. id] = true end end
    end
    return prey
end
function QCG:RaresKilled() return mine().killed end
local function lookRound()
    if not (QCG.EachNear and (QCG.db.show.rares or QCG.db.radarRares)) then return end
    local w = mine()
    QCG:EachNear(QCG:RarePrey(), function(id, _, unit, dead)
        local npc = tonumber(id:sub(2))
        if not dead then
            seenAt[npc] = GetTime()
            return
        end
        if w.killed[npc] then seenAt[npc] = nil; return end
        -- Its body, and the loot is yours: you killed it, alone or with others.
        if unit and readable(UnitIsTapDenied and UnitIsTapDenied(unit) or false) == false then
            w.killed[npc], seenAt[npc] = true, nil
            changed()
        end
    end)
end

-- Being at a place for a moment is having looked there: what is near takes a little to show up.
local STAY = 1.5 -- seconds
local AT_PLACE, AT_PLACE_STAY = 15, 6 -- yards and seconds: at a place the game still doesn't uncover
local since = {} -- spot -> when you got there
local function lookedAt(x, me, now)
    local rare = x.errand == "rare"
    local reach, stay = rare and x.target.reach or AT_PLACE, rare and STAY or AT_PLACE_STAY
    local npc, spots, looked = rare and tonumber(x.qid:match("%d+")), x.target.spots, false
    for i = #spots, 1, -1 do
        local sp = spots[i]
        if yards(me, sp) > reach then since[sp] = nil
        else
            since[sp] = since[sp] or now
            if now - since[sp] >= stay and not (rare and QCG:RareSeen(npc)) then
                since[sp], looked = nil, true
                if rare then table.remove(spots, i) end
            end
        end
    end
    if not looked then return false end
    if not rare then
        mine().been[x.qid] = true
    else
        -- What you look at on the way from one place to the next is all one look.
        local t, at = x.target, x.target.lookedFrom
        if not at or yards(me, at) > reach then t.looks, t.lookedFrom = t.looks + 1, me end
        if #spots == 0 or t.looks >= MOST_STOPS then mine().looked[npc] = true end
    end
    return true
end

function QCG:CheckErrands()
    if not (self.db and self.db.show) then return end
    lookRound()
    if not self.db.guideZone or self.db.guideZone ~= "m" .. tostring(C_Map.GetBestMapForUnit("player")) then return end
    if UnitOnTaxi and UnitOnTaxi("player") or not self.GuideErrands then return end
    local me, moved = {}, false
    me.cont, me.north, me.west = self:PlayerWorldPos()
    if not me.cont then return end
    for _, x in ipairs(self:GuideErrands()) do moved = lookedAt(x, me, GetTime()) or moved end
    if moved then changed() end
end
C_Timer.NewTicker(0.5, function() QCG:CheckErrands() end)

-- The game says when it uncovers something; which place it was is read again then.
local events = CreateFrame("Frame")
for _, event in ipairs({ "MAP_EXPLORATION_UPDATED", "PLAYER_ENTERING_WORLD", "LOOT_OPENED" }) do pcall(events.RegisterEvent, events, event) end
events:SetScript("OnEvent", function(_, event)
    if not QCG.db then return end
    if event == "LOOT_OPENED" then -- a rare you loot is one you killed, also when nothing showed it dying
        for i = 1, GetNumLootItems and GetNumLootItems() or 0 do
            local guid = readable(GetLootSourceInfo and GetLootSourceInfo(i))
            local npc = type(guid) == "string" and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
            if npc and QCG.Rares[npc] and not mine().killed[npc] then
                mine().killed[npc], seenAt[npc] = true, nil
                changed()
            end
        end
        return
    end
    wipe(askedAt)
    changed()
end)

---------------------------------------------------------------------- tooltip
local MOST_DROPS, OFTEN = 8, 5 -- lines; and a drop this likely (%) is listed whatever its quality

-- What a rare drops, best first: { { id, chance or false, quality or false }, ... }. The game loads items when
-- first asked for them, so a list can be short the first time.
function QCG:RareDrops(npc)
    local out, seen = {}, {}
    local function add(id, chance)
        if seen[id] then return end
        seen[id] = true
        local quality = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
        if not quality and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        out[#out + 1] = { id, chance, quality or false }
    end
    for id, chance in (SEEN[npc] and SEEN[npc][S.loot] or ""):gmatch("(%d+):([%d%.]+)") do add(tonumber(id), tonumber(chance)) end
    for _, id in ipairs(self.Rares[npc][R.drops] or {}) do add(id, false) end
    table.sort(out, function(a, b)
        local qa, qb = math.max(a[3] or 0, 1), math.max(b[3] or 0, 1) -- poor and common alike
        if qa ~= qb then return qa > qb end
        if (a[2] or 0) ~= (b[2] or 0) then return (a[2] or 0) > (b[2] or 0) end
        return a[1] < b[1]
    end)
    return out
end

function QCG:ErrandTooltip(tt, id)
    local kind, n, i = whatIs(id)
    if kind == "place" then
        tt:AddLine(self:ErrandName(id), 1, 0.82, 0)
        tt:AddLine("Going there uncovers this part of the map.", 1, 1, 1, true)
        local level = self.Explore[n][i][UnitFactionGroup("player") == "Horde" and P.lvlH or P.lvlA]
        if level then tt:AddLine("Mobs there are about level " .. level, 0.7, 0.7, 0.7) end
        return
    end
    local r, more = self.Rares[n], SEEN[n]
    tt:AddLine(r[R.name] .. "  |cffffffff[" .. (r[R.level] or "?") .. "]|r", 1, 0.82, 0)
    tt:AddLine(r[R.elite] and "Rare elite" or "Rare", 0.7, 0.7, 0.7)
    if more and more[S.min] then
        tt:AddLine(string.format("Back %d to %d minutes after it dies", more[S.min] / 60, (more[S.max] or more[S.min]) / 60), 0.7, 0.7, 0.7)
    end
    local drops, shown = self:RareDrops(n), 0
    for _, d in ipairs(drops) do
        if shown < MOST_DROPS and ((d[3] or 0) >= 3 or (d[2] or 0) >= OFTEN or not more) and d[3] ~= 0 then
            if shown == 0 then tt:AddLine(" "); tt:AddLine("Drops", 1, 0.82, 0) end
            shown = shown + 1
            local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[d[3] or 1]
            local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(d[1]) or self:ItemName(d[1])
            tt:AddDoubleLine((color and color.hex or "|cffffffff") .. name .. "|r", d[2] and "|cffaaaaaa" .. d[2] .. "%|r" or "")
        end
    end
    if #drops > shown and shown > 0 then tt:AddLine("and " .. #drops - shown .. " more, less often", 0.7, 0.7, 0.7) end
end
