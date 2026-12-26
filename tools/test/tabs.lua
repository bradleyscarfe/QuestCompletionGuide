-- Opens several guides, goes from one to the other and closes them, with a stubbed game.
-- Usage, from the repo's root: lua5.1 tools/test/tabs.lua (a few seconds)
local s = io.open("tools/test/run.lua"):read("*a")
s = s:sub(1, select(2, s:find("runTimers%(%)", (s:find("\nlocal function fire%(")))))
s = s:gsub("LEVEL = 20", "LEVEL = 60", 1)
assert(loadstring(s .. [[

local QCG = ns
QCG.THINK_ROUNDS = false
C_Map.GetBestMapForUnit = function() return 1453 end
C_Map.GetPlayerMapPosition = function() return vec(0.55, 0.55) end
if not (TheQuestOneGuide and TheQuestOneGuide:IsShown()) then QCG:ToggleGuide() end
local db, checks = QCG.db, 0
local function is(got, want, what) checks = checks + 1; assert(got == want, what .. ": '" .. tostring(got) .. "', not '" .. tostring(want) .. "'") end
local function names()
    local out, now = {}, select(2, QCG:OpenGuides())
    for i, tab in ipairs(db.guides) do out[i] = tab.mode:sub(1, 1) .. (tab.key or "-") .. (i == now and "*" or "") end
    return table.concat(out, " ")
end
local function order()
    local out = {}
    for i, x in ipairs(QCG:GuideSteps()) do out[i] = QCG.StepKey(x) end
    return table.concat(out, " ")
end
-- The tabs that show, left to right: in the window, next to each other, and one of them the guide you are on.
local function look()
    QCG:RefreshGuide()
    local tabs, row = QCG.GuideTabs()
    local width, shown, on = 0, 0, nil
    for _, tab in ipairs(tabs) do
        if tab:IsShown() then
            width, shown = width + tab:GetWidth(), shown + 1
            assert(tab:GetWidth() >= math.min(72, tab.label:GetUnboundedStringWidth() + tab.extra), "too narrow")
            assert(tab.selected == tab.close:IsShown(), "the X isn't on the tab you are on")
            if tab.selected then on = tab.index end
        end
    end
    is(on, db.guide, "the tab that is lit")
    assert(width + row.add:GetWidth() + (row.more:IsShown() and row.more:GetWidth() or 0) <= row:GetWidth(), "the tabs don't fit: " .. width)
    is(row.more:IsShown() or false, shown < #db.guides, "the menu with all of them")
    return shown
end

is(names(), "", "nothing open"); look()
-- One from before there were tabs gets one.
db.guideZone = "m1452"; QCG:OpenGuide(); runTimers()
is(names(), "cm1452*", "the guide you had"); is(look(), 1, "tabs")
local first = order()
QCG:StartGuide("complete", "m1423"); runTimers()
is(names(), "cm1452 cm1423*", "a second one"); is(look(), 2, "tabs")
local second = order()
assert(first ~= second and #first > 0 and #second > 0)
QCG:SelectGuide(1); runTimers()
is(names(), "cm1452* cm1423", "back to the first"); is(order(), first, "its route"); look()
QCG:SelectGuide(2); runTimers(); is(order(), second, "the route of the second")
QCG:StartGuide("complete", "m1452"); runTimers(); is(names(), "cm1452* cm1423", "one that is open already")

-- What you skip and how far you are is of one guide.
local x
for _, y in ipairs(QCG:GuideSteps()) do if not x and y.kind == "accept" then x = y end end
QCG.SkipInGuide(x.qid); runTimers()
is(#QCG:SkippedIn("m1452") > 0, true, "skipped here"); QCG:SelectGuide(2); is(#QCG:SkippedIn("m1423"), 0, "skipped there")
QCG:SelectGuide(1); runTimers()
for _, y in ipairs(QCG:GuideSteps()) do assert(y.qid ~= x.qid, "what was skipped is back") end
QCG:UnskipQuest(x.qid); QCG:Invalidate(); runTimers()

-- The guides that choose where to go themselves, one of each, keep their leg.
QCG:StartGuide("dungeon"); runTimers()
local dungeon = db.guideZone
is(names(), "cm1452 cm1423 d" .. dungeon .. "*", "a dungeon guide"); look()
QCG:SelectGuide(2); runTimers(); is(QCG:GuideMode(), "complete", "the kind of guide")
QCG:SelectGuide(3); runTimers(); is(QCG:GuideMode(), "dungeon", "the kind of guide"); is(db.guideZone, dungeon, "its dungeon")
QCG:StartGuide("dungeon"); runTimers(); is(#db.guides, 3, "one dungeon guide")
LEVEL = 25; fire("PLAYER_LEVEL_UP", 25)
QCG:StartGuide("level"); QCG:SelectGuide(1); runTimers() -- while it is still looking for a zone
is(QCG:GuideMode() .. db.guideZone, "completem1452", "a search that was left"); is(#db.guides, 4, "guides")
QCG:SelectGuide(4); runTimers(); assert((db.guideZone or ""):find("^l"), "the levelling guide found no zone"); look()
LEVEL = 60; fire("PLAYER_LEVEL_UP", 60); runTimers()

-- Many: as many as fit, the one you are on always among them.
local many = {}
for key in pairs(QCG:GetGroups()) do if key:find("^m") and key ~= "m1452" and key ~= "m1423" then many[#many + 1] = key end end
table.sort(many)
for i = 1, 9 do QCG:StartGuide("complete", many[i]); runTimers(); look() end
is(#db.guides, 13, "guides")
for i = 1, 13 do QCG:SelectGuide(i); look() end
do -- the X, and the click of a tab
    local tabs = QCG.GuideTabs()
    QCG:SelectGuide(5)
    local other = tabs[4]; other.scripts.OnClick(other, "LeftButton"); is(db.guide, 4, "a click")
    other.close.scripts.OnClick(other.close, "LeftButton"); is(#db.guides, 12, "closed"); is(db.guide, 4, "the next in its place"); look()
    QCG:SelectGuide(5); tabs[4].scripts.OnClick(tabs[4], "MiddleButton"); is(#db.guides, 11, "a middle click"); is(db.guide, 4, "still on the same"); look()
end
QCG:SelectGuide(#db.guides); local last = #db.guides; QCG:CloseGuide(last); is(db.guide, last - 1, "the last one closed: the one before it")
while #db.guides > 0 do QCG:CloseGuide(1); runTimers(); look() end
is(db.guide or db.guideZone or db.guideMode, nil, "nothing left"); is(#QCG:GuideSteps(), 0, "steps"); is(QCG:CurrentStop(), nil, "a step")
assert(TheQuestOneGuide:IsShown(), "the window closed with the last guide")
QCG:StartGuide("complete", "m1423"); runTimers(); is(names(), "cm1423*", "a new one")

-- What is in your log for another zone's guide and is handed in beside the step you are on: in the zone of the guide it
-- is a step too, on a trip elsewhere it isn't.
local prepare, seen = QCG.AuctionStep, { home = 0, trip = 0 }
QCG.AuctionStep = nil
for i = 1, #many do
    if seen.trip == 4 then break end
    local key = many[i]
    QCG:StartGuide("complete", key); runTimers()
    local stop, inPlan = QCG:CurrentStop(), {}
    for _, y in ipairs(QCG:GuideSteps()) do inPlan[y.qid] = true end
    local at = stop and stop.steps[1].spot
    local other
    for qid in pairs(at and at.map and QCG.Quests or {}) do
        if not inPlan[qid] and QCG:Status(qid) == "available" and #QCG:RivalsOf(qid) == 0 and (not other or qid < other) then
            local map, px, py = QCG:EnderOf(qid)
            if map == at.map and math.abs(px - at.x) < 0.2 and math.abs(py - at.y) < 0.2 then other = qid end
        end
    end
    if other then
        QCG:CloseGuide(QCG.db.guide) -- the step you are on is kept otherwise
        LOG, READY = { other }, { [other] = true }
        QCG:Resync(); fire("QUEST_LOG_UPDATE"); runTimers()
        QCG:StartGuide("complete", key); runTimers()
        local home, found = "m" .. at.map == key, false
        for _, list in ipairs({ QCG:CurrentStop().steps, QCG:CurrentStop().after or {} }) do
            for _, y in ipairs(list) do found = found or y.qid == other end
        end
        if not home then is(found, false, key .. ": a hand-in of another guide, " .. QCG:Name(other)) end
        seen[home and "home" or "trip"] = seen[home and "home" or "trip"] + 1
        LOG, READY = {}, {}
        QCG:Resync(); fire("QUEST_LOG_UPDATE"); runTimers()
    end
    QCG:CloseGuide(QCG.db.guide)
end
QCG.AuctionStep = prepare
assert(seen.trip > 0, "no trip to try it on")
io.write("hand-ins of other guides beside a step: ", seen.trip, " on trips, ", seen.home, " in the zone\n")
io.write("guides open: ", checks, " checks\n")
]]))()
