-- Which flight paths you know, from the flight map to the guide, in a world where the zones lie as they do in the game.
-- Usage, from the repo's root: lua5.1 tools/test/flights.lua (under a minute)
local s = io.open("tools/test/run.lua"):read("*a")
s = s:sub(1, select(2, s:find("runTimers%(%)", (s:find("\nlocal function fire%(")))))
s = s:gsub('return "Alliance" end', 'return "Horde" end', 1):gsub('return "Human", "Human", 1', 'return "Orc", "Orc", 2', 1)
    :gsub("LEVEL = 20", "LEVEL = 60", 1)
    :gsub("C_Map%.GetPlayerMapPosition = function", 'C_Map.GetWorldPosFromMapPos = dofile("tools/test/world.lua")(vec)\n%0', 1)
assert(loadstring(s .. [==[

local QCG, checks = ns, 0
QCG.THINK_ROUNDS, QCG.AuctionStep = false, nil
QCG.db.options.complete.places, QCG.db.options.complete.rares = false, false
local function is(got, want, what) checks = checks + 1; assert(got == want, what .. ": '" .. tostring(got) .. "', not '" .. tostring(want) .. "'") end
local here = { 1420, 60, 55 }
C_Map.GetBestMapForUnit = function() return here[1] end
C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
local byKey = {}
for _, m in ipairs(QCG:FlightMasters()) do byKey[m.key] = m end
local function go(m) here = { m.map, m.x, m.y } end
local function forget() QCG.db.flights = nil; QCG:ForgetRoutes(); QCG:Invalidate(); runTimers() end
local function lines()
    QCG:RefreshGuide()
    local out = {}
    for _, r in ipairs(QCG.guideRows) do if r.line and r.line.text then out[#out + 1] = r.line.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end end
    return "\n" .. table.concat(out, "\n") .. "\n"
end

-- The game's lists say that all is discovered, as on the real client; the flight map says what is known.
local knows, open, first = {}, nil, nil
local FACTION = 1
C_TaxiMap = {
    GetTaxiNodesForMap = function(map)
        local out = {}
        for i, f in ipairs(QCG.Flights) do
            if f[1] == map then
                out[#out + 1] = { nodeID = i, name = "FP" .. i, faction = f[5] == "A" and 2 or f[5] == "H" and 1 or 0, position = vec(f[2] / 100, f[3] / 100), isUndiscovered = false }
            end
        end
        return out
    end,
    GetAllTaxiNodes = function()
        local out, me = {}, { QCG:PlayerWorldPos() }
        for i, f in ipairs(QCG.Flights) do
            local c, n, w = QCG:WorldPos(f[1], f[2], f[3])
            local key = f[1] .. ":" .. f[4]
            if c == me[1] and byKey[key] then
                local at = (QCG:Yards(me[1], me[2], me[3], c, n, w) or 1e9) < 20
                -- Its place is given on the flight map; the zone's own stands for that here.
                out[#out + 1] = { nodeID = i, name = key, state = at and 0 or knows[key] and 1 or 2, position = vec(-1, -1), slotIndex = i }
            end
        end
        return out
    end }
function GetTaxiMapID() return 1415 end
local function openMap() fire("TAXIMAP_OPENED", 1); runTimers() end

local UC, LIGHT, FLAME, EVERLOOK
for key, m in pairs(byKey) do
    if key:find("^1458:") then UC = m elseif key:find("^1423:") then LIGHT = m elseif key:find("^1428:") then FLAME = m elseif key:find("^1452:") then EVERLOOK = m end
end
assert(UC and LIGHT and FLAME and EVERLOOK, "no such flight masters")

forget()
QCG:StartGuide("complete", "m1423"); runTimers()
is(QCG:FlightsRead(UC.cont), false, "seen before you were there")
local function spotOf(m) return { cont = m.cont, north = m.north, west = m.west, map = m.map, x = m.x, y = m.y } end
local legs = QCG:Route(spotOf(UC), spotOf(LIGHT))
is(#legs, 1, "a trip"); is(legs[1].unread, true, "nothing known of this continent yet"); is(QCG:RideText(legs[1]), "Open the flight map", "its line")

-- The flight map: only what it has counts from then on.
go(UC); knows = { [UC.key] = true, [FLAME.key] = true }; openMap()
is(QCG:FlightsRead(UC.cont), true, "seen"); is(QCG:FlightsRead(EVERLOOK.cont), false, "the other continent")
is(QCG:KnowsFlight(UC.key), true, "where you are")
for i, f in ipairs(QCG.Flights) do
    local key = f[1] .. ":" .. f[4]
    if key == FLAME.key then is(QCG:KnowsFlight(i), true, "by the game's id") end
end
for _, leg in ipairs(QCG:Route(spotOf(UC), spotOf(LIGHT))) do assert(leg.to.key ~= LIGHT.key, "flies to one you don't know") end
legs = QCG:Route(spotOf(UC), spotOf(FLAME))
is(legs[#legs].to.key, FLAME.key, "flies to one you know"); is(legs[#legs].unread, nil, "known")

-- Not known: a step of its own in its zone, done by the game's word that you learned it.
local id = "flight" .. LIGHT.key
local function inRoute(what) for _, x in ipairs(QCG:GuideSteps()) do if x.qid == what then return x end end end
QCG:GuidePlan("m1423", true); runTimers()
local x = inRoute(id)
assert(x, "no step to learn the flight path"); is(x.target.does, "Learn the flight path", "its line")
go(LIGHT); QCG:GuidePlan("m1423", true); runTimers()
local stop
for _ = 1, 30 do -- what else is there first
    stop = QCG:CurrentStop()
    if stop.steps[1].qid == id then break end
    for _, y in ipairs(stop.steps) do if not y.optional and not QCG:StepDone(y) then QCG:SkipQuest(y.qid, "m1423") end end
    QCG:GuidePlan("m1423", true); runTimers(); go(LIGHT)
end
is(stop.steps[1].qid, id, "the step here"); 
do local n = 0; for _, y in ipairs(stop.steps) do if not y.optional then n = n + 1 end end; is(n, 1, "a step is one thing") end
local text = lines()
assert(text:find("\n" .. LIGHT.npc .. "\nLearn the flight path\n", 1, true), "not under the flight master's name: " .. text)
assert(QCG:StepPlaces() and QCG:StepPlaces():find("m1423"), "not on the map")
fire("UI_INFO_MESSAGE", 1, "something else"); runTimers(); is(QCG:ErrandDone(id), false, "another message")
fire("UI_INFO_MESSAGE", 1, ERR_NEWTAXIPATH); runTimers()
is(QCG:ErrandDone(id), true, "learned"); is(inRoute(id), nil, "the step after it"); assert(QCG:CurrentStop().steps[1].qid ~= id, "still on it")
legs = QCG:Route(spotOf(UC), spotOf(LIGHT)); is(legs[1].to.key, LIGHT.key, "flies there now")

-- Known is known: a flight map that doesn't reach it changes nothing. Another character starts with nothing.
knows = {}; go(UC); openMap(); is(QCG:KnowsFlight(LIGHT.key), true, "forgot one")
local guid = UnitGUID
UnitGUID = function(u) return u == "player" and "Player-2" or guid(u) end
is(QCG:KnowsFlight(LIGHT.key), false, "another character"); is(QCG:FlightsRead(UC.cont), false, "another character's flight map")
UnitGUID = guid

-- On a continent you haven't seen the flight map of, the zone's flight master is to be asked for it.
QCG:StartGuide("complete", "m1452"); runTimers()
x = inRoute("flight" .. EVERLOOK.key)
assert(x, "no step to look at the flight map"); is(x.target.does, "Open the flight map", "its line")
go(EVERLOOK); knows = { [EVERLOOK.key] = true }; openMap()
is(inRoute("flight" .. EVERLOOK.key), nil, "looked at")

-- Skipped like any other step, and put back.
forget(); QCG:GuidePlan("m1452", true); runTimers()
QCG:SkipQuest("flight" .. EVERLOOK.key, "m1452"); QCG:GuidePlan("m1452", true); is(inRoute("flight" .. EVERLOOK.key), nil, "skipped")
QCG:UnskipQuest("flight" .. EVERLOOK.key); QCG:GuidePlan("m1452", true); assert(inRoute("flight" .. EVERLOOK.key), "put back")
assert(QCG:ErrandName("flight" .. EVERLOOK.key):find(EVERLOOK.npc, 1, true))

-- Every zone with a flight master of your side has the step, once, and a guide with all known has none.
local with = 0
for key in pairs(QCG:GetGroups()) do
    local map = tonumber(key:match("^m(%d+)$"))
    if map and #QCG:FlightMasters(map) > 0 then
        forget()
        local n = 0
        for _, y in ipairs(QCG:BuildGuide(key, nil, nil, "list")) do if y.errand == "flight" then n = n + 1 end end
        if #QCG:GetGroups()[key].quests > 0 then is(n, #QCG:FlightMasters(map), key .. ": flight masters") end
        KNOW()
        for _, y in ipairs(QCG:BuildGuide(key, nil, nil, "list")) do assert(y.errand ~= "flight", key .. ": one that is known") end
        with = with + 1
    end
end
io.write("flight paths: ", checks, " checks, ", with, " zones\n")
]==]))()
