--[[ What the addon does for you at quest givers and flight masters, each its own switch in the options window
(QCG.db.auto): take and hand in the quests of the guide, choose the reward, go through what people have to say, and
fly where the guide goes. Holding Shift while you talk to someone leaves it to you.
Nothing is taken or handed in that could cost you another quest: those stay open for you to look at. ]]--
local _, QCG = ...
local band = bit.band

local AVAILABLE = 0 -- Enum.GossipOptionStatus.Available
local QUEST_LABEL = 1 -- Enum.GossipOptionRecFlags.QuestLabelPrepend: the game marks the option as one for a quest
local TAXI_ICON = 132057 -- Interface/GossipFrame/TaxiGossipIcon

QCG.AUTOMATION = {
    { key = "accept", label = "Accept quests", tip = "Takes the quests that are steps of the guide you have open, now or later on. Not one of several to choose from, until you pick it." },
    { key = "turnin", label = "Turn in quests", tip = "Hands in what is ready and a step of the guide you have open, now or later on. Not a repeatable quest, one that costs money, or one that has to stay in your log for another quest." },
    { key = "reward", label = "Choose the reward", tip = "While turning in quests: the biggest upgrade for you by item level, or if there is none, what sells for the most. "
        .. "It can't be undone. A line in the chat says what was taken." },
    { key = "gossip", label = "Go through gossip", tip = "Picks what to say when there is only one thing to say, or only one for a quest. Not in dungeons, where it can start a fight." },
    { key = "flight", label = "Take flights", tip = "At a flight master, flies to where the guide goes next." },
}

local function on(key) return QCG.db and QCG.db.auto[key] end

---------------------------------------------------------------------- which quests
-- Whether the guide that is open has taking a quest ("accept") or handing it in ("turnin") among the steps it still
-- has. Only those are done for you, so what you skipped or switched off is left alone too.
local function isStep(kind, qid)
    if not (QCG.db.guideOpen and QCG.db.guideZone) then return false end
    for _, x in ipairs(QCG:GuideSteps()) do
        if x.kind == kind and x.qid == qid then return true end
    end
    return false
end

local function mayTake(qid)
    return QCG:Status(qid) == "available" and isStep("accept", qid)
        and (QCG:IsPicked(qid) or not QCG:ChoicesOf(qid))
        and QCG:LogCount() < (C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept() or math.huge)
end

local function mayHandIn(qid)
    if QCG:IsRepeatable(qid) or not isStep("turnin", qid) then return false end
    for _, other in ipairs(QCG:FinishBefore(qid)) do -- only given while you have this one
        if QCG:CanStillDo(other) then return false end
    end
    return true
end

---------------------------------------------------------------------- the reward
local CLOTH, LEATHER, MAIL, PLATE = 1, 2, 3, 4
local ARMOR, HEAVY_AT = { -- what each class wears, before level 40 and from then on; the rest wear cloth
    WARRIOR = { MAIL, PLATE }, PALADIN = { MAIL, PLATE }, HUNTER = { LEATHER, MAIL }, SHAMAN = { LEATHER, MAIL },
    ROGUE = { LEATHER, LEATHER }, DRUID = { LEATHER, LEATHER },
}, 40
local MELEE, CASTER, BOTH = { STRENGTH = true, AGILITY = true, ATTACK_POWER = true },
    { INTELLECT = true, SPIRIT = true, SPELL_POWER = true },
    { STRENGTH = true, AGILITY = true, ATTACK_POWER = true, INTELLECT = true, SPIRIT = true, SPELL_POWER = true }
local STATS = { WARRIOR = MELEE, ROGUE = MELEE, HUNTER = MELEE, MAGE = CASTER, PRIEST = CASTER, WARLOCK = CASTER }
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local MAIN_HAND, OFF_HAND = 16, 17
local ARMOR_CLASS = 4 -- Enum.ItemClass.Armor

-- Whether an item is made for your class: the armour it wears, and stats it has a use for.
local function suits(link, equipLoc, classID, subclassID)
    local _, class = UnitClass("player")
    if classID == ARMOR_CLASS and equipLoc ~= "INVTYPE_CLOAK" and subclassID >= CLOTH and subclassID <= PLATE then
        local wears = ARMOR[class] and ARMOR[class][UnitLevel("player") >= HEAVY_AT and 2 or 1] or CLOTH
        if subclassID ~= wears then return false end
    end
    local wants, any = STATS[class] or BOTH, false
    local stats = C_Item.GetItemStats(link) or {}
    for stat in pairs(BOTH) do
        if (stats["ITEM_MOD_" .. stat .. "_SHORT"] or 0) > 0 then
            if wants[stat] then return true end
            any = true
        end
    end
    return not any
