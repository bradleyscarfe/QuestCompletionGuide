--[[ What the guide has besides quests: the places that uncover a zone's map, its rare mobs, and the auction
house. Each is an "errand": a step of its own, ordered with the quests' steps (OrderActions in Guide.lua). A
place is done when the game has it uncovered. A rare is done when you kill it, or once you have looked in up
to MOST_STOPS of the places it can be and it wasn't there. The auction house is done when you have been there,
or there is nothing left to buy. A flight path is done when you know it (Travel.lua). An errand's id is a string
where a quest's is a number: "place1411:3" (the third of map 1411), "rare3270" (the NPC), "flight1452:Maethrya"
(the map and the flight master) or "auction", so everything that asks about a step by its id can tell. ]]--
local _, QCG = ...
if not (QCG.UI and QCG.Rares and QCG.Explore) then return end -- new files: missing until the game is restarted
local P, R, S = QCG.ExploreFields, QCG.RaresFields, QCG.RaresSeenFields
local SEEN = QCG.RaresSeen or {} -- only in a copy built with RareScanner's data

local HARDER = 3 -- levels above you that what is there may be; higher than that, it waits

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

-- An errand's id apart: "place", map, index; "rare", npc; "flight", flight master; or "auction".
local function whatIs(id)
    if id == "auction" then return id end
    local map, i = id:match("^place(%d+):(%d+)$")
    if map then return "place", tonumber(map), tonumber(i) end
    local master = id:match("^flight(.+)$")
    if master then return "flight", master end
    return "rare", tonumber(id:match("^rare(%d+)$"))
end

local shopping = {} -- what is to be bought at the auction house: see AuctionStep
function QCG:ErrandDone(id)
    local kind, n, i = whatIs(id)
    if kind == "auction" then
        if self:BeenToAuction() then return true end
        for _, e in ipairs(shopping) do if self:ItemCount(e.prep) < e.count then return false end end
        return true
    end
    if kind == "rare" then return mine().killed[n] or mine().looked[n] or false end
    if kind == "flight" then return not self.KnowsFlight or self:KnowsFlight(n) end
    if mine().been[id] or uncovered[n] and uncovered[n][i] then return true end
    if not askedAt[n] or GetTime() - askedAt[n] >= AGAIN then readMap(n) end
    return uncovered[n][i] or false
end

function QCG:ErrandName(id)
    local kind, n, i = whatIs(id)
    if kind == "auction" then return "the auction house" end
    if kind == "rare" then return self:NpcName(n) end
    if kind == "flight" then return "the flight path of " .. n:match("^%d+:(.*)$") end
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

-- The ways a rare walks on a map: a list of { x, y, x, y, ... }, or nil.
function QCG:RarePaths(npc, map)
    local r = self.Rares[npc]
    return r and r[R.paths] and r[R.paths][map]
end

---------------------------------------------------------------------- errands as steps
-- Whether a rare is one you can fight: not one of your own side, nor one friendly to both.
local function isPrey(r)
    local react = r[R.react]
    return not (react and react:find(UnitFactionGroup("player") == "Horde" and "H" or "A", 1, true))
end

local onMap -- [map] = the rares there, built once
local function raresOn(map)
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

local function step(id, target, level)
    return { kind = "do", errand = (whatIs(id)), qid = id, target = target, spot = target.spots[1], level = level }
end

-- What there is to do on a guide's map besides quests, that your level and the filters allow, as steps.
function QCG:ErrandsIn(key)
    local map = QCG.GuideMap and QCG:GuideMap(key) or tonumber(key:match("^m(%d+)$"))
    return map and self:ErrandsOn(map) or {}
