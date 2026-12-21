--[[ The completion guide. Pick a zone or dungeon on the left; the right side lists, in order,
every quest there you have not done, plus the quests that must come first wherever they are:
prerequisites earlier in a chain and breadcrumbs that lead in from other zones. ]]--
local _, QCG = ...
local F = QCG.QuestFields

local WIDTH, HEIGHT = 720, 540
local ZONE_ROWS, STEP_ROWS, ROW_HEIGHT = 30, 30, 16

local SKIP = { done = true, other = true, unavailable = true, unknown = true, missed = true,
    lowlevel = true, noskill = true, offseason = true }

---------------------------------------------------------------------- building a guide
local function giverKey(qid)
    local kind, id = QCG:StarterOf(qid)
    return kind and (kind .. (id or 0)) or ""
end

-- Turn-in NPC or object location: uiMapID, x, y, area, name.
function QCG:EnderOf(qid)
    local q = QCG.Quests[qid]
    if not q then return end
    for _, id in ipairs(q[F.en_npc] or {}) do
        local map, x, y, area = self:SpawnOf("npc", id)
        if map or area then return map, x, y, area, self:NpcName(id) end
    end
    for _, id in ipairs(q[F.en_obj] or {}) do
        local map, x, y, area = self:SpawnOf("obj", id)
        if map or area then return map, x, y, area, self:ObjectName(id) end
    end
    local npc = q[F.en_npc] and q[F.en_npc][1]
    if npc then return nil, nil, nil, nil, self:NpcName(npc) end
end

