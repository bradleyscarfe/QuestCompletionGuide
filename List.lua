--[[ The quest list window: one zone (or every zone) at a time, with each quest's status for this
character. Hover a row for the full details; click it to put a waypoint on its quest giver. ]]--
local _, QCG = ...

local ROW_HEIGHT, ROWS = 16, 26
local WIDTH, HEIGHT = 460, 96 + ROW_HEIGHT * ROWS + 12

local STATUS_ORDER = { active = 1, available = 2, locked = 3, lowlevel = 4, noskill = 5, needs = 6, offseason = 7, missed = 8, done = 9 }
local CLASS_SORTS = { [-61] = 1, [-81] = 1, [-82] = 1, [-141] = 1, [-161] = 1, [-162] = 1, [-261] = 1, [-262] = 1, [-263] = 1 }
local PROF_SORTS = { [-24] = 1, [-101] = 1, [-121] = 1, [-181] = 1, [-182] = 1, [-201] = 1, [-264] = 1, [-304] = 1, [-324] = 1 }
local KALIMDOR, EASTERN_KINGDOMS = 1414, 1415

local frame, rows, slider, searchBox, zoneButton, progressText
local view = {}          -- the rows on show: { header = text } or { qid = id }
QCG.listView = view      -- for tools/test/run.lua
local offset = 0
local groups             -- zone key -> { name, section, quests = {ids} }

---------------------------------------------------------------------- zone groups
local function keyName(key)
    local kind, id = key:sub(1, 1), tonumber(key:sub(2))
    if kind == "m" then
        local info = C_Map.GetMapInfo(id)
        return info and info.name or ("Map " .. id)
    end
    return QCG:ZoneName(id)
end

local function keySection(key)
    local kind, id = key:sub(1, 1), tonumber(key:sub(2))
    if kind == "m" then
        local info = C_Map.GetMapInfo(id)
        local parent = info and info.parentMapID
        if parent == KALIMDOR then return "Kalimdor" end
        if parent == EASTERN_KINGDOMS then return "Eastern Kingdoms" end
        return "Other zones"
    end
    if id > 0 then return "Dungeons and raids" end
    if CLASS_SORTS[id] then return "Classes" end
    if PROF_SORTS[id] then return "Professions" end
    return "Seasonal and other"
end
local SECTIONS = { "Eastern Kingdoms", "Kalimdor", "Dungeons and raids", "Classes", "Professions", "Seasonal and other", "Other zones" }

