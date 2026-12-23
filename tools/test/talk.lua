-- Talks to quest givers and flight masters with a stubbed game, and checks what Automation.lua does and leaves alone.
-- Usage, from the repo's root: lua5.1 tools/test/talk.lua (a few seconds)
LEVEL_NOW = 60
local s = io.open("tools/test/run.lua"):read("*a")
s = s:sub(1, select(2, s:find("runTimers%(%)", (s:find("\nlocal function fire%(")))))
s = s:gsub("LEVEL = 20", "LEVEL = LEVEL_NOW", 1)
assert(loadstring(s .. [[

local QCG = ns
QCG.THINK_ROUNDS = false
if QuestCompletionGuideGuide then QuestCompletionGuideGuide:Hide() end -- until the flights
local F, auto = QCG.QuestFields, QCG.db.auto
local function forget() SlashCmdList.QUESTCOMPLETIONGUIDE("sync"); runTimers() end
local function talk(event, npc)
    DID = {}
    TALKING = npc or 1
    NOW = NOW + 100
    fire(event); runTimers()
    fire("QUEST_FINISHED")
    return table.concat(DID, ", ")
end
local checks = 0
local function is(got, want, what) checks = checks + 1; assert(got == want, what .. ": '" .. tostring(got) .. "', not '" .. tostring(want) .. "'") end
local function status(want, more)
    local found
    for qid, q in pairs(QCG.Quests) do
        if QCG:Status(qid) == want and QCG:CategoryShown(qid) and (not more or more(qid, q)) and (not found or qid < found) then found = qid end
    end
    return assert(found, "no quest that is " .. want)
end
local function plain(qid) return not QCG:ChoicesOf(qid) and #QCG:FinishBefore(qid) == 0 and #QCG:DoBefore(qid) == 0 and not QCG:FetchLeft(qid) end

-- Until the flights every quest is a step of the guide, but for LEFT_OUT.
local realSteps, left_out = QCG.GuideSteps, {}
QCG.db.guideOpen, QCG.db.guideZone = true, "m1429"
function QCG:GuideSteps()
    local out = {}
    for _, qid in ipairs(OFFERED) do if not left_out[qid] then out[#out + 1] = { kind = "accept", qid = qid } end end
    for qid in pairs(READY) do if not left_out[qid] then out[#out + 1] = { kind = "turnin", qid = qid } end end
    return out
end

is(auto.reward, false, "choosing the reward starts off")
for _, k in ipairs({ "accept", "turnin", "gossip", "flight" }) do is(auto[k], true, k .. " starts") end

-- Taking quests
local a = status("available", plain)
OFFERED = { a }
is(talk("GOSSIP_SHOW"), "open " .. a, "a quest on offer")
is(talk("QUEST_GREETING"), "open available 1", "a quest in a greeting")
is(talk("QUEST_DETAIL"), "accept", "its page")
auto.accept = false; is(talk("QUEST_DETAIL"), "", "switched off"); auto.accept = true
SHIFT = true; is(talk("QUEST_DETAIL"), "", "with Shift held"); SHIFT = false
PAGE = { pvp = true }; is(talk("QUEST_DETAIL"), "", "a PvP quest")
PAGE = { shared = true }; is(talk("QUEST_DETAIL"), "", "a shared quest"); PAGE = {}
left_out[a] = true; is(talk("QUEST_DETAIL") .. talk("GOSSIP_SHOW") .. talk("QUEST_GREETING"), "", "not a step of the guide"); left_out[a] = nil
QCG.db.guideOpen = false; is(talk("QUEST_DETAIL"), "", "with the guide closed"); QCG.db.guideOpen = true
local held = status("locked", function(qid) return QCG:HeldBy(qid) end)
OFFERED = { held }; is(talk("QUEST_DETAIL"), "", "a quest that closes another"); forget()
local choice = status("available", function(qid) return QCG:ChoicesOf(qid) end)
OFFERED = { choice }; is(talk("QUEST_DETAIL"), "", "one of a choice")
QCG:PickQuest(choice); is(talk("QUEST_DETAIL"), "accept", "the one picked of a choice"); QCG:UnpickQuest(choice); forget()
local again
for qid in pairs(QCG.Quests) do if QCG:IsRepeatable(qid) and QCG:Status(qid) == "available" then again = qid end end
left_out[again] = true -- of a kind that is off
OFFERED = { again }; is(talk("QUEST_DETAIL"), "", "a repeatable quest"); forget()
OFFERED = { 1 }; is(QCG:Status(1), "unknown", "quest 1"); is(talk("QUEST_DETAIL"), "", "a quest the data doesn't have")
do -- the page of a follow-up comes before the news that opens it
    local q = status("locked", function(qid, q) return q[F.pre_all] and #q[F.pre_all] == 1 and not q[F.pre_any] and QCG:Status(q[F.pre_all][1]) == "available" and plain(qid) end)
    local before = QCG.Quests[q][F.pre_all][1]
    DID, OFFERED, TALKING = {}, { q }, 1
    fire("QUEST_DETAIL"); is(#DID, 0, "a quest that isn't open")
    fire("QUEST_TURNED_IN", before); runTimers()
    is(table.concat(DID, ", "), "accept", "a follow-up"); fire("QUEST_FINISHED")
end

-- Handing in
forget()
OFFERED = { a }; ACTIVE = { a }; LOG = { a }; READY = {}; forget()
OFFERED = {}; is(talk("GOSSIP_SHOW"), "", "not ready")
READY = { [a] = true }; forget()
is(talk("GOSSIP_SHOW"), "open " .. a, "ready"); is(talk("QUEST_GREETING"), "open active 1", "ready, in a greeting")
OFFERED = { a } -- the page's quest
is(talk("QUEST_PROGRESS"), "complete", "its page")
is(talk("QUEST_COMPLETE"), "reward 0", "without a choice")
left_out[a] = true; is(talk("QUEST_PROGRESS") .. talk("QUEST_COMPLETE") .. talk("GOSSIP_SHOW"), "", "ready, but not a step"); left_out[a] = nil
PAGE = { money = 5 }; is(talk("QUEST_PROGRESS") .. talk("QUEST_COMPLETE"), "", "one that costs money"); PAGE = {}
auto.turnin = false; is(talk("QUEST_PROGRESS") .. talk("QUEST_COMPLETE"), "", "switched off"); auto.turnin = true
local keep
for qid, q in pairs(QCG.Quests) do
    local other = QCG:FinishBefore(qid)[1]
    if other and not QCG:IsRepeatable(qid) and (QCG:Status(qid) == "available") then
        LOG, READY = { qid }, { [qid] = true }; forget()
        if QCG:CanStillDo(other) then keep = qid; break end
    end
end
assert(keep, "no quest to keep for another")
OFFERED = { keep }; is(talk("QUEST_PROGRESS"), "", "one another quest is given for")
LOG, READY, OFFERED = { a }, { [a] = true }, { a }; forget()

-- The reward: a level 60 warrior
local function rewards(...) REWARDS = { ... } return talk("QUEST_COMPLETE") end
ITEMS = { [1] = { "INVTYPE_HEAD", 20, 100, 4, 4, { ITEM_MOD_STRENGTH_SHORT = 5 } }, [2] = { "INVTYPE_HEAD", 30, 900, 4, 1, {} }, -- plate, cloth
    [3] = { "INVTYPE_HEAD", 30, 50, 4, 4, { ITEM_MOD_INTELLECT_SHORT = 5 } }, [4] = { "INVTYPE_FINGER", 25, 10, 4, 0, { ITEM_MOD_STAMINA_SHORT = 1 } },
    [5] = { "INVTYPE_2HWEAPON", 25, 10, 2, 1, {} }, [6] = { "", 1, 30, 0, 0, {} }, [7] = { "INVTYPE_WEAPON", 22, 10, 2, 7, {} },
    [8] = { "INVTYPE_SHIELD", 24, 10, 4, 6, {} }, [9] = { "INVTYPE_FINGER", 10, 0, 4, 0, {} }, [10] = { "", 1, 0, 0, 0, {} } }
is(rewards({ 1 }, { 2 }), "", "a choice, switched off"); is(rewards({ 1 }), "reward 1", "a single reward")
auto.reward = true
is(rewards({ 2 }, { 1 }), "reward 2", "an upgrade before what sells for more")
WORN = { [1] = 1 }; is(rewards({ 1 }, { 2 }, { 3 }), "reward 2", "no upgrade: what sells for the most")
is(rewards({ 1 }, { 6, 20 }), "reward 2", "many of one kind add up")
WORN = { [1] = 1, [11] = 4 }; is(rewards({ 2 }, { 4 }), "reward 2", "an empty ring finger")
WORN = { [11] = 4, [12] = 9, [1] = 1 }; is(rewards({ 2 }, { 4 }), "reward 2", "the worse of two rings")
WORN = { [11] = 4, [12] = 4, [1] = 1 }; is(rewards({ 2 }, { 4 }), "reward 1", "no better ring")
WORN = { [16] = 7, [17] = 8, [1] = 1 }; is(rewards({ 2 }, { 5 }), "reward 2", "a better weapon for both hands")
WORN = { [16] = 5, [1] = 1 }; is(rewards({ 2 }, { 8 }), "reward 1", "a shield beside a weapon for both hands")
is(rewards({ 2 }, { 3, 1, false }), "reward 1", "one you can't use")
is(rewards({ 10 }, { 10 }), "", "nothing to tell them apart")
is(rewards({ 1 }, { 77 }), "", "an item the game never finds"); assert(LOOKUPS > 0)
do -- found a moment later
    REWARDS = { { 1 }, { 77 } }; DID = {}; fire("QUEST_COMPLETE"); is(#DID, 0, "still looking it up")
    ITEMS[77] = ITEMS[2]; runTimers(); is(table.concat(DID, ", "), "reward 2", "found after all"); fire("QUEST_FINISHED")
end
do -- the page is closed first
    ITEMS[78] = nil; REWARDS = { { 1 }, { 78 } }; DID = {}; fire("QUEST_COMPLETE"); fire("QUEST_FINISHED"); ITEMS[78] = ITEMS[2]; runTimers()
    is(#DID, 0, "a page that was closed")
end

-- Gossip
OFFERED, ACTIVE, LOG, READY = {}, {}, {}, {}; forget()
local function option(id, flags, icon, status) return { gossipOptionID = id, flags = flags or 0, icon = icon or 1, status = status or 0 } end
OPTIONS = { option(7) }; is(talk("GOSSIP_SHOW"), "say 7", "one thing to say")
NOW = NOW + 1; DID = {}; fire("GOSSIP_SHOW"); runTimers(); is(#DID, 0, "said a moment ago")
fire("GOSSIP_CLOSED", false); fire("GOSSIP_SHOW"); is(#DID, 1, "talking again"); fire("GOSSIP_CLOSED", false)
OPTIONS = { option(7), option(8) }; is(talk("GOSSIP_SHOW"), "", "two things to say")
OPTIONS = { option(7), option(8, 1) }; is(talk("GOSSIP_SHOW"), "say 8", "one of them for a quest")
OPTIONS = { option(7, 1), option(8, 1) }; is(talk("GOSSIP_SHOW"), "", "two for quests")
OPTIONS = { option(7, 0, 1, 1) }; is(talk("GOSSIP_SHOW"), "", "one you can't say")
OPTIONS = { option(7) }; INSIDE = true; is(talk("GOSSIP_SHOW"), "", "in a dungeon"); INSIDE = false
OFFERED = { again }; is(talk("GOSSIP_SHOW"), "", "with a quest left to look at"); OFFERED = {}
auto.gossip = false; is(talk("GOSSIP_SHOW"), "", "switched off"); auto.gossip = true

-- With a real guide
QCG.GuideSteps, OPTIONS = realSteps, {}
QCG:StartGuide("complete", "m1451"); runTimers()
if not QCG.db.guideOpen then QCG:ToggleGuide() end
do
    local inIt = {}
    for _, x in ipairs(QCG:GuideSteps()) do if x.kind == "accept" then inIt[x.qid] = true end end
    local mine = status("available", function(qid) return inIt[qid] and plain(qid) end)
    local other = status("available", function(qid) return not inIt[qid] and plain(qid) end)
    OFFERED = { other, mine }
    is(talk("GOSSIP_SHOW"), "open " .. mine, "the guide's quest beside another")
    OFFERED = { other }; is(talk("QUEST_DETAIL"), "", "a quest of another zone")
    OFFERED = { mine }; is(talk("QUEST_DETAIL"), "accept", "a quest of the guide")
    LOG, READY = { mine, other }, { [mine] = true, [other] = true }; forget()
    ACTIVE, OFFERED = { mine }, { mine }; is(talk("QUEST_PROGRESS"), "complete", "handing in a quest of the guide")
    QCG.SkipInGuide(mine); runTimers(); is(talk("QUEST_PROGRESS"), "", "one that was skipped"); QCG:UnskipQuest(mine)
    LOG, READY, ACTIVE, OFFERED = {}, {}, {}, {}; forget()
end

-- Flights
local from, to = QCG.Flights[1], nil
C_TaxiMap = { GetTaxiNodesForMap = function(m)
    local out = {}
    for i, f in ipairs(QCG.Flights) do
        if f[1] == m then out[#out + 1] = { nodeID = i, name = "FP" .. i, faction = f[5] == "A" and 2 or f[5] == "H" and 1 or 0, position = vec(f[2] / 100, f[3] / 100) } end
    end
    return out
end }
fire("TAXI_NODE_STATUS_CHANGED"); runTimers()
C_Map.GetBestMapForUnit = function() return HERE[1] end
C_Map.GetPlayerMapPosition = function() return vec(HERE[2] / 100, HERE[3] / 100) end
HERE = { 1429, 42, 65 }
QCG:GuidePlan("m1451", true)
local leg
for _ = 1, 4 do -- to the flight master
    leg = QCG:TravelNow()[1]
    if leg.how == "Fly" then HERE = { leg.from.map, leg.from.x, leg.from.y } end
end
leg = QCG:TravelNow()[1]
assert(leg.how == "Fly" and leg.from.id and leg.to.id, "no flight to take")
function GetTaxiMapID() return 1415 end
COST = 10
function TaxiNodeCost() return COST end
local flown = 0
TakeTaxiNode = function(slot) DID[#DID + 1] = "fly " .. slot end
local current = leg.from.id
C_TaxiMap.GetAllTaxiNodes = function()
    return { { nodeID = 9999, state = 1, slotIndex = 1 }, { nodeID = current, state = 0, slotIndex = 2 }, { nodeID = leg.to.id, state = 1, slotIndex = 3 } }
end
is(talk("TAXIMAP_OPENED"), "fly 3", "the guide's flight")
OPTIONS = { option(7), option(8, 0, 132057) }; is(talk("GOSSIP_SHOW"), "say 8", "asking for the ride")
COST = 1e9; is(talk("TAXIMAP_OPENED"), "", "too expensive"); COST = 10
current = 9998; is(talk("TAXIMAP_OPENED"), "", "another flight master"); current = leg.from.id
auto.flight = false; is(talk("TAXIMAP_OPENED") .. talk("GOSSIP_SHOW"), "", "switched off"); auto.flight = true
QCG:ToggleGuide(); is(talk("TAXIMAP_OPENED"), "", "with the guide closed")
io.write("automation: ", checks, " checks\n")
]]))()