end

-- The item level of what you wear in a slot, 0 when it is empty, and where it goes; nil while the game doesn't know.
local function worn(slot)
    local link = GetInventoryItemLink("player", slot)
    if not link then return not GetInventoryItemID("player", slot) and 0 or nil end
    return C_Item.GetDetailedItemLevelInfo(link), (select(4, C_Item.GetItemInfoInstant(link)))
end

-- How many item levels better an item is than what you wear in its place, 0 when it isn't; nil while the game doesn't know.
local function gain(link)
    local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(link)
    local slots, level = SLOTS[equipLoc], C_Item.GetDetailedItemLevelInfo(link)
    if not slots or not suits(link, equipLoc, classID, subclassID) then return 0 end
    local old
    if slots[1] == MAIN_HAND or slots[1] == OFF_HAND then
        local main, mainLoc = worn(MAIN_HAND)
        local off, offLoc = worn(OFF_HAND)
        if not (main and off) then return end
        if equipLoc == "INVTYPE_2HWEAPON" then old = math.max(main, off) -- it takes both hands
        elseif slots[1] == OFF_HAND then
            if mainLoc == "INVTYPE_2HWEAPON" then return 0 end
            old = off
        else old = equipLoc == "INVTYPE_WEAPON" and offLoc == "INVTYPE_WEAPON" and math.min(main, off) or main end
    else
        for _, slot in ipairs(slots) do
            local has = worn(slot)
            if not has then return end
            old = math.min(old or has, has)
        end
    end
    return level and math.max(0, level - old)
end

-- Which of the rewards to take and why; nothing when it is up to you; "wait" while the game is still looking an item up.
function QCG:BestReward()
    local best, bestGain, bestPrice, byPrice, waiting = nil, 0, 0, nil, false
    for i = 1, GetNumQuestChoices() do
        local _, _, count, _, usable, id = GetQuestItemInfo("choice", i)
        local link = GetQuestItemLink("choice", i)
        if not id or id == 0 then return end -- not an item
        local price = select(11, C_Item.GetItemInfo(id))
        local better = price and link and (usable and gain(link) or not usable and 0)
        if better then
            price = price * math.max(1, count or 1)
            if better > bestGain or better > 0 and better == bestGain and price > best.price then best, bestGain = { index = i, price = price }, better end
            if price > bestPrice then byPrice, bestPrice = i, price end
        else
            C_Item.RequestLoadItemDataByID(id)
            waiting = true
        end
    end
    if waiting then return "wait" end
    if best then return best.index, "an upgrade for you" end
    if byPrice then return byPrice, "it sells for the most" end
end

---------------------------------------------------------------------- flights
-- The flight the guide has you take from here, or nil.
local function flightNow()
    if not (on("flight") and QCG.db.guideOpen and QCG.db.guideZone and QCG.TravelNow) then return end
    local legs, flying = QCG:TravelNow()
    local leg = legs[1]
    if not flying and leg and leg.how == "Fly" and not leg.unread and leg.from.id and leg.to.id then return leg end
end

-- Whether the guide has you at a flight master: to fly, to learn the flight path or to see which ones you know.
local function flightMapWanted()
    if not (on("flight") and QCG.db.guideOpen and QCG.db.guideZone and QCG.TravelNow) then return end
    local legs, flying = QCG:TravelNow()
    if flying then return end
    if legs[1] then return legs[1].how == "Fly" end
    local step = QCG:CurrentStep()
    return step and step.errand == "flight"
end

local function fly()
    if QCG.ReadFlights and QCG:ReadFlights() then QCG:ForgetRoutes(); QCG:Invalidate() end -- what you know decides where to
    local leg, map = flightNow(), GetTaxiMapID and GetTaxiMapID()
    if not (leg and map) then return end
    local state, here, there = Enum and Enum.FlightPathState or { Current = 0, Reachable = 1 }, false, nil
    for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(map) or {}) do
        if node.nodeID == leg.from.id and node.state == state.Current then here = true end
        if node.nodeID == leg.to.id and node.state == state.Reachable then there = node.slotIndex end
    end
    if not (here and there) or TaxiNodeCost(there) > GetMoney() then return end
    if IsMounted() then Dismount() end
    TakeTaxiNode(there)
    return true
end

---------------------------------------------------------------------- talking
-- When each option was last picked while talking to this person: some lead back to where you were, and round again.
-- One that opens a shop doesn't say that you are done talking, so it is only kept for a moment.
local said, ROUND = {}, 10