local function buildGroups()
    groups = {}
    for qid in pairs(QCG.Quests) do
        local key = QCG:ZoneKey(qid)
        local g = groups[key]
        if not g then
            g = { key = key, name = keyName(key), section = keySection(key), quests = {} }
            groups[key] = g
        end
        g.quests[#g.quests + 1] = qid
    end
end

-- The list's group for where the player stands: the map they are on, or the nearest parent that has quests.
local function currentKey()
    local map = C_Map.GetBestMapForUnit("player")
    while map and map > 0 do
        if groups["m" .. map] then return "m" .. map end
        local info = C_Map.GetMapInfo(map)
        map = info and info.parentMapID
    end
end

-- Shared with the guide window.
QCG.SECTIONS = SECTIONS
function QCG:GetGroups()
    if not groups then buildGroups() end
    return groups
end
function QCG:CurrentZoneKey()
    if not groups then buildGroups() end
    return currentKey()
end

---------------------------------------------------------------------- building the view
local function visible(qid, search)
    local status = QCG:Status(qid)
    if status == "other" or status == "unavailable" or status == "unknown" then return false, status end
    if not QCG:CategoryShown(qid) then return false, status end
    local db = QCG.db
    local shown = not ((status == "done" and not db.listDone) or (status == "locked" and not db.listLocked)
        or (status == "missed" and not db.listMissed) or (QCG.CANT_TAKE[status] and not db.listCantTake))
    if shown and search then
        shown = QCG:Name(qid):lower():find(search, 1, true) ~= nil
    end
    return shown, status
end

local function sortQuests(list)
    table.sort(list, function(a, b)
        local sa, sb = STATUS_ORDER[QCG:Status(a)] or 9, STATUS_ORDER[QCG:Status(b)] or 9
        if sa ~= sb then return sa < sb end
        local la, lb = QCG:Get(a, "level") or 0, QCG:Get(b, "level") or 0
        if la ~= lb then return la < lb end
        return QCG:Name(a) < QCG:Name(b)
    end)
end

-- Adds a group's shown quests to the view; returns how many of its doable quests are done, and of how many.
local function addGroup(g, search, withHeader)
    local shown, done, total = {}, 0, 0
    for _, qid in ipairs(g.quests) do
        local ok, status = visible(qid, search)
        if status ~= "other" and status ~= "unavailable" and status ~= "unknown" and not QCG.CANT_TAKE[status]
            and QCG:CategoryShown(qid) then
            total = total + 1
            if status == "done" then done = done + 1 end
        end
        if ok then shown[#shown + 1] = qid end
    end
    if #shown > 0 then
        sortQuests(shown)
        if withHeader then view[#view + 1] = { header = g.name .. string.format("  |cff888888%d / %d|r", done, total) } end
        for _, qid in ipairs(shown) do view[#view + 1] = { qid = qid } end
    end
    return done, total
end

local function rebuild()
    if not groups then buildGroups() end
    wipe(view)
    local db = QCG.db
    local text = searchBox and searchBox:GetText() or ""
    local search = text ~= "" and text:lower() or nil
    local key = db.listZone
    local label
    if key == "all" then
        local list = {}
        for _, g in pairs(groups) do list[#list + 1] = g end
        table.sort(list, function(a, b) return a.name < b.name end)
        local done, total = 0, 0
        for _, g in ipairs(list) do
            local d, t = addGroup(g, search, true)
            done, total = done + d, total + t
        end
        label = "All zones"
        progressText:SetText(string.format("%d / %d done", done, total))
    else
        if not key or key == "auto" then key = currentKey() end
        local g = key and groups[key]
        if g then
            local done, total = addGroup(g, search, false)
            label = g.name
            progressText:SetText(string.format("%d / %d done", done, total))
        else
            label = "No quests here"
            progressText:SetText("")
        end
        if db.listZone == "auto" or not db.listZone then label = label .. " (here)" end
    end
    zoneButton:SetText(label)
end

---------------------------------------------------------------------- drawing
local function draw()
    local maxOffset = math.max(0, #view - ROWS)
    if offset > maxOffset then offset = maxOffset end
    slider:SetMinMaxValues(0, maxOffset)
    slider:SetValue(offset)
    if maxOffset == 0 then slider:Hide() else slider:Show() end
    for i = 1, ROWS do
        local row, entry = rows[i], view[offset + i]
        if not entry then
            row:Hide()
        elseif entry.header then
            row.qid = nil
            row.level:SetText("")
            row.name:SetText("|cffffd100" .. entry.header .. "|r")
            row.tag:SetText("")
            row:Show()
        else
            local qid = entry.qid
            local status = QCG:Status(qid)
            row.qid = qid
            row.level:SetText("|cffaaaaaa" .. (QCG:Get(qid, "level") or "") .. "|r")
            row.name:SetText("  " .. QCG:Color(status) .. QCG:Name(qid) .. "|r")
            local tag = ""
            if QCG:HasFlag(qid, QCG.FLAG.BREADCRUMB) then tag = "Breadcrumb" end
            if QCG:HasFlag(qid, QCG.FLAG.DUNGEON) then tag = "Dungeon"
            elseif QCG:HasFlag(qid, QCG.FLAG.RAID) then tag = "Raid" end
            if status == "locked" or status == "missed" then tag = select(2, QCG:Status(qid)) or tag end
            row.tag:SetText("|cff888888" .. tag .. "|r")
            row:Show()
        end
    end
end

function QCG:RefreshList()
    if not (frame and frame:IsShown()) then return end
    rebuild()
    draw()
end

---------------------------------------------------------------------- menus
local menu
local function initMenu(_, level, menuList)
    local db = QCG.db
    local info
    if menuList == "zones" or (not menuList and menu.kind == "zones") then
        if level == 1 then
            info = UIDropDownMenu_CreateInfo()
            info.text, info.notCheckable = "Where I am", true
            info.func = function() db.listZone = "auto"; offset = 0; QCG:RefreshList(); CloseDropDownMenus() end
            UIDropDownMenu_AddButton(info, level)
            info = UIDropDownMenu_CreateInfo()
            info.text, info.notCheckable = "All zones", true
            info.func = function() db.listZone = "all"; offset = 0; QCG:RefreshList(); CloseDropDownMenus() end
            UIDropDownMenu_AddButton(info, level)
            for _, section in ipairs(SECTIONS) do
                info = UIDropDownMenu_CreateInfo()
                info.text, info.notCheckable, info.hasArrow, info.menuList = section, true, true, section
                UIDropDownMenu_AddButton(info, level)
            end
        end
        return
    end
    if menuList and menuList ~= "filters" then
        local list = {}
        for _, g in pairs(groups) do if g.section == menuList then list[#list + 1] = g end end
        table.sort(list, function(a, b) return a.name < b.name end)
        for _, g in ipairs(list) do
            info = UIDropDownMenu_CreateInfo()
            info.text, info.notCheckable = g.name, true
            info.func = function() db.listZone = g.key; offset = 0; QCG:RefreshList(); CloseDropDownMenus() end
            UIDropDownMenu_AddButton(info, level)
        end
        return
    end
    -- Filters.
    local function toggle(text, get, set)
        info = UIDropDownMenu_CreateInfo()
        info.text, info.isNotRadio, info.keepShownOnClick = text, true, true
        info.checked = get()
        info.func = function() set(not get()); QCG:Invalidate() end
        UIDropDownMenu_AddButton(info, level)
    end
    local function title(text)
        info = UIDropDownMenu_CreateInfo()
        info.text, info.isTitle, info.notCheckable = text, true, true
        UIDropDownMenu_AddButton(info, level)
    end
    title("Quest types")
    for _, cat in ipairs(QCG.CATEGORIES) do
        toggle(cat.label, function() return db.show[cat.key] end, function(v) db.show[cat.key] = v end)
    end
    title("List")
    toggle("Show completed", function() return db.listDone end, function(v) db.listDone = v end)
    toggle("Show quests waiting on a prerequisite", function() return db.listLocked end, function(v) db.listLocked = v end)
    toggle("Show missed", function() return db.listMissed end, function(v) db.listMissed = v end)
    toggle("Show quests I can't take yet", function() return db.listCantTake end, function(v) db.listCantTake = v end)
    title("World map")
    toggle("Quest giver pins", function() return db.mapPins end, function(v) db.mapPins = v end)
    toggle("Pins for not yet available", function() return db.mapLocked end, function(v) db.mapLocked = v end)
end

local function openMenu(kind, anchor)
    if not menu then
        menu = CreateFrame("Frame", "QuestCompletionGuideMenu", UIParent, "UIDropDownMenuTemplate")
    end
    menu.kind = kind
    UIDropDownMenu_Initialize(menu, initMenu, "MENU")
    ToggleDropDownMenu(1, nil, menu, anchor, 0, 0)
end

---------------------------------------------------------------------- frame
local function rowEnter(row)
    if not row.qid then return end
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
    QCG:QuestTooltip(GameTooltip, row.qid)
    GameTooltip:Show()
end

local function rowClick(row)
    if not row.qid then return end
    local kind, id, map, x, y, area = QCG:StarterOf(row.qid)
    local who = kind == "npc" and QCG:NpcName(id) or kind == "obj" and QCG:ObjectName(id) or nil
    if map and QCG:SetWaypoint(map, x, y, who or QCG:Name(row.qid)) then
        print(string.format("|cffffd100QuestCompletionGuide|r waypoint: %s, %s %.1f, %.1f", who or "?", QCG:ZoneName(area), x, y))
    elseif kind == "item" then
        print("|cffffd100QuestCompletionGuide|r " .. QCG:Name(row.qid) .. " starts from an item: " .. QCG:ItemName(id))
    else
        print("|cffffd100QuestCompletionGuide|r no map location for the giver of " .. QCG:Name(row.qid))
    end
end

local function createFrame()
    frame = CreateFrame("Frame", "QuestCompletionGuideList", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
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
    tinsert(UISpecialFrames, "QuestCompletionGuideList")

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Quest Completion Guide")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    zoneButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    zoneButton:SetSize(240, 22)
    zoneButton:SetPoint("TOPLEFT", 14, -32)
    zoneButton:SetScript("OnClick", function(self) openMenu("zones", self) end)

    local filters = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    filters:SetSize(90, 22)
    filters:SetPoint("TOPRIGHT", -14, -32)
    filters:SetText("Filters")
    filters:SetScript("OnClick", function(self) openMenu("filters", self) end)

    local guide = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    guide:SetSize(70, 22)
    guide:SetPoint("RIGHT", filters, "LEFT", -4, 0)
    guide:SetText("Guide")
    guide:SetScript("OnClick", function()
        -- The guide for the zone picked here; "here" and "all zones" mean where you are now.
        local key = QCG.db.listZone
        if not key or key == "auto" or key == "all" then key = QCG:CurrentZoneKey() end
        QCG:OpenGuide(key)
    end)

    searchBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    searchBox:SetSize(200, 20)
    searchBox:SetPoint("TOPLEFT", 20, -60)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnTextChanged", function() offset = 0; QCG:RefreshList() end)
    searchBox:SetScript("OnEscapePressed", searchBox.ClearFocus)
    local hint = searchBox:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    hint:SetPoint("LEFT", 2, 0)
    hint:SetText("Search")
    searchBox:SetScript("OnEditFocusGained", function() hint:Hide() end)
    searchBox:SetScript("OnEditFocusLost", function(self) if self:GetText() == "" then hint:Show() end end)

    progressText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    progressText:SetPoint("TOPRIGHT", -20, -64)

    rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, frame)
        row:SetSize(WIDTH - 50, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 16, -88 - (i - 1) * ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.level = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.level:SetPoint("LEFT", 2, 0)
        row.level:SetWidth(24)
        row.level:SetJustifyH("RIGHT")
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 26, 0)
        row.name:SetPoint("RIGHT", -130, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.tag = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.tag:SetPoint("RIGHT", -2, 0)
        row.tag:SetWidth(128)
        row.tag:SetJustifyH("RIGHT")
        row.tag:SetWordWrap(false)
        row:SetScript("OnEnter", rowEnter)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnClick", rowClick)
        rows[i] = row
    end

    slider = CreateFrame("Slider", nil, frame)
    slider:SetPoint("TOPRIGHT", -14, -90)
    slider:SetPoint("BOTTOMRIGHT", -14, 16)
    slider:SetWidth(16)
    slider:SetOrientation("VERTICAL")
    slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value ~= offset then offset = value; draw() end
    end)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        offset = math.max(0, offset - delta * 3)
        draw()
    end)
    frame:SetScript("OnShow", function() QCG:RefreshList() end)
    frame:Hide()
end

function QCG:ToggleList()
    if not frame then createFrame() end
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

QCG:OnRefresh(function() QCG:RefreshList() end)

-- Follow the player from zone to zone when the list is on "where I am".
local zoneEvents = CreateFrame("Frame")
zoneEvents:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zoneEvents:SetScript("OnEvent", function()
    if QCG.db and (QCG.db.listZone == "auto" or not QCG.db.listZone) then
        offset = 0
        QCG:RefreshList()
    end
end)
