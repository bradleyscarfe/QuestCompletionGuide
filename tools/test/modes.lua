-- Plays one character through the levelling guide, or the dungeon guide, in a world where the zones lie as they do
-- in the game, and checks the rules of each. Run from the repo's root:
--   lua5.1 tools/test/modes.lua <level|dungeon> <Alliance|Horde> [PACE="worth=0.5": other numbers to reckon with; OPTIONS="auction=on rares=on": other than its own; LIST=1: every leg; STEPS=1: every step]
local mode, side = arg[1], arg[2]
local src = io.open("tools/test/run.lua"):read("*a")
local i = src:find("\nlocal function fire%(")
src = src:sub(1, select(2, src:find("runTimers%(%)", i)))
if side == "Horde" then
    src = src:gsub('return "Alliance" end', 'return "Horde" end', 1):gsub('return "Human", "Human", 1', 'return "Orc", "Orc", 2', 1)
end
src = src:gsub("LEVEL = 20", "LEVEL = 1", 1):gsub("DONE = %b{}", "DONE = {}", 1)
    :gsub("C_Map%.GetPlayerMapPosition = function", 'C_Map.GetWorldPosFromMapPos = dofile("tools/test/world.lua")(vec)\n%0', 1)
assert(loadstring(src .. [==[
local mode, side = ...
local QCG, F, FLAG = ns, ns.QuestFields, ns.FLAG
LOG, READY, FLAGGED, FAILED = {}, {}, {}, {}
QCG.THINK_ROUNDS = false
for k, v in (os.getenv("PACE") or ""):gmatch("(%w+)=([%d.]+)") do QCG.PACE[k] = tonumber(v) end -- to compare
if QuestCompletionGuideGuide then QuestCompletionGuideGuide:Hide() end -- only the planning is of interest
local here = side == "Horde" and { 1411, 43, 68 } or { 1429, 48, 43 }
C_Map.GetBestMapForUnit = function() return here[1] end
C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
C_QuestLog.GetAllCompletedQuestIDs = function()
    local done = {}
    for qid in pairs(FLAGGED) do done[#done + 1] = qid end
    return done
end
-- What each level takes in Classic.
local NEED = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400,
    21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600,
    76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900, 160400,
    167100, 173900, 180800, 187900, 195000, 202300, 209800 }
local failed = 0
io.stdout:setvbuf("line")
local function check(ok, ...) if not ok then failed = failed + 1; io.write("FAIL ", table.concat({ ... }, " "), "\n") end end
local function spotHere() local c, n, w = QCG:PlayerWorldPos(); return { cont = c, north = n, west = w } end
local been, errands = {}, 0
local errandDone = QCG.ErrandDone
function QCG:ErrandDone(id) return id ~= "auction" and been[id] or errandDone(self, id) end
local xp, seconds, legs, steps, quests = 0, 0, 0, 0, 0
local function toLevel(n) LEVEL = n; fire("PLAYER_LEVEL_UP", n); QCG:Resync(); runTimers() end
local function act(x)
    local from = spotHere()
    if x.spot and x.spot.cont then
        seconds = seconds + QCG:TravelYards(from, x.spot, 0) / QCG.PACE.speed
        here = { x.spot.map, x.spot.x, x.spot.y }
    end
    steps = steps + 1
    if x.errand then
        been[x.qid], seconds = true, seconds + QCG:StepEffort(x)
        if x.errand == "auction" then fire("AUCTION_HOUSE_CLOSED") else errands = errands + 1; QCG:Invalidate() end
        runTimers()
        return
    end
    local s, e = QCG:StepEffort(x)
    seconds, xp = seconds + s, xp + e
    if os.getenv("STEPS") then io.write(("    %-7s %d %s [%d]\n"):format(x.kind, x.qid, QCG:Name(x.qid), QCG:Get(x.qid, "level") or 0)) end
    if x.kind == "accept" then
        check(QCG:Status(x.qid) == "available", "taken when it isn't open:", x.qid, QCG:Name(x.qid), QCG:Status(x.qid))
        if mode == "level" then
            check(QCG:Option("elite") or not QCG:GroupKind(x.qid), "for a group:", x.qid, QCG:Name(x.qid))
            check((QCG:Get(x.qid, "level") or 0) <= LEVEL + QCG.PACE.above, "too hard:", x.qid, QCG:Name(x.qid))
        end
        LOG[#LOG + 1] = x.qid
        check(#LOG <= C_QuestLog.GetMaxNumQuestsCanAccept(), "the quest log is full")
    elseif x.fetch then BAGS[x.target.item] = x.target.count
    elseif x.kind == "do" then
        x.done = true
        local left = false
        for _, y in ipairs(QCG:GuideSteps()) do left = left or y.kind == "do" and y.qid == x.qid and not y.done end
        if not left then READY[x.qid] = true else SOME = SOME or {}; SOME[x] = true end
    else
        for n, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, n); break end end
        FLAGGED[x.qid] = true
        quests = quests + 1
        fire("QUEST_TURNED_IN", x.qid)
    end
    fire("QUEST_LOG_UPDATE"); runTimers()
    if mode == "level" then
        local up = LEVEL
        while up < 60 and xp >= NEED[up] do xp, up = xp - NEED[up], up + 1 end
        if up > LEVEL then
            if up % 5 == 0 then io.write(("level %d after %.1f hours, %d quests\n"):format(up, seconds / 3600, quests)) end
            toLevel(up)
        end
    end
end
local done = QCG.StepDone
function QCG:StepDone(x) return x.done or SOME and SOME[x] or done(self, x) end

toLevel(1)
for k, v in (os.getenv("OPTIONS") or ""):gmatch("(%w+)=(%w+)") do QCG.db.options[mode][k] = v == "on" end
QCG:StartGuide(mode); runTimers()
local last, at, idle, seen = nil, 0, 0, {}
while steps < 20000 do
    QCG:CheckLeg(); runTimers()
    local key = QCG.db.guideZone
    if key ~= last then
        if last and os.getenv("LIST") then io.write(("  level %2d  %-7s %3d quests, %.1f hours\n"):format(LEVEL, last, quests - at, seconds / 3600)) end
        if key then legs, seen[key] = legs + 1, (seen[key] or 0) + 1 end
        last, at = key, quests
    end
    local x = QCG:GuideSteps()[1]
    if x then act(x); idle = 0
    elseif not key then
        if mode == "level" then io.write("no more legs at level ", LEVEL, ": ", tostring(QCG:LegState()), "\n"); break end
        if LEVEL >= 60 then break end
        toLevel(LEVEL + 1)
    else
        idle = idle + 1
        if idle > 3 then check(false, "a leg without steps:", key); break end
    end
end
if mode == "dungeon" then
    for _, d in ipairs(QCG:DungeonList()) do
        io.write(("  %-8s level %2d: %2d of %2d quests%s\n"):format(d.area, d.level, d.done, d.quests, d.chosen and "" or " (not ticked)"))
        check(not d.chosen or d.done == d.quests, d.quests - d.done, "quests left undone in", d.area)
    end
end
local most = 0
for _, n in pairs(seen) do most = math.max(most, n) end
io.write(("%s %s: level %d, %d legs (one of them %d times), %d steps, %d of them rares and places, %d quests, %.0f hours, %d failed\n"):format(mode, side, LEVEL, legs, most, steps, errands, quests, seconds / 3600, failed))
os.exit(failed == 0 and 0 or 1)
]==]))(mode, side)