local function say(option)
    said[option.gossipOptionID] = GetTime()
    C_GossipInfo.SelectOption(option.gossipOptionID)
    return true
end

local function gossip()
    if UnitIsDeadOrGhost("player") then return end
    local options = C_GossipInfo.GetOptions() or {}
    local function open(option)
        local id = option.gossipOptionID
        return id and option.status == AVAILABLE and GetTime() - (said[id] or -ROUND) >= ROUND
    end
    if flightMapWanted() then
        for _, option in ipairs(options) do
            if option.icon == TAXI_ICON and open(option) then return say(option) end
        end
    end
    if not on("gossip") or IsInInstance() or #C_GossipInfo.GetAvailableQuests() > 0 then return end
    for _, quest in ipairs(C_GossipInfo.GetActiveQuests()) do
        if quest.isComplete then return end -- for you to hand in
    end
    if #options == 1 then return open(options[1]) and say(options[1]) end
    local one
    for _, option in ipairs(options) do
        if band(option.flags or 0, QUEST_LABEL) ~= 0 then
            if one then return end
            one = option
        end
    end
    return one and open(one) and say(one)
end

local talk = {}

function talk.GOSSIP_SHOW()
    if on("turnin") then
        for _, quest in ipairs(C_GossipInfo.GetActiveQuests()) do
            if quest.isComplete and mayHandIn(quest.questID) then C_GossipInfo.SelectActiveQuest(quest.questID); return true end
        end
    end
    if on("accept") then
        for _, quest in ipairs(C_GossipInfo.GetAvailableQuests()) do
            if mayTake(quest.questID) then C_GossipInfo.SelectAvailableQuest(quest.questID); return true end
        end
    end
    return gossip()
end

function talk.QUEST_GREETING()
    if on("turnin") then
        for i = 1, GetNumActiveQuests() do
            if select(2, GetActiveTitle(i)) and mayHandIn(GetActiveQuestID(i)) then SelectActiveQuest(i); return true end
        end
    end
    if on("accept") then
        for i = 1, GetNumAvailableQuests() do
            local qid = select(5, GetAvailableQuestInfo(i))
            if qid and mayTake(qid) then SelectAvailableQuest(i); return true end
        end
    end
end

function talk.QUEST_DETAIL()
    -- One that another player shares, or that flags you for PvP, is for you to say yes to.
    if not on("accept") or UnitIsPlayer("questnpc") or QuestFlagsPVP() or not mayTake(GetQuestID()) then return end
    if QuestGetAutoAccept() then AcknowledgeAutoAcceptQuest() else AcceptQuest() end
    return true
end

local function handingIn()
    return on("turnin") and (GetQuestMoneyToGet() or 0) == 0 and mayHandIn(GetQuestID())
end

function talk.QUEST_PROGRESS()
    if handingIn() and IsQuestCompletable() then CompleteQuest(); return true end
end

function talk.QUEST_COMPLETE()
    if not handingIn() then return end
    local choices = GetNumQuestChoices()
    if choices <= 1 then GetQuestReward(choices); return true end
    if not on("reward") then return end
    local index, why = QCG:BestReward()
    if type(index) ~= "number" then return end
    print("|cffffd100QuestCompletionGuide|r took " .. GetQuestItemLink("choice", index) .. " for " .. QCG:Name(GetQuestID()) .. ": " .. why .. ".")
    GetQuestReward(index)
    return true
end

function talk.TAXIMAP_OPENED() return fly() end

-- The game's news can come a moment after the page it is about (a follow-up quest that opens, an item it has to look
-- up), so a page nothing was done on is looked at again while it stays open.
local AGAIN, TIMES = 0.4, 5
local page = 0
local function look(event, times)
    if IsShiftKeyDown() then return end
    if talk[event]() or times == 0 then return end
    local this = page
    C_Timer.After(AGAIN, function()
        if page == this then look(event, times - 1) end
    end)
end

local watch = CreateFrame("Frame")
for _, event in ipairs({ "GOSSIP_SHOW", "GOSSIP_CLOSED", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED",
    "TAXIMAP_OPENED", "TAXIMAP_CLOSED" }) do pcall(watch.RegisterEvent, watch, event) end
watch:SetScript("OnEvent", function(_, event, goesOn)
    page = page + 1
    if event == "GOSSIP_CLOSED" and not goesOn then wipe(said) end
    if talk[event] and QCG.db then look(event, TIMES) end
end)
