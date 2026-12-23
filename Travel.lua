-- QuestCompletionGuide: how to get from one place to another: flight paths, boats, zeppelins, tram.
local _, QCG = ...

local sqrt = math.sqrt

-- Costs are in yards on foot, so a ride is only taken where it beats walking there.
local FLY_COST, FLY_FIXED = 0.2, 150 -- a flight is about five times faster, plus the stop to take it
local DOCK_COST = 700 -- waiting for the boat and the crossing
local WORTH_IT = 0.8 -- a ride has to come to less than this share of the walk
local MIN_WALK = 600 -- yards: anything nearer is walked
local NEXT_DOOR = 300 -- yards: this near, a spot over the border of a zone is no trip

-- Docks, zeppelin towers and the tram: { map, x, y, name, map, x, y, name, kind, faction, one way }.
-- As they run on WoW Forever, which has some that Classic Era doesn't.
local DOCKS = {
    { 1411, 51.2, 13.4, "Orgrimmar", 1420, 61.3, 58.6, "Undercity", "Zeppelin", "H" },
    { 1411, 50.4, 14.3, "Orgrimmar", 1434, 31.6, 29.0, "Grom'gol Base Camp", "Zeppelin", "H" },
    { 1420, 60.4, 59.1, "Undercity", 1434, 31.0, 30.2, "Grom'gol Base Camp", "Zeppelin", "H" },
    { 1412, 34.3, 25.8, "Skywatcher Plateau", 2521, 58.0, 81.0, "Zephras Isle", "Zeppelin", "H" },
    { 1416, 12.5, 51.8, "Dalaran", 2521, 65.0, 81.0, "Zephras Isle", "Skycutter", "A" },
    { 1413, 63.7, 38.6, "Ratchet", 1434, 25.8, 73.1, "Booty Bay", "Boat", "AH" },
    { 1446, 69.0, 23.0, "Steamwheedle Port", 2548, 79.0, 52.3, "Powderfuse Port", "Boat", "AH" },
    { 1437, 5.0, 63.5, "Menethil Harbor", 1445, 71.6, 56.4, "Theramore Isle", "Boat", "A" },
    { 1439, 33.2, 40.2, "Auberdine", 1438, 55.2, 95.0, "Rut'theran Village", "Boat", "A" },
    { 1439, 32.4, 43.8, "Auberdine", 1453, 22.0, 57.0, "Stormwind Harbor", "Boat", "A" },
    { 1444, 43.3, 42.8, "the Feralas coast", 1444, 31.0, 39.7, "Feathermoon Stronghold", "Boat", "A" },
    { 1453, 69.4, 30.5, "Stormwind City", 1455, 76.6, 51.2, "Ironforge", "Tram", "A" },
    -- One boat goes round these three.
    { 1437, 4.6, 57.1, "Menethil Harbor", 1424, 50.5, 65.0, "Southshore", "Boat", "A", true },
    { 1424, 50.5, 65.0, "Southshore", 1439, 32.4, 43.8, "Auberdine", "Boat", "A", true },
    { 1439, 32.4, 43.8, "Auberdine", 1437, 4.6, 57.1, "Menethil Harbor", "Boat", "A", true },
}

---------------------------------------------------------------------- flight points
local function place(map, x, y, name)
    local c, n, w = QCG:WorldPos(map, x, y)
    return c and { map = map, x = x, y = y, name = name, cont = c, north = n, west = w } or nil
end

local function mapName(map)
    local info = C_Map.GetMapInfo(map)
    return info and info.name or "?"
end

