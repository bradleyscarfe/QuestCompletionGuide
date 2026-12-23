-- Plays one character through the whole game with the guide, level by level, and counts what can't be
-- done any more at the end, and why. Run from the repo's root:
--   lua5.1 tools/test/whole.lua <Alliance|Horde> <race id> <class id> [seed: the order of the zones]
local side, race, class, seed = arg[1], tonumber(arg[2]), tonumber(arg[3]), tonumber(arg[4] or 1)
local src = io.open("tools/test/run.lua"):read("*a")
local i = src:find("\nlocal function fire%(")
src = src:sub(1, select(2, src:find("runTimers%(%)", i)))
src = src:gsub('return "Alliance" end', 'return "' .. side .. '" end', 1)
    :gsub('"Human", "Human", 1', '"Race", "Race", ' .. race, 1)
    :gsub('"Warrior", "WARRIOR", 1', '"Class", "CLASS", ' .. class, 1)
    :gsub("DONE = %b{}", "DONE = {}", 1)
assert(loadstring(src .. [==[
local side, race, class, seed = ...
local QCG, F, FLAG = ns, ns.QuestFields, ns.FLAG
LOG, READY, FLAGGED, FAILED = {}, {}, {}, {}
QCG.THINK_ROUNDS = false
local NOT = { repeatable = true, seasonal = true }
QCG.db.options.complete.rares, QCG.db.options.complete.places = false, false
for key in pairs(QCG.db.show) do QCG.db.show[key] = not NOT[key] end
if QuestCompletionGuideGuide then QuestCompletionGuideGuide:Hide() end -- only the planning is of interest
math.randomseed(seed)
local keys = {}
for k in pairs(QCG:GetGroups()) do keys[#keys + 1] = k end
table.sort(keys)
local here = { 1429, 42, 65 }
C_Map.GetBestMapForUnit = function() return here[1] end
C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end

-- What the game says is done, read again at every level.
C_QuestLog.GetAllCompletedQuestIDs = function()
    local done = {}
    for qid in pairs(FLAGGED) do done[#done + 1] = qid end
    return done
end

local lost = {} -- [quest] = the step that closed it
local shuts = {} -- from the data: { [quest] = the ones it may close }
for qid, q in pairs(QCG.Quests) do
    for _, field in ipairs({ "excl", "lock_by", "bc_for", "parent", "after" }) do
        local list = q[F[field]] or {}
        for _, id in ipairs(type(list) == "table" and list or { list }) do shuts[id] = shuts[id] or {}; shuts[id][qid] = true end
    end
end
local function act(x)
    if x.spot and x.spot.x then here = { x.spot.map, x.spot.x, x.spot.y } end
    if x.errand == "auction" then fire("AUCTION_HOUSE_CLOSED"); runTimers(); return end
    local could = {}
    local rival = {}
    for _, id in ipairs(QCG:RivalsOf(x.qid)) do rival[id] = true end
    for id in pairs(shuts[x.qid] or {}) do could[id] = not rival[id] and QCG:CanStillDo(id) and QCG:Status(id) end
    if x.kind == "accept" then
        if FLAGGED[x.qid] and not QCG:HasFlag(x.qid, FLAG.REPEATABLE) then error("done already: " .. x.qid) end
        LOG[#LOG + 1] = x.qid
    elseif x.fetch then BAGS[x.target.item] = x.target.count
    elseif x.kind == "do" then READY[x.qid] = true
    else
        for n, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, n); break end end
        FLAGGED[x.qid] = true
        fire("QUEST_TURNED_IN", x.qid)
    end
    fire("QUEST_LOG_UPDATE"); runTimers()
    for id, was in pairs(could) do if was and QCG:Status(id) == "missed" then lost[id] = x.kind .. " " .. x.qid .. ", was " .. was end end
end
local steps = 0
for round = 1, 7 do
    local level = math.min(60, round * 10)
    LEVEL = level
    -- Last, with everyone's reputation and all Legacy Points.
    if round == 7 then
        POINTS = 100
        C_Reputation.GetFactionDataByID = function(id) return { name = "Faction" .. id, currentStanding = 42999 } end
        fire("UPDATE_FACTION")
    end
    fire("PLAYER_LEVEL_UP", level); QCG:Resync(); runTimers()
    for n = #keys, 2, -1 do local m = math.random(n); keys[n], keys[m] = keys[m], keys[n] end
    for _ = 1, 2 do
        local did = 0
        for _, key in ipairs(keys) do
            QCG.db.guideZone = key
            QCG:GuidePlan(key, true)
            for _ = 1, 900 do
                local stop, x = QCG:CurrentStop(), nil
                for _, y in ipairs(stop and stop.steps or {}) do if not y.optional and not QCG:StepDone(y) then x = y; break end end
                if not x then break end
                act(x); did = did + 1
            end
        end
        steps = steps + did
        io.stderr:write(("level %d: %d steps, %.0f s\n"):format(level, did, os.clock()))
        if did == 0 then break end
    end
end

-- Every quest this character could have had, and what became of it.
local count, list, total = {}, {}, 0
local function note(why, qid) count[why] = (count[why] or 0) + 1; list[why] = list[why] or {}; table.insert(list[why], qid) end
for qid, q in pairs(QCG.Quests) do
    local s, reason = QCG:Status(qid)
    if s ~= "other" and s ~= "unavailable" and not QCG:HasFlag(qid, FLAG.REPEATABLE) then
        total = total + 1
        if s == "missed" then
            local by, same
            for _, id in ipairs(QCG:RivalsOf(qid)) do if QCG:IsCompleted(id) then by = id; same = same or QCG:Name(id) == QCG:Name(qid) end end
            local branch -- something it needs went with a choice
            for _, f in ipairs({ "pre_all", "pre_any" }) do
                for _, id in ipairs(q[F[f]] or {}) do branch = branch or QCG:Status(id) == "missed" end
            end
            note(lost[qid] and not branch and "LOST" or same and "another version done" or by and "either/or" or "closed, further along a branch", qid)
        elseif s == "locked" then note(QCG:HeldBy(qid) and "held" or "needs one that can't be done", qid)
        else note(s, qid) end
    end
end
io.write(side, " race ", race, " class ", class, " seed ", seed, ": ", total, " quests, ", steps, " steps\n")
local whys = {}
for why in pairs(count) do whys[#whys + 1] = why end
table.sort(whys, function(a, b) return count[a] > count[b] end)
for _, why in ipairs(whys) do
    io.write(("  %5d %s\n"):format(count[why], why))
    if os.getenv("LIST") and why ~= "done" then
        table.sort(list[why])
        for _, qid in ipairs(list[why]) do io.write("        ", qid, " ", QCG:Name(qid), "  (", tostring(select(2, QCG:Status(qid))), ")", lost[qid] and "  by " .. lost[qid] or "", "\n") end
    end
end
]==]))(side, race, class, seed)