-- Returns the ordered steps for a zone group: { qid, why, outside } each, and the quests left out
-- because another quest closes them (other branches of a choice).
function QCG:BuildGuide(key)
    local group = self:GetGroups()[key]
    if not group then return {}, {} end
    local inGroup = {}
    for _, qid in ipairs(group.quests) do inGroup[qid] = true end

    local chosen, why, deps = {}, {}, {}
    local function want(qid, reason)
        if chosen[qid] ~= nil then return chosen[qid] end
        if SKIP[(self:Status(qid))] then chosen[qid] = false; return false end
        chosen[qid] = true
        why[qid] = reason
        local q = self.Quests[qid]
        local d = {}
        deps[qid] = d
        local name = self:Name(qid)
        -- A quest whose prerequisite can't be done yet can't be done either: leave it out.
        local function drop() chosen[qid] = false; deps[qid] = nil; return false end
        for _, p in ipairs(q[F.pre_all] or {}) do
            if want(p, "Needed for " .. name) then d[#d + 1] = p
            elseif not self:IsCompleted(p) then return drop() end
        end
        local any = q[F.pre_any]
        if any and #any > 0 then
            local met = false
            for _, p in ipairs(any) do if self:IsCompleted(p) then met = true; break end end
            if not met then
                -- One of them is enough: prefer one in this zone, else the first that can be done.
                local pick
                for _, p in ipairs(any) do if inGroup[p] and not SKIP[(self:Status(p))] then pick = p; break end end
                if not pick then for _, p in ipairs(any) do if not SKIP[(self:Status(p))] then pick = p; break end end end
                if pick and want(pick, "Needed for " .. name) then d[#d + 1] = pick else return drop() end
            end
        end
        -- Every breadcrumb into a quest has to be done before that quest is taken, or it is lost.
        for _, b in ipairs(q[F.bcs] or {}) do
            if want(b, "Breadcrumb to " .. name) then d[#d + 1] = b end
        end
        return true
    end

    local targets = {}
    for _, qid in ipairs(group.quests) do
        if self:CategoryShown(qid) then targets[#targets + 1] = qid end
    end
    table.sort(targets, function(a, b)
        local la, lb = self:Get(a, "level") or 0, self:Get(b, "level") or 0
        if la ~= lb then return la < lb end
        return a < b
    end)
    for _, qid in ipairs(targets) do want(qid, nil) end

    -- Two quests that close each other cannot both be done: keep the first, list the other.
    local closed = {}
    for _, qid in ipairs(targets) do
        if chosen[qid] and not closed[qid] then
            for _, other in ipairs(self.Quests[qid][F.excl] or {}) do
                if chosen[other] and not closed[other] then closed[other] = qid end
            end
        end
    end

    local plan = {}
    for qid, on in pairs(chosen) do
        if on and not closed[qid] then plan[#plan + 1] = qid end
    end
    local steps = self:OrderActions(plan, deps, why, inGroup)

    local skipped = {}
    for qid, by in pairs(closed) do skipped[#skipped + 1] = { qid = qid, by = by } end
    table.sort(skipped, function(a, b) return a.qid < b.qid end)
    return steps, skipped
end

---------------------------------------------------------------------- places
-- A spot: { map, x, y, cont, north, west, label }.
local function spot(map, x, y, label)
    if not (map and x and y) then return label and { label = label } or nil end
    local cont, north, west = QCG:WorldPos(map, x, y)
    return { map = map, x = x, y = y, cont = cont, north = north, west = west, label = label }
end

local function distance(a, b)
    if not (a and b and a.cont and b.cont) then return nil end
    return QCG:Yards(a.cont, a.north, a.west, b.cont, b.north, b.west)
end

-- The spawn of an NPC or object nearest to a spot (or its first spawn).
local function nearestSpawn(kind, id, near)
    local rec = (kind == "npc" and QCG.Npcs or QCG.Objects)[id]
    local spawns = rec and rec[kind == "npc" and 3 or 2]
    if not spawns then return end
    local best, bestD
    for area, points in pairs(spawns) do
        local map = QCG.AreaToMap[area]
        if map then
            for i = 1, #points - 1, 2 do
                local s = spot(map, points[i], points[i + 1])
                local d = near and distance(near, s) or 0
                if not best or (d and (not bestD or d < bestD)) then best, bestD = s, d end
                if not near then return best end
            end
        end
    end
    return best
end

local function pickUpSpot(qid)
    local kind, id, map, x, y = QCG:StarterOf(qid)
    if kind == "item" then
        local item = QCG.Items[id]
        local npc = item and item[2] and item[2][1]
        local s = npc and nearestSpawn("npc", npc)
        local label = "Loot " .. QCG:ItemName(id) .. (npc and (" from " .. QCG:NpcName(npc)) or "")
        if s then s.label = label; return s end
        return { label = label }
    end
    local name = kind == "npc" and QCG:NpcName(id) or kind == "obj" and QCG:ObjectName(id) or "?"
    return spot(map, x, y, name) or { label = name }
end

-- Where the objectives are: the nearest spawn of the first thing to kill, loot or use.
local function objectiveSpot(qid, near)
    local q = QCG.Quests[qid]
    local kill, items, objs = q[F.obj_kill], q[F.obj_item], q[F.obj_obj]
    local tries = {}
    for i = 1, #(kill or {}), 2 do tries[#tries + 1] = { "npc", kill[i], "Kill " .. QCG:NpcName(kill[i]) } end
    for i = 1, #(items or {}), 2 do
        local item = QCG.Items[items[i]]
        local label = "Get " .. QCG:ItemName(items[i])
        for _, n in ipairs(item and item[2] or {}) do tries[#tries + 1] = { "npc", n, label .. " from " .. QCG:NpcName(n) } end
        for _, o in ipairs(item and item[3] or {}) do tries[#tries + 1] = { "obj", o, label .. " from " .. QCG:ObjectName(o) } end
    end
    for i = 1, #(objs or {}), 2 do tries[#tries + 1] = { "obj", objs[i], "Use " .. QCG:ObjectName(objs[i]) } end
    if #tries == 0 then
        -- No kill, loot or use objective: an exploration quest still has something to do first,
        -- though the data has no place for it; a delivery or talk quest goes straight to turn-in.
        local text = q[F.obj_text] and q[F.obj_text][1] or ""
        local lower = text:lower()
        if lower:find("explore") or lower:find("scout") or lower:find("search") or lower:find("find ") then
            return { label = "Explore", text = text }
        end
        return nil
    end
    local best, bestD
    for i, t in ipairs(tries) do
        if i > 8 then break end
        local s = nearestSpawn(t[1], t[2], near)
        if s then
            local d = distance(near, s)
            if not best or (d and (not bestD or d < bestD)) then best, bestD = s, d; best.label = t[3] end
        end
    end
    return best or { label = tries[1][3] }
end

local function turnInSpot(qid)
    local map, x, y, _, name = QCG:EnderOf(qid)
    return spot(map, x, y, name or "?") or { label = name or "?" }
end

---------------------------------------------------------------------- ordering
local LOG_LIMIT = 20
local FAR = 20000 -- yards: another continent, or no known place

-- Orders pick up, objective and turn-in steps for a set of quests. Greedy nearest step from where
-- you stand: a step is ready once its quest's prerequisites and breadcrumbs are turned in; pick-ups
-- cost more the further the quest is above your level, and stop while the log is full.
function QCG:OrderActions(plan, deps, why, inGroup)
    local actions, byQuest = {}, {}
    for _, qid in ipairs(plan) do
        local a = { kind = "accept", qid = qid, spot = pickUpSpot(qid) }
        local o = { kind = "do", qid = qid }
        local t = { kind = "turnin", qid = qid, spot = turnInSpot(qid) }
        o.spot = objectiveSpot(qid, a.spot)
        local status = self:Status(qid)
        a.done = status == "active"
        o.done = self:IsLogComplete(qid) or not o.spot
        byQuest[qid] = { a, o, t }
        for _, x in ipairs({ a, o, t }) do
            x.why, x.outside = why[qid], not inGroup[qid]
            actions[#actions + 1] = x
        end
    end
    local function turnedIn(p) return self:IsCompleted(p) or (byQuest[p] and byQuest[p][3].done) or not byQuest[p] end

    local here = {}
    here.cont, here.north, here.west = self:PlayerWorldPos()
    if not here.cont then here = nil end
    local level = UnitLevel("player") or 1
    local active = self:LogCount()
    local steps = {}
    local left = 0
    for _, x in ipairs(actions) do if not x.done then left = left + 1 end end
    while left > 0 do
        local best, bestCost
        for _, x in ipairs(actions) do
            if not x.done then
                local q = byQuest[x.qid]
                local ready
                if x.kind == "accept" then
                    ready = active < LOG_LIMIT
                    for _, p in ipairs(deps[x.qid] or {}) do
                        if not turnedIn(p) then ready = false; break end
                    end
                elseif x.kind == "do" then
                    ready = q[1].done
                else
                    ready = q[1].done and q[2].done
                end
                if ready then
                    local cost
                    if x.spot and x.spot.cont then
                        cost = here and distance(here, x.spot) or 0
                        if not cost then cost = FAR end
                    elseif x.kind == "do" then
                        cost = 1500 -- somewhere we can't place: after the nearby steps
                    else
                        cost = FAR
                    end
                    if x.kind == "accept" then
                        local ql = self:Get(x.qid, "level") or level
                        cost = cost + math.max(0, ql - level) * 500 + ql * 30
                    elseif x.kind == "turnin" then
                        cost = cost - 50 -- hand in while passing by
                    end
                    if not bestCost or cost < bestCost then best, bestCost = x, cost end
                end
            end
        end
        if not best then break end
        best.done = true
        left = left - 1
        steps[#steps + 1] = best
        if best.spot and best.spot.cont then here = best.spot end
        if best.kind == "accept" then active = active + 1 elseif best.kind == "turnin" then active = active - 1 end
    end
    -- Anything left waits on something outside this guide (or a loop in the data): keep it, at the end.
    for _, x in ipairs(actions) do
        if not x.done then steps[#steps + 1] = x end
    end
    for _, x in ipairs(actions) do x.done = nil end
    return steps
end

-- Whether a guide step is already done, from the character's state now.
function QCG:StepDone(x)
    local status = self:Status(x.qid)
    if status == "done" or status == "missed" then return true end
    if x.kind == "accept" then return status == "active" end
    if x.kind == "do" then return self:IsLogComplete(x.qid) end
    return false
end

local KIND_TEXT = { accept = "Pick up", ["do"] = "Do", turnin = "Turn in" }
local KIND_COLOR = { accept = "|cffffd100", ["do"] = "|cffffffff", turnin = "|cff66ff66" }

-- What to do for a step: text, where, and the spot.
local function nextAction(x)
    local s = x.spot
    local where = ""
    if s and s.map then local info = C_Map.GetMapInfo(s.map); where = (info and info.name or "") .. string.format(" %.0f, %.0f", s.x, s.y) end
    local verb = x.kind == "accept" and "Pick up from " or x.kind == "turnin" and "Turn in to " or ""
    return verb .. (s and s.label or "?"), where, s
end


---------------------------------------------------------------------- window
local frame, zoneRows, stepRows, zoneSlider, stepSlider, header, sub
local zoneView, stepView = {}, {}
local zoneOffset, stepOffset = 0, 0
QCG.guideSteps = stepView -- for tools/test/run.lua

local function remaining(group)
    local left, total = 0, 0
    for _, qid in ipairs(group.quests) do
        local s = QCG:Status(qid)
        if not (s == "other" or s == "unavailable" or s == "unknown" or QCG.CANT_TAKE[s]) and QCG:CategoryShown(qid) then
            total = total + 1
            if s ~= "done" and s ~= "missed" then left = left + 1 end
        end
    end
    return left, total
end

local function buildZoneView()
    wipe(zoneView)
    local bySection = {}
    for _, g in pairs(QCG:GetGroups()) do
        local left, total = remaining(g)
        if total > 0 and g.section ~= "Classes" and g.section ~= "Professions" and g.section ~= "Seasonal and other" then
            bySection[g.section] = bySection[g.section] or {}
            table.insert(bySection[g.section], { key = g.key, name = g.name, left = left, total = total })
        end
    end
    for _, section in ipairs(QCG.SECTIONS) do
        local list = bySection[section]
        if list then
            table.sort(list, function(a, b) return a.name < b.name end)
            zoneView[#zoneView + 1] = { header = section }
            for _, z in ipairs(list) do zoneView[#zoneView + 1] = z end
        end
    end
end

local function drawList(rows, view, offset, slider, fill)
    local maxOffset = math.max(0, #view - #rows)
    if offset > maxOffset then offset = maxOffset end
    slider:SetMinMaxValues(0, maxOffset)
    slider:SetValue(offset)
    if maxOffset == 0 then slider:Hide() else slider:Show() end
    for i, row in ipairs(rows) do
        local entry = view[offset + i]
        if entry then fill(row, entry, offset + i); row:Show() else row:Hide() end
    end
    return offset
end

local function fillZone(row, e)
    row.entry = e
    if e.header then
        row.left:SetText("|cffffd100" .. e.header .. "|r")
        row.right:SetText("")
    else
        local sel = QCG.db.guideZone == e.key
        row.left:SetText((sel and "|cff66bbff> " or "  |cffffffff") .. e.name .. "|r")
        row.right:SetText(e.left == 0 and "|cff40c040done|r" or ("|cffaaaaaa" .. e.left .. "|r"))
    end
end

local function fillStep(row, e, index)
    row.entry = e
    if e.header then
        row.left:SetText("|cffffd100" .. e.header .. "|r")
        row.right:SetText("")
        return
    end
    local qid = e.qid
    if e.skipped then
        row.left:SetText("|cff888888- " .. QCG:Name(qid) .. "|r")
        row.right:SetText("|cff888888other branch of " .. QCG:Name(e.by) .. "|r")
        return
    end
    local mark = index == 1 and "|cff66ff66>|r" or " "
    local text = KIND_TEXT[e.kind]
    if e.kind == "do" and e.spot and e.spot.label then text = e.spot.label end
    row.left:SetText(string.format("%s |cffaaaaaa%d.|r %s%s:|r %s |cff888888[%s]|r", mark, index, KIND_COLOR[e.kind],
        text, QCG:Name(qid), QCG:Get(qid, "level") or "?"))
    local _, where = nextAction(e)
    row.right:SetText((e.outside and "|cffff9933" or "|cffaaaaaa") .. where .. "|r")
end

local function drawZones() zoneOffset = drawList(zoneRows, zoneView, zoneOffset, zoneSlider, fillZone) end
local function drawSteps() stepOffset = drawList(stepRows, stepView, stepOffset, stepSlider, fillStep) end

-- The order is worked out once per zone and kept while you play it: it is worked out again when you
-- pick the zone, press Re-plan, level up, or change the filters. Steps you have done drop off.
local planCache = { key = nil, sig = nil, steps = nil, skipped = nil }

local function planSignature()
    local parts = { UnitLevel("player") or 0 }
    for _, cat in ipairs(QCG.CATEGORIES) do parts[#parts + 1] = QCG.db.show[cat.key] and 1 or 0 end
    return table.concat(parts, ",")
end

function QCG:GuidePlan(key, force)
    if not key or not self:GetGroups()[key] then return nil end
    local sig = planSignature()
    if force or planCache.key ~= key or planCache.sig ~= sig then
        planCache.key, planCache.sig = key, sig
        planCache.steps, planCache.skipped = self:BuildGuide(key)
    end
    return planCache.steps, planCache.skipped
end

-- The guide's steps still to do, in order.
function QCG:GuideSteps()
    local steps = self:GuidePlan(self.db.guideZone)
    local out = {}
    for _, x in ipairs(steps or {}) do
        if not self:StepDone(x) then out[#out + 1] = x end
    end
    return out
end

local function rebuildSteps()
    wipe(stepView)
    local key = QCG.db.guideZone
    local group = key and QCG:GetGroups()[key]
    if not group then
        header:SetText("Pick a zone or dungeon")
        sub:SetText("")
        return
    end
    local _, skipped = QCG:GuidePlan(key)
    local steps = QCG:GuideSteps()
    local outside = 0
    for _, x in ipairs(steps) do
        stepView[#stepView + 1] = x
        if x.outside and x.kind == "accept" then outside = outside + 1 end
    end
    if skipped and #skipped > 0 then
        stepView[#stepView + 1] = { header = "Can't do both: closed by a quest above" }
        for _, x in ipairs(skipped) do stepView[#stepView + 1] = { qid = x.qid, by = x.by, skipped = true } end
    end
    local left, total = remaining(group)
    header:SetText(group.name)
    if #steps == 0 then
        sub:SetText(string.format("All %d quests done here (with your filters)", total))
    else
        sub:SetText(string.format("%d steps: %d of %d quests here left, %d from other zones first. Orange = outside this zone.",
            #steps, left, total, outside))
    end
end

-- Points the arrow at the guide's next step, unless you picked somewhere else or hid it for this step.
local lastStepKey
function QCG:UpdateGuideTarget()
    if not (self.db and self.db.guideZone and self.db.arrow) then return end
    local steps = self:GuideSteps()
    local x = steps[1]
    while x and not (x.spot and x.spot.map) do
        table.remove(steps, 1); x = steps[1]
    end
    local key = x and (x.kind .. x.qid)
    if key == lastStepKey then return end
    lastStepKey = key
    if not x then
        if (self:GetTarget() or {}).source == "guide" then self:ClearTarget() end
        return
    end
    if self.hiddenStep == key then return end
    local text = nextAction(x)
    self:SetTarget(x.spot.map, x.spot.x, x.spot.y, text, KIND_TEXT[x.kind] .. ": " .. self:Name(x.qid), "guide")
    self:GetTarget().step = key
end

function QCG:RefreshGuide()
    if not (frame and frame:IsShown()) then return end
    buildZoneView()
    rebuildSteps()
    drawZones()
    drawSteps()
end

local function makeSlider(parent, top, bottom, x, onChange)
    local s = CreateFrame("Slider", nil, parent)
    s:SetPoint("TOPLEFT", x, top)
    s:SetPoint("BOTTOMLEFT", x, bottom)
    s:SetWidth(16)
    s:SetOrientation("VERTICAL")
    s:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    s:SetValueStep(1)
    s:SetObeyStepOnDrag(true)
    s:SetScript("OnValueChanged", function(_, v) onChange(math.floor(v + 0.5)) end)
    return s
end

local function makeRows(parent, n, x, y, width)
    local rows = {}
    for i = 1, n do
        local row = CreateFrame("Button", nil, parent)
        row:SetSize(width, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", x, y - (i - 1) * ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.left:SetPoint("LEFT", 2, 0)
        row.left:SetJustifyH("LEFT")
        row.left:SetWordWrap(false)
        row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.right:SetPoint("RIGHT", -2, 0)
        row.right:SetJustifyH("RIGHT")
        row.right:SetWordWrap(false)
        rows[i] = row
    end
    return rows
end

local function stepEnter(row)
    local e = row.entry
    if not (e and e.qid) then return end
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
    if not e.skipped then
        local text, where = nextAction(e)
        GameTooltip:AddLine(KIND_TEXT[e.kind] .. ": " .. text, 0.4, 1, 0.4)
        if where ~= "" then GameTooltip:AddLine(where, 1, 1, 1) end
        if e.why then GameTooltip:AddLine(e.why, 1, 0.6, 0.2) end
        GameTooltip:AddLine(" ")
    end
    QCG:QuestTooltip(GameTooltip, e.qid)
    GameTooltip:Show()
end

local function stepClick(row)
    local e = row.entry
    if not (e and e.qid and not e.skipped) then return end
    local text, _, sp = nextAction(e)
    if not (sp and sp.map and QCG:SetTarget(sp.map, sp.x, sp.y, text, KIND_TEXT[e.kind] .. ": " .. QCG:Name(e.qid), "manual")) then
        print("|cffffd100QuestCompletionGuide|r no map location for this step of " .. QCG:Name(e.qid))
    end
end

local function createFrame()
    frame = CreateFrame("Frame", "QuestCompletionGuideGuide", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", 0, 20)
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "QuestCompletionGuideGuide")

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Quest Completion Guide: guide")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    -- Left: zones and dungeons.
    local zonesPane = CreateFrame("Frame", nil, frame)
    zonesPane:SetPoint("TOPLEFT", 12, -34)
    zonesPane:SetPoint("BOTTOMLEFT", 12, 12)
    zonesPane:SetWidth(210)
    zoneRows = makeRows(zonesPane, ZONE_ROWS, 0, -8, 190)
    for _, row in ipairs(zoneRows) do
        row:SetScript("OnClick", function(self)
            local e = self.entry
            if e and e.key then
                QCG.db.guideZone = e.key
                QCG:GuidePlan(e.key, true)
                stepOffset = 0
                QCG:RefreshGuide()
            end
        end)
    end
    zoneSlider = makeSlider(zonesPane, -8, 4, 192, function(v) if v ~= zoneOffset then zoneOffset = v; drawZones() end end)
    zonesPane:EnableMouseWheel(true)
    zonesPane:SetScript("OnMouseWheel", function(_, d) zoneOffset = math.max(0, zoneOffset - d * 3); drawZones() end)

    -- Right: the steps.
    local stepsPane = CreateFrame("Frame", nil, frame)
    stepsPane:SetPoint("TOPLEFT", 232, -34)
    stepsPane:SetPoint("BOTTOMRIGHT", -12, 12)
    header = stepsPane:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", 4, -4)
    local replan = CreateFrame("Button", nil, stepsPane, "UIPanelButtonTemplate")
    replan:SetSize(80, 20)
    replan:SetPoint("TOPRIGHT", -24, -2)
    replan:SetText("Re-plan")
    replan:SetScript("OnClick", function()
        QCG:GuidePlan(QCG.db.guideZone, true)
        lastStepKey = nil
        QCG:RefreshGuide()
        QCG:UpdateGuideTarget()
    end)
    sub = stepsPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 4, -26)
    sub:SetWidth(WIDTH - 260)
    sub:SetJustifyH("LEFT")
    stepRows = makeRows(stepsPane, STEP_ROWS - 3, 0, -46, WIDTH - 270)
    for _, row in ipairs(stepRows) do
        row.left:SetPoint("RIGHT", -170, 0)
        row.right:SetWidth(166)
        row:SetScript("OnEnter", stepEnter)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnClick", stepClick)
    end
    stepSlider = makeSlider(stepsPane, -46, 4, WIDTH - 266, function(v) if v ~= stepOffset then stepOffset = v; drawSteps() end end)
    stepsPane:EnableMouseWheel(true)
    stepsPane:SetScript("OnMouseWheel", function(_, d) stepOffset = math.max(0, stepOffset - d * 3); drawSteps() end)

    frame:SetScript("OnShow", function()
        if not QCG.db.guideZone then QCG.db.guideZone = QCG:CurrentZoneKey() end
        QCG:RefreshGuide()
    end)
    frame:Hide()
end

function QCG:ToggleGuide()
    if not frame then createFrame() end
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

QCG:OnRefresh(function()
    QCG:RefreshGuide()
    QCG:UpdateGuideTarget()
end)