-- Which flight paths each character knows. The game only shows it on the flight map of a flight master, for that
-- continent, so it is kept from there: { known = { [flight master, "map:name", or the game's id] = true },
-- read = { [continent] = true } }. A flight path isn't forgotten, so what was known once stays.
local function mine()
    local who = UnitGUID and UnitGUID("player") or "?"
    QCG.db.flights = QCG.db.flights or {}
    QCG.db.flights[who] = QCG.db.flights[who] or { known = {}, read = {} }
    return QCG.db.flights[who]
end
-- Whether the flight map of a continent was seen.
function QCG:FlightsRead(cont) return mine().read[cont] or false end
function QCG:KnowsFlight(key) return mine().known[key] or false end

-- The flight masters of your side, all of them or those of one map.
local masters
function QCG:FlightMasters(map)
    if not masters then
        local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
        masters = {}
        for _, f in ipairs(QCG.Flights) do
            local p = f[5]:find(side, 1, true) and place(f[1], f[2], f[3], mapName(f[1]))
            if p then
                p.npc, p.key = f[4], f[1] .. ":" .. f[4]
                masters[#masters + 1] = p
            end
        end
    end
    if not map then return masters end
    local out = {}
    for _, m in ipairs(masters) do if m.map == map then out[#out + 1] = m end end
    return out
end
local BESIDE, ON_FLIGHT_MAP = 250, 500 -- yards: how far the game's flight points are from ours, there and on the flight map
local function masterAt(cont, north, west, within)
    local best, bestD
    for _, m in ipairs(QCG:FlightMasters()) do
        local d = QCG:Yards(cont, north, west, m.cont, m.north, m.west)
        if d and d < within and (not bestD or d < bestD) then best, bestD = m, d end
    end
    return best
end

-- The flight points the game's maps have for this character, or nil when this client doesn't list them. They say
-- where a flight goes to by the game's id. That one isn't discovered yet can be believed, that it is can't.
local function gameNodes()
    if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then return end
    local faction = Enum and Enum.FlightPathFaction or { Neutral = 0, Horde = 1, Alliance = 2 }
    local own = UnitFactionGroup("player") == "Horde" and faction.Horde or faction.Alliance
    local maps, seen, out = {}, {}, {}
    for _, map in pairs(QCG.AreaToMap) do maps[map] = true end
    for map in pairs(maps) do
        local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, map)
        for _, n in ipairs(ok and nodes or {}) do
            local x, y = n.position.x, n.position.y
            -- A map also lists the rest of its continent's, off its edges; "zz" ones are retired.
            if not seen[n.nodeID] and x >= 0 and x <= 1 and y >= 0 and y <= 1 and not n.name:find("^zz") then
                seen[n.nodeID] = true
                if n.faction == faction.Neutral or n.faction == own then
                    local p = place(map, x * 100, y * 100, n.name)
                    if p then p.id, p.undiscovered = n.nodeID, n.isUndiscovered; out[#out + 1] = p end
                end
            end
        end
    end
    return #out > 0 and out or nil
end

-- Reads the flight map that is open. Whether that told anything new.
function QCG:ReadFlights()
    local map, cont, north, west = GetTaxiMapID and GetTaxiMapID(), QCG:PlayerWorldPos()
    local ok, nodes = pcall(function() return C_TaxiMap.GetAllTaxiNodes(map) end)
    if not (map and cont and ok and nodes) then return false end
    local state, here, w = Enum and Enum.FlightPathState or { Current = 0, Reachable = 1 }, false, mine()
    local new = false
    local function know(key)
        if key and not w.known[key] then w.known[key], new = true, true end
    end
    for _, node in ipairs(nodes) do
        if node.state == state.Current or node.state == state.Reachable then
            local at = node.position and place(map, node.position.x * 100, node.position.y * 100)
            local m = node.state == state.Current and masterAt(cont, north, west, BESIDE)
                or at and masterAt(at.cont, at.north, at.west, ON_FLIGHT_MAP)
            know(node.nodeID)
            know(m and m.key)
            here = here or node.state == state.Current
        end
    end
    for _, node in ipairs(new and gameNodes() or {}) do -- and by its place on the zone's own map, which is more exact
        local m = w.known[node.id] and masterAt(node.cont, node.north, node.west, BESIDE)
        know(m and m.key)
    end
    if here and not w.read[cont] then w.read[cont], new = true, true end
    return new
end

-- Flight points to use: those you know. On a continent whose flight map you haven't seen yet, any of them may be one,
-- so a trip there goes to the nearest flight master to look (`unread`). Our data says who and where the flight master is.
local function flightNodes()
    local nodes, out, w = gameNodes(), {}, mine()
    if nodes then
        for _, node in ipairs(nodes) do
            local m = masterAt(node.cont, node.north, node.west, BESIDE)
            if m then
                node.npc, node.key, node.map, node.x, node.y = m.npc, m.key, m.map, m.x, m.y
                node.north, node.west = m.north, m.west
            end
        end
    else
        nodes = {}
        for i, m in ipairs(QCG:FlightMasters()) do
            nodes[i] = {}
            for k, v in pairs(m) do nodes[i][k] = v end
        end
    end
    for _, node in ipairs(nodes) do
        local known = node.id and w.known[node.id] or node.key and w.known[node.key]
        node.unread = not w.read[node.cont]
        if known or node.unread and not node.undiscovered then out[#out + 1] = node end
    end
    return out
end

---------------------------------------------------------------------- routes
-- Every flight point and dock, with the cheapest way straight from each to each.
local net
local routes = {} -- worked out already, by both ends

local function walk(a, b)
    if a.cont ~= b.cont then return end
    local dn, dw = a.north - b.north, a.west - b.west
    return sqrt(dn * dn + dw * dw)
end

local function buildNet()
    local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local nodes = flightNodes()
    for _, n in ipairs(nodes) do n.fly = true end
    local cross = {}
    for _, d in ipairs(DOCKS) do
        if d[10]:find(side, 1, true) then
            local a, b = place(d[1], d[2], d[3], d[4]), place(d[5], d[6], d[7], d[8])
            if a and b then
                nodes[#nodes + 1] = a
                nodes[#nodes + 1] = b
                cross[a] = { [b] = d[9] }
                if not d[11] then cross[b] = { [a] = d[9] } end
            end
        end
    end
    local cost, how = {}, {}
    for i, a in ipairs(nodes) do
        cost[i], how[i] = {}, {}
        for j, b in ipairs(nodes) do
            if i ~= j then
                local d = walk(a, b)
                local c, h = d, nil
                if d and a.fly and b.fly and d * FLY_COST + FLY_FIXED < d then c, h = d * FLY_COST + FLY_FIXED, "Fly" end
                local kind = cross[a] and cross[a][b]
                if kind and (not c or DOCK_COST < c) then c, h = DOCK_COST, kind end
                cost[i][j], how[i][j] = c, h
            end
        end
    end
    net = { nodes = nodes, cost = cost, how = how }
end

-- What it costs to get from a spot to each flight point and dock, and the one before each on the way.
local function nodesFrom(from)
    if not net then buildNet() end
    local nodes, cost = net.nodes, net.cost
    local dist, prev, done = {}, {}, {}
    for i, n in ipairs(nodes) do dist[i] = walk(from, n) end
    while true do
        local u
        for i = 1, #nodes do
            if not done[i] and dist[i] and (not u or dist[i] < dist[u]) then u = i end
        end
        if not u then break end
        done[u] = true
        for v, c in pairs(cost[u]) do
            if not done[v] and (not dist[v] or dist[u] + c < dist[v]) then dist[v], prev[v] = dist[u] + c, u end
        end
    end
    return dist, prev
end

-- The rides to take from one place to another, in order: { how = "Fly", from = node, to = node }.
-- Empty when walking is as good, or when no ride goes there. `keep` is for a trip already begun:
-- it then only has to beat walking at all, so the advice doesn't flip on the way.
local function findRoute(from, to, keep)
    if not net then buildNet() end
    local direct = walk(from, to)
    if direct and direct < MIN_WALK then return {} end
    local nodes, how = net.nodes, net.how
    local dist, prev = nodesFrom(from)
    local last, total
    for i, n in ipairs(nodes) do
        local d = dist[i] and walk(n, to)
        if d and (not total or dist[i] + d < total) then last, total = i, dist[i] + d end
    end
    if not last or (direct and total >= direct * (keep and 1 or WORTH_IT)) then return {} end
    local legs = {}
    while prev[last] do
        local h = how[prev[last]][last]
        if h then table.insert(legs, 1, { how = h, from = nodes[prev[last]], to = nodes[last], unread = h == "Fly" and nodes[last].unread or nil }) end
        last = prev[last]
    end
    return legs
end

-- The rides between two spots (tables with cont, north and west).
function QCG:Route(from, to)
    if not (from and to and from.cont and to.cont) then return {} end
    local key = table.concat({ from.cont, from.north, from.west, to.cont, to.north, to.west }, ":")
    if not routes[key] then routes[key] = findRoute(from, to) end
    return routes[key]
end

-- How long the way between two spots takes, as yards on foot: walking, or the rides where they are quicker.
-- `far` when there is no way. From each spot, getting to every flight point and dock is worked out once.
local reach = {} -- by spot
local function toNodes(a)
    local key = a.cont .. ":" .. a.north .. ":" .. a.west
    local out = reach[key]
    if not out then
        out = nodesFrom(a)
        reach[key] = out
    end
    return out
end
function QCG:TravelYards(from, to, far)
    local direct = walk(from, to)
    if direct and direct < MIN_WALK then return direct end
    if not net then buildNet() end
    local best = direct and direct * WORTH_IT
    for i, d in pairs(toNodes(from)) do
        local on = walk(net.nodes[i], to)
        if on and (not best or d + on < best) then best = d + on end
    end
    -- A ride that isn't worth it is not taken: then it is the walk.
    if best and direct and best >= direct * WORTH_IT then best = direct end
    return best or far
end

-- The rides from where you are now to a spot. In the air, or where the game gives no position (on
-- some boats, in instances), the trip begun stands. Second value: on a flight now.
local trip, tripTo
function QCG:RouteFromHere(to)
    if not (to and to.cont) then return {} end
    local key = to.cont .. ":" .. to.north .. ":" .. to.west
    local same = tripTo == key
    if UnitOnTaxi and UnitOnTaxi("player") then return same and trip or {}, true end
    local c, n, w = self:PlayerWorldPos()
    if not c then return same and trip or {} end
    trip = findRoute({ cont = c, north = n, west = w }, to, same and trip and #trip > 0)
    tripTo = key
    return trip
end

-- The zone a map is in: a cave or a cellar can have a map of its own.
local function zoneOf(map)
    local info = C_Map.GetMapInfo(map)
    while info and info.mapType == 5 and info.parentMapID and info.parentMapID > 0 do
        map = info.parentMapID
        info = C_Map.GetMapInfo(map)
    end
    return map
end

-- The rides from one spot to another, with going to its zone on foot as the last leg where they don't
-- end in it: { how = "Walk", to = spot with the zone's name }. So being in another zone is always a
-- trip, also when no ride beats walking there or none is known.
function QCG:WithWalk(rides, from, to)
    local last = rides[#rides] and rides[#rides].to or from
    if not (last.cont and last.map and to.map) or zoneOf(last.map) == zoneOf(to.map) then return rides end
    local yards = self:Yards(last.cont, last.north, last.west, to.cont, to.north, to.west)
    if yards and yards < NEXT_DOOR then return rides end
    local legs = { unpack(rides) }
    legs[#legs + 1] = { how = "Walk", to = { map = to.map, x = to.x, y = to.y, name = mapName(zoneOf(to.map)) } }
    return legs
end

-- `unread`: the flight map there has to be looked at first, to know where you can fly.
-- `paint` colours the name of who or where: paint(kind, name).
local function bare(_, name) return name end
function QCG:RideText(leg, paint)
    if leg.unread then return "Open the " .. (paint or bare)("place", "flight map") end
    return (leg.how == "Walk" and "Go" or leg.how) .. " to " .. (paint or bare)("place", leg.to.name)
end

-- Where to go to take a ride.
function QCG:BoardText(leg, paint)
    paint = paint or bare
    if leg.how == "Fly" then return leg.from.npc and ("flight master " .. paint("friend", leg.from.npc)) or "the flight master" end
    return "the " .. leg.how:lower() .. " at " .. paint("place", leg.from.name)
end

-- A flight point discovered, or Re-plan: work it all out again.
function QCG:ForgetRoutes()
    net = nil
    wipe(routes)
    wipe(reach)
end
local function learned()
    QCG:ForgetRoutes()
    QCG:Invalidate()
end
local watch = CreateFrame("Frame")
for _, e in ipairs({ "TAXI_NODE_STATUS_CHANGED", "TAXIMAP_OPENED", "PLAYER_ENTERING_WORLD", "UI_INFO_MESSAGE" }) do pcall(watch.RegisterEvent, watch, e) end
watch:SetScript("OnEvent", function(_, event, _, message)
    if not QCG.db then return end
    if event == "UI_INFO_MESSAGE" then -- the first talk with a flight master teaches you the flight path, and shows no map
        if not ERR_NEWTAXIPATH or message ~= ERR_NEWTAXIPATH then return end
        local cont, north, west = QCG:PlayerWorldPos()
        local m = cont and masterAt(cont, north, west, BESIDE)
        if m then mine().known[m.key] = true end
    elseif event == "TAXIMAP_OPENED" then
        if not QCG:ReadFlights() then return end
    end
    learned()
end)
