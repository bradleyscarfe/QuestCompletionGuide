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

    -- Order: a quest after everything it depends on. Among the quests ready to go, stay with the
    -- same quest giver when the level allows, then go by required level, outside quests first.
    local pending, ready, steps = {}, {}, {}
    local count = {}
    for qid, on in pairs(chosen) do
        if on and not closed[qid] then
            local n = 0
            for _, p in ipairs(deps[qid]) do if chosen[p] and not closed[p] then n = n + 1 end end
            count[qid] = n
            pending[qid] = true
        end
    end
    local dependents = {}
    for qid in pairs(pending) do
        for _, p in ipairs(deps[qid]) do
            if pending[p] then
                dependents[p] = dependents[p] or {}
                table.insert(dependents[p], qid)
            end
        end
    end
    for qid in pairs(pending) do if count[qid] == 0 then ready[#ready + 1] = qid end end
    local function level(qid) return self:Get(qid, "level") or self:Get(qid, "req") or 0 end
    local lastGiver, lastLevel = nil, 0
    while #ready > 0 do
        local best, bestI
        for i, qid in ipairs(ready) do
            local better
            if not best then
                better = true
            else
                local sameA = lastGiver and giverKey(qid) == lastGiver and level(qid) <= lastLevel + 2
                local sameB = lastGiver and giverKey(best) == lastGiver and level(best) <= lastLevel + 2
                if sameA ~= sameB then
                    better = sameA
                elseif level(qid) ~= level(best) then
                    better = level(qid) < level(best)
                elseif (not inGroup[qid]) ~= (not inGroup[best]) then
                    better = not inGroup[qid]
                else
                    better = qid < best
                end
            end
            if better then best, bestI = qid, i end
        end
        table.remove(ready, bestI)
        steps[#steps + 1] = { qid = best, why = why[best], outside = not inGroup[best] }
        lastGiver, lastLevel = giverKey(best), math.max(lastLevel, level(best))
        for _, dq in ipairs(dependents[best] or {}) do
            count[dq] = count[dq] - 1
            if count[dq] == 0 then ready[#ready + 1] = dq end
        end
        pending[best] = nil
    end
    -- Anything left is in a prerequisite loop in the data: list it at the end rather than lose it.
    local rest = {}
    for qid in pairs(pending) do rest[#rest + 1] = qid end
    table.sort(rest)
    for _, qid in ipairs(rest) do steps[#steps + 1] = { qid = qid, why = why[qid], outside = not inGroup[qid] } end

    local skipped = {}
    for qid, by in pairs(closed) do skipped[#skipped + 1] = { qid = qid, by = by } end
    table.sort(skipped, function(a, b) return a.qid < b.qid end)
    return steps, skipped
end

-- What to do next for a step: text, and where (map, x, y).
local function nextAction(qid)
    local status = QCG:Status(qid)
    if status == "active" then
        local map, x, y, area, name = QCG:EnderOf(qid)
        local where = area and (QCG:ZoneName(area) .. (x and string.format(" %.0f, %.0f", x, y) or "")) or ""
        return "Finish, turn in to " .. (name or "?"), where, map, x, y, name
    end
    local kind, id, map, x, y, area = QCG:StarterOf(qid)
    local name = kind == "npc" and QCG:NpcName(id) or kind == "obj" and QCG:ObjectName(id) or kind == "item" and QCG:ItemName(id) or "?"
    local where = area and (QCG:ZoneName(area) .. (x and string.format(" %.0f, %.0f", x, y) or "")) or ""
    if kind == "item" then
        local drops = QCG.Items[id] and QCG.Items[id][2]
        if drops and drops[1] then where = "drops from " .. QCG:NpcName(drops[1]) end
        return "Loot " .. name .. " to start it", where
    end
    return "Pick up from " .. name, where, map, x, y, name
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
    local status = QCG:Status(qid)
    local mark = e.skipped and "|cff888888-|r" or (index == 1 and "|cff66ff66>|r" or " ")
    row.left:SetText(string.format("%s |cffaaaaaa%d.|r %s%s|r |cff888888[%s]|r", mark, index, QCG:Color(status),
        QCG:Name(qid), QCG:Get(qid, "level") or "?"))
    if e.skipped then
        row.right:SetText("|cff888888other branch of " .. QCG:Name(e.by) .. "|r")
    else
        local _, where = nextAction(qid)
        row.right:SetText((e.outside and "|cffff9933" or "|cffaaaaaa") .. where .. "|r")
    end
end

local function drawZones() zoneOffset = drawList(zoneRows, zoneView, zoneOffset, zoneSlider, fillZone) end
local function drawSteps() stepOffset = drawList(stepRows, stepView, stepOffset, stepSlider, fillStep) end

local function rebuildSteps()
    wipe(stepView)
    local key = QCG.db.guideZone
    local group = key and QCG:GetGroups()[key]
    if not group then
        header:SetText("Pick a zone or dungeon")
        sub:SetText("")
        return
    end
    local steps, skipped = QCG:BuildGuide(key)
    local outside = 0
    for _, s in ipairs(steps) do
        stepView[#stepView + 1] = s
        if s.outside then outside = outside + 1 end
    end
    if #skipped > 0 then
        stepView[#stepView + 1] = { header = "Can't do both: closed by a quest above" }
        for _, s in ipairs(skipped) do stepView[#stepView + 1] = { qid = s.qid, by = s.by, skipped = true } end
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
        local text, where = nextAction(e.qid)
        GameTooltip:AddLine("Next: " .. text, 0.4, 1, 0.4)
        if where ~= "" then GameTooltip:AddLine(where, 1, 1, 1) end
        if e.why then GameTooltip:AddLine(e.why, 1, 0.6, 0.2) end
        GameTooltip:AddLine(" ")
    end
    QCG:QuestTooltip(GameTooltip, e.qid)
    GameTooltip:Show()
end

local function stepClick(row)
    local e = row.entry
    if not (e and e.qid) then return end
    local _, _, map, x, y, name = nextAction(e.qid)
    if map and QCG:SetWaypoint(map, x, y, name or QCG:Name(e.qid)) then
        print(string.format("|cffffd100QuestCompletionGuide|r waypoint: %s, %s %.1f, %.1f", name or "?", QCG:Name(e.qid), x, y))
    else
        print("|cffffd100QuestCompletionGuide|r no map location for the next step of " .. QCG:Name(e.qid))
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

QCG:OnRefresh(function() QCG:RefreshGuide() end)
