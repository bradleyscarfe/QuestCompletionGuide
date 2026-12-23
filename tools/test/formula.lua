-- Checks the route of every zone and dungeon against the rules it is made by, in a world where the zones lie as
-- they do in the game. No quest and no zone is named: the rules hold for all of them. From the repo's root:
--   for k in 0 1 2 3; do lua5.1 tools/test/formula.lua $k 4 Alliance 60 & done; wait
-- KEY=m1452 one guide, DUMP=1 with its steps; LEVEL_YARDS=40 to compare; THINK=10 with that many rounds of
-- looking for a better route.
local part, parts, side, level = tonumber(arg[1]), tonumber(arg[2]), arg[3], tonumber(arg[4])
local src = io.open("tools/test/run.lua"):read("*a")
local i = src:find("\nlocal function fire%(")
src = src:sub(1, select(2, src:find("runTimers%(%)", i)))
if side == "Horde" then
    src = src:gsub('return "Alliance" end', 'return "Horde" end', 1):gsub('return "Human", "Human", 1', 'return "Orc", "Orc", 2', 1)
end
src = src:gsub("LEVEL = 20", "LEVEL = " .. level, 1)
    :gsub("C_Map%.GetPlayerMapPosition = function", 'C_Map.GetWorldPosFromMapPos = dofile("tools/test/world.lua")(vec)\n%0', 1)
