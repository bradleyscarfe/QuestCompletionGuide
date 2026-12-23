--[[ The quest list window: one zone (or every zone) at a time, with each quest's status for this
character. Hover a row for the full details; click it to put a waypoint on its quest giver. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget = QCG.UI.Widget
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local STATUS_ORDER = { active = 1, available = 2, locked = 3, lowlevel = 4, noskill = 5, needs = 6, offseason = 7, missed = 8, done = 9 }
-- The cards of a zone's list, by status.
local CARDS = { "In your quest log", "Available", "Waiting on another quest", "Can't be taken yet", "Can't be taken yet", "Can't be taken yet",
    "Can't be taken yet", "Can no longer be done", "Completed" }
local CLASS_SORTS = { [-61] = 1, [-81] = 1, [-82] = 1, [-141] = 1, [-161] = 1, [-162] = 1, [-261] = 1, [-262] = 1, [-263] = 1 }
local PROF_SORTS = { [-24] = 1, [-101] = 1, [-121] = 1, [-181] = 1, [-182] = 1, [-201] = 1, [-264] = 1, [-304] = 1, [-324] = 1 }
local KALIMDOR, EASTERN_KINGDOMS = 1414, 1415

local frame, list, searchBox, zoneField, picker, progressText, statusText
local modeField, dungeonButton, dungeonMenu, actions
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

-- The zone picked in the list; "here" and "all zones" mean where you are now.
function QCG:PickedZoneKey()
    local key = self.db.listZone
    if not key or key == "auto" or key == "all" then key = self:CurrentZoneKey() end
    return key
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

-- Adds a group's shown quests to the entries of the list, as one card or as a card for each status.
-- Returns how many of its doable quests are done, and of how many.
local function addGroup(entries, g, search, oneCard)
    local shown, done, total = {}, 0, 0
    for _, qid in ipairs(g.quests) do
        local ok, status = visible(qid, search)
        if status ~= "other" and status ~= "unavailable" and status ~= "unknown" and not QCG.CANT_TAKE[status]
            and status ~= "missed" and QCG:CategoryShown(qid) then
            total = total + 1
            if status == "done" then done = done + 1 end
        end
        if ok then shown[#shown + 1] = qid end
    end
    if #shown > 0 then
        sortQuests(shown)
        local head
        if oneCard then
            entries[#entries + 1] = { header = true, key = g.key, title = g.name, note = string.format("%d of %d done", done, total) }
        end
        for _, qid in ipairs(shown) do
            local title = not oneCard and (CARDS[STATUS_ORDER[QCG:Status(qid)] or 9])
            if title and not (head and head.title == title) then
                head = { header = true, title = title, count = 0 }
                entries[#entries + 1] = head
            end
            if head then
                head.count = head.count + 1
                head.note = tostring(head.count)
            end
            entries[#entries + 1] = { qid = qid }
        end
    end
    return done, total
end

function QCG:RefreshList()
    if not (frame and frame:IsShown()) then return end
    if not groups then buildGroups() end
    local db, entries = QCG.db, {}
    local text = searchBox:GetText()
    local search = text ~= "" and text:lower() or nil
    local key, label, done, total = db.listZone, nil, 0, 0
    if key == "all" then
        local all = {}
        for _, g in pairs(groups) do all[#all + 1] = g end
        table.sort(all, function(a, b) return a.name < b.name end)
        for _, g in ipairs(all) do
            local d, t = addGroup(entries, g, search, true)
            done, total = done + d, total + t
        end
        label = "All zones"
    else
        local here = not key or key == "auto"
        if here then key = currentKey() end
        local g = key and groups[key]
        if g then done, total = addGroup(entries, g, search, false) end
        label = (g and g.name or "No quests here") .. (here and " (here)" or "")
    end
    zoneField.label:SetText(label)
    progressText:SetText(total > 0 and string.format("%d of %d quests done", done, total) or "")
    QCG.listView = entries -- for tools/test/run.lua
    list:SetEntries(entries, search and "No quest by that name" or "Nothing left here",
        search and "Try another name, or pick All zones." or "Pick another zone, or show more with the filters.")
end

-- Shows a zone: its key, "auto" (where you are) or "all".
local function showZone(key)
    QCG.db.listZone = key
    list.offset = 0
    picker:Hide()
    QCG:RefreshList()
end

---------------------------------------------------------------------- the zone picker
-- Two columns: where you are, everywhere and the kinds of zones; and the zones of the kind the mouse is on.
local KIND_WIDTH, ZONE_WIDTH, PICKER_ROWS = 176, 240, 14

local function createPicker()
    picker = CreateFrame("Frame", nil, frame)
    local pad, height = Widget.MENU_PAD, PICKER_ROWS * Widget.MENU_ROW
    picker:SetSize(KIND_WIDTH + ZONE_WIDTH + 4 * pad, height + 2 * pad)
    picker:SetFrameStrata("DIALOG")
    picker:EnableMouse(true)
    Widget.SetPopup(picker)
    picker:SetPoint("TOPLEFT", zoneField, "BOTTOMLEFT", 0, -pad)
    local rule = Widget.CreateTexture(picker, "ARTWORK")
    Widget.SetColor(rule, COLORS.rule)
    rule:SetSize(Widget.LINE, height + 2 * pad - 2 * Widget.OUTLINE)
    rule:SetPoint("TOPLEFT", KIND_WIDTH + 2 * pad, -Widget.OUTLINE)

    local zones = Widget.List:New(picker, { width = ZONE_WIDTH, height = height, rowHeight = Widget.MENU_ROW,
        createRow = function(row)
            Widget.AddRowHighlight(row)
            row.text = Widget.CreateText(row, "QuestCompletionGuideFontBody")
            row.text:SetPoint("LEFT", SPACE.s10, 0)
            row.text:SetPoint("RIGHT", -SPACE.s32, 0)
            row.tick = Widget.CreateTexture(row, "OVERLAY", 0, Widget.CHECK)
            row.tick:SetSize(12, 12)
            row.tick:SetPoint("RIGHT", -SPACE.s10, 0)
            Widget.SetColor(row.tick, COLORS.accent)
            row:SetScript("OnClick", function(self) showZone(self.entry.key) end)
        end,
        updateRow = function(row, entry)
            if not entry then return end
            row.text:SetText(entry.name)
            row.tick:SetShown(entry.key == QCG.db.listZone)
        end })
    zones:SetPoint("TOPLEFT", KIND_WIDTH + 3 * pad, -pad)

    local kinds = {}
    local function open(section)
        for _, item in ipairs(kinds) do
            item.open = item.section == section
            item:Paint()
        end
        local entries, at = {}, nil
        for _, g in pairs(groups) do if g.section == section then entries[#entries + 1] = g end end
        table.sort(entries, function(a, b) return a.name < b.name end)
        for i, g in ipairs(entries) do if g.key == QCG.db.listZone then at = i end end
        zones.offset = math.max(0, (at or 0) - PICKER_ROWS)
        zones:SetEntries(entries)
    end
    local function kind(text, section, key)
        local item = Widget.CreateMenuItem(picker)
        item:SetPoint("TOPLEFT", pad, -pad - #kinds * Widget.MENU_ROW)
        item:SetWidth(KIND_WIDTH)
        item.text:SetText(text)
        item.section, item.key = section, key
        item.Paint = function(self)
            local rest = self.hovered and COLORS.hover or COLORS.clear
            Widget.SetFlatGradient(self, self.open and COLORS.accentWash or rest, self.open and COLORS.hover or rest)
        end
        if section then
            local chevron = Widget.CreateChevron(item)
            Widget.PointChevron(chevron, "right")
            chevron:SetPoint("RIGHT", -SPACE.s8, 0)
            item.OnHover = function() open(section) end
        end
        item:SetScript("OnClick", function() if key then showZone(key) else open(section) end end)
        kinds[#kinds + 1] = item
    end
    kind("Where I am", nil, "auto")
    kind("All zones", nil, "all")
    for _, section in ipairs(SECTIONS) do kind(section, section) end

    picker:SetScript("OnShow", function()
        for _, item in ipairs(kinds) do item.tick:SetShown(item.key ~= nil and item.key == (QCG.db.listZone or "auto")) end
        local g = groups[QCG.db.listZone] or groups[currentKey() or ""]
        open(g and g.section or SECTIONS[1])
        Widget.PointChevron(zoneField.chevron, "up")
        Widget.SetWellState(zoneField, "focus")
    end)
    picker:SetScript("OnHide", function()
        Widget.PointChevron(zoneField.chevron, "down")
        Widget.SetWellState(zoneField, "normal")
    end)
    picker:Hide()
    Widget.HideOnClickOutside(picker, { zoneField })
end

---------------------------------------------------------------------- the dungeons of the dungeon guide
-- One line each with a tick: the level the guide goes there, the name, and how many of its quests are done.
local DUNGEON_WIDTH, DUNGEON_ROWS = 320, 16

local function createDungeonMenu()
    local pad, row = Widget.MENU_PAD, Widget.MENU_ROW
    dungeonMenu = CreateFrame("Frame", nil, frame)
    dungeonMenu:SetSize(DUNGEON_WIDTH + 2 * pad, (DUNGEON_ROWS + 1) * row + 4 * pad)
    dungeonMenu:SetFrameStrata("DIALOG")
    dungeonMenu:EnableMouse(true)
    Widget.SetPopup(dungeonMenu)
    dungeonMenu:SetPoint("BOTTOMLEFT", dungeonButton, "TOPLEFT", 0, pad)

    local dungeons
    local function refresh()
        local entries, raids = { { title = "Dungeons" } }, false
        for _, d in ipairs(QCG:DungeonList()) do
            if d.raid and not raids then raids, entries[#entries + 1] = true, { title = "Raids" } end
            entries[#entries + 1] = d
        end
        dungeons:SetEntries(entries)
    end
    dungeons = Widget.List:New(dungeonMenu, { width = DUNGEON_WIDTH, height = DUNGEON_ROWS * row, rowHeight = row,
        createRow = function(line)
            Widget.AddRowHighlight(line)
            line.level = Widget.CreateText(line, "QuestCompletionGuideFontSmall", "RIGHT")
            line.level:SetPoint("LEFT", SPACE.s6, 0)
            line.level:SetWidth(SPACE.s20)
            line.tick = Widget.CreateTexture(line, "OVERLAY", 0, Widget.CHECK)
            line.tick:SetSize(12, 12)
            line.tick:SetPoint("RIGHT", -SPACE.s10, 0)
            Widget.SetColor(line.tick, COLORS.accent)
            line.count = Widget.CreateText(line, "QuestCompletionGuideFontSmall", "RIGHT")
            line.count:SetPoint("RIGHT", -SPACE.s32, 0)
            line.count:SetWidth(40)
            line.text = Widget.CreateText(line, "QuestCompletionGuideFontBody")
            line:SetScript("OnClick", function(self)
                if not self.entry or self.entry.title then return end
                QCG:ChooseDungeon(self.entry.area, not self.entry.chosen)
                refresh()
            end)
        end,
        updateRow = function(line, d)
            if not d then return end
            line:EnableMouse(not d.title)
            line.text:SetFontObject(d.title and "QuestCompletionGuideFontH2" or "QuestCompletionGuideFontBody")
            line.text:ClearAllPoints()
            line.text:SetPoint("LEFT", d.title and SPACE.s10 or SPACE.s32, 0)
            line.text:SetPoint("RIGHT", line.count, "LEFT", -SPACE.s6, 0)
            line.text:SetText(d.title or d.name)
            Widget.SetTextColor(line.text, d.title and COLORS.accent or d.chosen and COLORS.text or COLORS.textMuted)
            line.level:SetText(d.level or "")
            line.count:SetText(d.title and "" or d.done .. "/" .. d.quests)
            line.tick:SetShown(d.chosen == true)
        end })
    dungeons:SetPoint("TOPLEFT", pad, -pad)

    local rule = Widget.CreateTexture(dungeonMenu, "ARTWORK")
    Widget.SetColor(rule, COLORS.rule)
    rule:SetHeight(Widget.LINE)
    rule:SetPoint("BOTTOMLEFT", pad, 2 * pad + row)
    rule:SetPoint("BOTTOMRIGHT", -pad, 2 * pad + row)
    for i, text in ipairs({ "All dungeons", "None" }) do
        local item = Widget.CreateMenuItem(dungeonMenu)
        item:SetPoint("BOTTOMLEFT", pad + (i - 1) * DUNGEON_WIDTH / 2, pad)
        item:SetWidth(DUNGEON_WIDTH / 2)
        item.text:SetText(text)
        item:SetScript("OnClick", function()
            for _, d in ipairs(QCG:DungeonList()) do
                if i == 2 or not d.raid then QCG:ChooseDungeon(d.area, i == 1) end
            end
            refresh()
        end)
    end
    dungeonMenu:SetScript("OnShow", refresh)
    dungeonMenu:Hide()
    Widget.HideOnClickOutside(dungeonMenu, { dungeonButton })
end

-- The kind of guide, and what goes with it.
local function showMode()
    if not modeField then return end
    local mode = QCG:GuideMode()
    modeField:SetValue(mode)
    dungeonButton:SetShown(mode == "dungeon")
    if mode ~= "dungeon" then dungeonMenu:Hide() end
    actions:Layout()
end

---------------------------------------------------------------------- the filters
local function filterItems()
    local db, items = QCG.db, {}
    local function toggle(text, where, key)
        items[#items + 1] = { text = text, checked = where[key], keepOpen = true, onClick = function(info)
            where[key] = not where[key]
            info.checked = where[key]
            QCG:Invalidate()
        end }
    end
    items[1] = { title = "Quest types" }
    for _, cat in ipairs(QCG.CATEGORIES) do toggle(cat.label, db.show, cat.key) end
    items[#items + 1] = { separator = true }
    items[#items + 1] = { title = "Also in the guide" }
    toggle("Discovering the map", db.show, "places")
    toggle("Looking for rares", db.show, "rares")
    items[#items + 1] = { separator = true }
    items[#items + 1] = { title = "List" }
    toggle("Completed", db, "listDone")
    toggle("Waiting on another quest", db, "listLocked")
    toggle("Can't be taken yet", db, "listCantTake")
    toggle("Can no longer be done", db, "listMissed")
    items[#items + 1] = { separator = true }
    items[#items + 1] = { title = "Maps" }
    toggle("Quest givers", db, "mapPins")
    toggle("Quests that aren't open yet", db, "mapLocked")
    toggle("Current step", db, "areas")
    items[#items + 1] = { separator = true }
    items[#items + 1] = { title = "Radar" }
    toggle("Enemy nameplates always on", db, "radarPlates")
    toggle("Rares near you", db, "radarRares")
    return items
end

---------------------------------------------------------------------- the window
local LEVEL_WIDTH, TAG_WIDTH = 24, 200

local function createRow(row)
    Widget.MakeSelectable(row, function(self)
        local kind, id, map, x, y, area = QCG:StarterOf(self.qid)
        if QCG:FetchLeft(self.qid) then -- the item it is given for comes first
            kind, id = "obj", QCG:Fetch(self.qid).ents[1][2]
            map, x, y, area = QCG:SpawnOf(kind, id)
        end
        local who = kind == "npc" and QCG:NpcName(id) or kind == "obj" and QCG:ObjectName(id) or nil
        if map and QCG:SetWaypoint(map, x, y, who or QCG:Name(self.qid)) then
            statusText:SetText("Waypoint set: " .. (who or QCG:Name(self.qid)) .. ", " .. QCG:ZoneName(area))
        elseif kind == "item" then
            statusText:SetText("Starts from an item: " .. QCG:ItemName(id))
        else
            statusText:SetText("No known place for who gives it")
        end
    end)
    row.OnHover = function(self)
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
        QCG:QuestTooltip(GameTooltip, self.qid)
        GameTooltip:Show()
    end
    row.level = Widget.CreateText(row, "QuestCompletionGuideFontSmall", "RIGHT")
    row.level:SetPoint("LEFT", SPACE.s12, 0)
    row.level:SetWidth(LEVEL_WIDTH)
    row.tag = Widget.CreateText(row, "QuestCompletionGuideFontSmall", "RIGHT")
    row.tag:SetPoint("RIGHT", -Widget.ROW_PAD, 0)
    row.tag:SetWidth(TAG_WIDTH)
    row.name = Widget.CreateText(row, "QuestCompletionGuideFontBody")
    row.name:SetPoint("LEFT", row.level, "RIGHT", SPACE.s8, 0)
    row.name:SetPoint("RIGHT", row.tag, "LEFT", -SPACE.s8, 0)
end

local function updateRow(row, entry)
    row.qid = entry and entry.qid
    if not entry then return end
    local qid = entry.qid
    local status, reason = QCG:Status(qid)
    row.level:SetText(QCG:Get(qid, "level") or "")
    row.name:SetText(QCG:Color(status) .. QCG:Name(qid) .. "|r")
    row.tag:SetText(status ~= "available" and status ~= "active" and status ~= "done" and reason
        or QCG:HasFlag(qid, QCG.FLAG.DUNGEON) and "Dungeon" or QCG:HasFlag(qid, QCG.FLAG.RAID) and "Raid"
        or QCG:HasFlag(qid, QCG.FLAG.BREADCRUMB) and "Breadcrumb" or "")
end

local function createFrame()
    if not groups then buildGroups() end
    frame = Widget.Window:New(UIParent, { name = "QuestCompletionGuideList", title = "Quests",
        width = Widget.MAIN_WIDTH, height = Widget.MAIN_HEIGHT, stayInCombat = true, art = "Quests" })
    -- It opens in the middle and stays where you drag it: not in the row of Quartermaster's windows.
    frame:SetPoint("CENTER")
    frame.dragged = true
    frame:HookScript("OnHide", function(self) self.dragged = true end)
    progressText = frame.footer:AddText("LEFT")
    statusText = frame.footer:AddText("RIGHT")
    Widget.SetTextColor(statusText, COLORS.textMuted)

    -- The zone, the search and the filters.
    local content, width = frame.content, Widget.MAIN_WIDTH - 2 * Widget.PAD
    local bar = Widget.Toolbar:New(content, width)
    bar:SetPoint("TOPLEFT")
    zoneField = Widget.Dropdown:New(bar, { width = 240, maxRows = 1 })
    zoneField:SetPoint("LEFT")
    zoneField:SetScript("OnClick", function() picker:SetShown(not picker:IsShown()) end)
    createPicker()
    local filters
    local button = bar:AddButton("columns", "Filters", function(self) filters:Toggle(self, "BOTTOMRIGHT", filterItems()) end)
    filters = Widget.Menu:New(frame, 260, { button })
    searchBox = Widget.SearchBox:New(bar, width - 240 - bar.right - SPACE.s8, nil, function()
        if not list then return end
        list.offset = 0
        QCG:RefreshList()
    end, "Quest name")
    searchBox.holder:SetPoint("LEFT", zoneField, "RIGHT", SPACE.s8, 0)

    local top = Widget.TOOLBAR_HEIGHT + Widget.CARD_GAP
    list = Widget.List:New(content, { width = width, height = Widget.MAIN_HEIGHT - Widget.TITLE_HEIGHT - Widget.STATUS_HEIGHT
        - 2 * Widget.CONTENT_PAD - top - Widget.ACTIONS_SPACE,
        rowHeight = Widget.TABLE_ROW_HEIGHT, cards = true, headings = true, createRow = createRow, updateRow = updateRow })
    list:SetPoint("TOPLEFT", 0, -top)

    actions = Widget.PlaceActions(Widget.ActionRow:New(content), content)
    if QCG.MODES then -- a new file: missing until the game is restarted
        modeField = Widget.Dropdown:New(actions, { width = 160, maxRows = #QCG.MODES, onPick = function(mode)
            QCG:SetGuideMode(mode)
            showMode()
        end })
        modeField:SetOptions(QCG.MODES)
        actions:Add(modeField, "LEFT")
        dungeonButton = actions:Add(Widget.Button:New(actions, "Dungeons", nil, nil, function()
            dungeonMenu:SetShown(not dungeonMenu:IsShown())
        end), "LEFT")
        createDungeonMenu()
        showMode()
    end
    actions:Add(Widget.Button:New(actions, "Open guide", nil, nil, function()
        QCG:OpenGuide(QCG:PickedZoneKey())
    end):MakeMain(), "RIGHT")
    frame:HookScript("OnShow", function()
        statusText:SetText("")
        showMode()
        QCG:RefreshList()
    end)
end

function QCG:ToggleList()
    if not frame then createFrame() end
    frame:Toggle()
end

QCG:OnRefresh(function() QCG:RefreshList() end)

-- Follow the player from zone to zone when the list is on "where I am".
local zoneEvents = CreateFrame("Frame")
zoneEvents:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zoneEvents:SetScript("OnEvent", function()
    if QCG.db and (QCG.db.listZone == "auto" or not QCG.db.listZone) then
        if list then list.offset = 0 end
        QCG:RefreshList()
    end
end)