end
function QCG:ErrandsOn(map)
    local out, most = {}, (UnitLevel("player") or 1) + HARDER
    local side = UnitFactionGroup("player") == "Horde" and P.lvlH or P.lvlA
    local function open(id) return not QCG:IsSkipped(id) and not QCG:ErrandDone(id) end
    for i, p in ipairs(self:Option("places") and QCG.Explore[map] or {}) do
        local id, level = "place" .. map .. ":" .. i, p[side] or 0
        if level <= most and open(id) then
            local name = QCG:ErrandName(id)
            local sp = spot(map, p[P.x], p[P.y], name)
            if sp then
                out[#out + 1] = step(id, { label = "Discover " .. name, name = name, verb = "place", count = 1, spots = { sp }, ents = {} }, level)
            end
        end
    end
    for _, npc in ipairs(self:Option("rares") and raresOn(map) or {}) do
        local r, id = QCG.Rares[npc], "rare" .. npc
        local level = r[R.level]
        if level and level <= most and (self:Option("elite") or not r[R.elite]) and isPrey(r) and open(id) then
            local target = huntFor(npc, map)
            if target then out[#out + 1] = step(id, target, level) end
        end
    end
    for _, x in ipairs(self:FlightsToLearn(map)) do out[#out + 1] = x end
    return out
end

-- The flight masters of a map whose flight path you don't know, or can't tell yet, as steps.
function QCG:FlightsToLearn(map)
    local out = {}
    for _, m in ipairs(self.FlightMasters and self:FlightMasters(map) or {}) do
        local id = "flight" .. m.key
        if not self:IsSkipped(id) and not self:ErrandDone(id) then
            local does = self:FlightsRead(m.cont) and "Learn the flight path" or "Open the flight map"
            local sp = { map = m.map, x = m.x, y = m.y, cont = m.cont, north = m.north, west = m.west, label = m.npc }
            out[#out + 1] = step(id, { label = does .. ": " .. m.npc, does = does, name = m.npc, verb = "learn", count = 1, spots = { sp }, ents = {} })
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

-- The step to go to an auction house of your own side, where there is something to buy for these steps; nil
-- without. The route takes the one that is the least out of the way.
function QCG:AuctionStep(steps)
    if not self.Auctions then return end
    shopping = {}
    for _, e in ipairs(self:PrepItems(steps)) do
        if not e.vendor then shopping[#shopping + 1] = e end
    end
    if self:ErrandDone("auction") then return end
    -- One in each city, and not the neutral ones: those are another market.
    local side, spots, cities = UnitFactionGroup("player") == "Horde" and "H" or "A", {}, {}
    for _, a in ipairs(self.Auctions) do
        if a[5] == side and not cities[a[1]] then
            cities[a[1]] = true
            spots[#spots + 1] = spot(a[1], a[2], a[3], a[4])
        end
    end
    if #spots == 0 then return end
    return step("auction", { label = "Buy at the auction house", name = "the auction house", verb = "buy", count = 1, spots = spots, ents = {} })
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
QCG.RaresKilled = function() return mine().killed end -- for tools/test
local function lookRound()
    if not (QCG.EachNear and (QCG:Option("rares") or QCG.db.radarRares)) then return end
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
    if not self.db then return end
    lookRound()
    local key = self.db.guideZone
    if not key then return end
    local map = self.GuideMap and self:GuideMap(key) or tonumber(key:match("^m(%d+)$")) -- none for a dungeon: its errands are along the way
    if map and map ~= C_Map.GetBestMapForUnit("player") then return end
    if UnitOnTaxi and UnitOnTaxi("player") or not self.GuideErrands then return end
    local me, moved = {}, false
    me.cont, me.north, me.west = self:PlayerWorldPos()
    if not me.cont then return end
    for _, x in ipairs(self:GuideErrands()) do moved = (x.errand == "rare" or x.errand == "place") and lookedAt(x, me, GetTime()) or moved end
    if moved then changed() end
end
C_Timer.NewTicker(0.5, function() QCG:CheckErrands() end)

-- Leaving the auction house is being done there: what you bought is in the mail.
local market = CreateFrame("Frame")
pcall(market.RegisterEvent, market, "AUCTION_HOUSE_CLOSED")
market:SetScript("OnEvent", function()
    if QCG.db and QCG.LeaveAuction then QCG:LeaveAuction() end
end)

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
    if kind == "auction" then
        tt:AddLine("The auction house", 1, 0.82, 0)
        tt:AddLine("Buy what is on the list before you start. What you don't buy is a step on the way.", 1, 1, 1, true)
        return
    end
    if kind == "flight" then
        tt:AddLine(n:match("^%d+:(.*)$"), 1, 0.82, 0)
        tt:AddLine("Talking to a flight master teaches you the flight path. The flight map there shows which others you know on this continent, and the guide flies you only by those.", 1, 1, 1, true)
        return
    end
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