assert(loadstring(src .. [==[
local part, parts, side = ...
local QCG, F = ns, ns.QuestFields
QCG.LEVEL_YARDS = tonumber(os.getenv("LEVEL_YARDS")) or QCG.LEVEL_YARDS
QCG.THINK_ROUNDS = false
local think = os.getenv("THINK") and { rounds = tonumber(os.getenv("THINK")), breathe = function() end }
local start = side == "Horde" and { 1454, 50, 65 } or { 1453, 55, 55 } -- the capital
C_Map.GetBestMapForUnit = function() return start[1] end
C_Map.GetPlayerMapPosition = function() return vec(start[2] / 100, start[3] / 100) end
LOG, READY, FLAGGED, FAILED = {}, {}, {}, {}
QCG:Resync(); fire("QUEST_LOG_UPDATE"); runTimers()
local LIMIT, FAR = C_QuestLog.GetMaxNumQuestsCanAccept(), 20000
local sum, shown = {}, QCG.db.show
local function add(what, n) sum[what] = (sum[what] or 0) + (n or 1) end
local keys = {}
for k in pairs(QCG:GetGroups()) do keys[#keys + 1] = k end
table.sort(keys)

local function check(key)
    local home = key:sub(1, 1) == "m" and tonumber(key:sub(2))
    local t0 = os.clock()
    local steps = QCG:BuildGuide(key, nil, nil, think)
    add("seconds", os.clock() - t0)
    if #steps == 0 then return end
    local function outside(x) return x.spot and x.spot.map and x.spot.map ~= home end
    local function name(x) return key .. ": " .. x.kind .. " " .. x.qid .. " " .. QCG:Name(x.qid) end
    local at, first, last = {}, nil, 0 -- [step] = its place in the route; the first and last in the zone
    for i, x in ipairs(steps) do
        if not x.errand then at[x.kind .. x.qid] = i end
        if home and not outside(x) and x.spot and x.spot.cont then first, last = first or i, i end
    end
    first = first or #steps + 1
    local held, full, here = 0, nil, { cont = select(1, QCG:PlayerWorldPos()), north = select(2, QCG:PlayerWorldPos()), west = select(3, QCG:PlayerWorldPos()) }
    local levels = {}
    -- Whether a quest waits for something done in the zone itself.
    local function waits(qid, seen)
        if seen[qid] then return false end
        seen[qid] = true
        for _, list in ipairs({ QCG:Get(qid, "pre_all") or {}, QCG:Get(qid, "pre_any") or {}, QCG:DoBefore(qid), { QCG:Get(qid, "parent") } }) do
            for _, p in ipairs(list) do
                for _, kind in ipairs({ "accept", "do", "turnin" }) do
                    local i = at[kind .. p]
                    if i and not (outside(steps[i])) then return true end
                end
                if waits(p, seen) then return true end
            end
        end
        return false
    end
    if home then
        for _, qid in ipairs(QCG:GetGroups()[key].quests) do
            if QCG:Status(qid) == "available" and QCG:CategoryShown(qid) and not QCG:OnlyInside(qid) then
                local rival = false
                for _, r in ipairs(QCG:RivalsOf(qid)) do rival = rival or at["turnin" .. r] ~= nil end
                assert(at["accept" .. qid] or rival, key .. ": can be taken, but isn't in the guide: " .. qid .. " " .. QCG:Name(qid))
            end
        end
    end
    local gathered = 0
    for i, x in ipairs(steps) do
        -- Prepare first: the auction house.
        assert(x.errand ~= "auction" or i == 1, name(x) .. " is not the first step")
        -- What your level or the settings leave out isn't in it, except for what would be lost for good.
        if type(x.qid) == "number" then
            local st = QCG:Status(x.qid)
            assert(not QCG.CANT_TAKE[st], name(x) .. ": can't be taken")
            if x.kind == "accept" and not QCG:CategoryShown(x.qid) then
                local lost = x.why and (x.why:find("^Breadcrumb") or x.why:find("^Closed by") or x.why:find("^Only while"))
                assert(lost, name(x) .. ": switched off, but in the guide")
                add("switched off, but lost otherwise")
            end
        end
        if x.kind == "accept" then
            -- No breadcrumb is skipped.
            for _, b in ipairs(QCG:DoBefore(x.qid)) do
                local done = not QCG:CanStillDo(b) or at["turnin" .. b] and at["turnin" .. b] < i
                for _, r in ipairs(QCG:RivalsOf(b)) do done = done or at["accept" .. r] and at["accept" .. r] < i end -- one of a choice
                assert(done, name(x) .. " closes " .. b .. " " .. QCG:Name(b))
            end
            -- Chains in order, and whole.
            for _, p in ipairs(QCG:Get(x.qid, "pre_all") or {}) do
                assert(QCG:Meets(x.qid, p) or at["turnin" .. p] and at["turnin" .. p] < i, name(x) .. " comes before " .. p)
            end
            assert(at["turnin" .. x.qid] and at["turnin" .. x.qid] > i, name(x) .. " is never handed in")
            -- Quests of other zones are gathered first, as far as the log holds them.
            if home and outside(x) then
                add("taken in other zones")
                if i < first then gathered = gathered + 1
                elseif i < last and not waits(x.qid, {}) then add(gathered >= LIMIT / 2 and "gathered later, the log was full" or "GATHERED LATE") end
            end
        end
        -- What nothing in the zone waits for is done last.
        if x.finishElsewhere and held < LIMIT and not full then assert(i > last, name(x) .. " leaves the zone for nothing") end
        full = x.finishElsewhere and (held >= LIMIT or full) or nil
        held = held + (x.kind == "accept" and 1 or x.kind == "turnin" and -1 or 0)
        assert(held <= LIMIT, key .. ": more quests than the log holds")
        -- Lower levels first, and how long it takes.
        local lvl = x.kind ~= "accept" and not x.errand and QCG:Get(x.qid, "level")
        if lvl and i >= first and i <= last then
            for _, l in ipairs(levels) do add(l <= lvl and "right" or "wrong") end
            levels[#levels + 1] = lvl
        end
        if x.spot and x.spot.cont then
            add(i <= first and "yards 1 gathering" or i <= last and "yards 2 in the zone" or "yards 3 after it", QCG:TravelYards(here, x.spot, FAR))
            here = x.spot
        end
        if os.getenv("DUMP") then
            io.write(("%4d %-7s %-6s %-44s %3s %6s %s\n"):format(i, x.kind, tostring(x.qid), QCG:Name(x.qid) .. (x.target and " / " .. x.target.label or ""),
                tostring(x.level or QCG:Get(x.qid, "level") or ""), tostring(x.spot and x.spot.map), x.why or ""))
        end
    end
    -- Quests that take place here, wherever they are given out.
    for _, qid in ipairs(home and QCG:QuestsTakingPlaceOn(home) or {}) do
        local s, _, _, from = nil, nil, nil, select(3, QCG:StarterOf(qid))
        if QCG:Status(qid) == "available" and QCG:CategoryShown(qid) and from and QCG:EnderOf(qid) and not at["accept" .. qid] then
            local closed = false
            for _, r in ipairs(QCG:RivalsOf(qid)) do closed = closed or at["accept" .. r] ~= nil end
            for _, field in ipairs({ "st_npc", "en_npc" }) do
                local met = not QCG:Get(qid, field)
                for _, id in ipairs(QCG:Get(qid, field) or {}) do met = met or QCG:CanMeet(id) end
                closed = closed or not met
            end
            assert(closed, key .. ": takes place here, but isn't in the guide: " .. qid .. " " .. QCG:Name(qid))
        end
    end
    add("guides"); add("steps", #steps)
end

local failed = 0
for n, key in ipairs(keys) do
    if n % parts == part and (not os.getenv("KEY") or os.getenv("KEY") == key) then
        local ok, err = pcall(check, key)
        if not ok then failed = failed + 1; io.write("FAIL ", tostring(err), "\n") end
    end
end
for what, n in pairs(sum) do io.write(("SUM %-36s %.0f\n"):format(what, n)) end
io.write("SUM failed ", failed, "\n")
os.exit(failed == 0 and 0 or 1)
]==]))(part, parts, side)
