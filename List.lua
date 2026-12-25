--[[ The quest list, the first page of the settings window (Options.lua): one zone (or every zone) at a time, with each
quest's status for this character. It is only for looking at quests: its search and filters change nothing in the guide,
and a guide is started in the guide setup (Setup.lua). Hover a row for the full details; click it to put a waypoint on
its quest giver. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget = QCG.UI.Widget
local SPACE = Widget.SPACE

local STATUS_ORDER = { active = 1, available = 2, locked = 3, lowlevel = 4, noskill = 5, needs = 6, offseason = 7, missed = 8, done = 9 }
-- The groups of a zone's list, by status.
local GROUPS = { "In your quest log", "Available", "Waiting on another quest", "Can't be taken yet", "Can't be taken yet", "Can't be taken yet",
    "Can't be taken yet", "Can no longer be done", "Completed" }
local OPEN = { active = true, available = true } -- you can go and do these: the others are in quiet text
local CLASS_SORTS = { [-61] = 1, [-81] = 1, [-82] = 1, [-141] = 1, [-161] = 1, [-162] = 1, [-261] = 1, [-262] = 1, [-263] = 1 }
local PROF_SORTS = { [-24] = 1, [-101] = 1, [-121] = 1, [-181] = 1, [-182] = 1, [-201] = 1, [-264] = 1, [-304] = 1, [-324] = 1 }
local KALIMDOR, EASTERN_KINGDOMS = 1414, 1415

local window, page, list, searchBox, zoneField, note
local sortBy, sortDown = "level", false
local progress, message = "", nil -- how many are done, and what a click had to say, which shows in its place for a while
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

-- Shared with the guide and its setup.
function QCG:GetGroups()
    if not groups then buildGroups() end
    return groups
end
function QCG:CurrentZoneKey()
    if not groups then buildGroups() end
    return currentKey()
end

---------------------------------------------------------------------- building the view
-- Whether the filters let the kind of quest show.
local function kindShown(qid)
    for _, cat in ipairs(QCG.CATEGORIES) do
        if not QCG.db.listShow[cat.key] and QCG:InCategory(qid, cat) then return false end
    end
    return true
end

local function visible(qid, search)
    local status = QCG:Status(qid)
    if status == "other" or status == "unavailable" or status == "unknown" then return false, status end
    if not kindShown(qid) then return false, status end
    local db = QCG.db
    local shown = not ((status == "done" and not db.listDone) or (status == "locked" and not db.listLocked)
        or (status == "missed" and not db.listMissed) or (QCG.CANT_TAKE[status] and not db.listCantTake))
    if shown and search then
        shown = QCG:Name(qid):lower():find(search, 1, true) ~= nil
    end
    return shown, status
end

local function sortQuests(quests, byStatus)
    table.sort(quests, function(a, b)
        local sa, sb = STATUS_ORDER[QCG:Status(a)] or 9, STATUS_ORDER[QCG:Status(b)] or 9
        if byStatus and GROUPS[sa] ~= GROUPS[sb] then return sa < sb end
        if sortDown then a, b = b, a end
        local la, lb = QCG:Get(a, "level") or 0, QCG:Get(b, "level") or 0
        local na, nb = QCG:Name(a), QCG:Name(b)
        if sortBy == "level" and la ~= lb then return la < lb end
        if na ~= nb then return na < nb end
        if la ~= lb then return la < lb end
        return a < b
    end)
end

-- Adds a zone's shown quests to the entries of the list, as one group or as a group for each status.
-- Returns how many of its doable quests are done, and of how many.
local function addZone(entries, g, search, oneGroup)
    local shown, done, total = {}, 0, 0
    for _, qid in ipairs(g.quests) do
        local ok, status = visible(qid, search)
        if status ~= "other" and status ~= "unavailable" and status ~= "unknown" and not QCG.CANT_TAKE[status]
            and status ~= "missed" and kindShown(qid) then
            total = total + 1
            if status == "done" then done = done + 1 end
        end
        if ok then shown[#shown + 1] = qid end
    end
    if #shown > 0 then
        sortQuests(shown, not oneGroup)
        local head
        if oneGroup then
            entries[#entries + 1] = { header = true, key = g.key, title = g.name, note = string.format("%d of %d done", done, total) }
        end
        for _, qid in ipairs(shown) do
            local title = not oneGroup and GROUPS[STATUS_ORDER[QCG:Status(qid)] or 9]
            if title and not (head and head.title == title) then
                -- what a search finds is not folded away
                head = { header = true, key = title .. (search and " found" or ""), title = title, count = 0 }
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

local function drawNote() note:SetText(message or progress) end

function QCG:RefreshList()
    if not (page and page:IsShown() and window:IsShown()) then return end
    local db, entries = QCG.db, {}
    local text = searchBox:GetText()
    local search = text ~= "" and text:lower() or nil
    local key, label, here, done, total = db.listZone, nil, false, 0, 0
    if key == "all" then
        local all = {}
        for _, g in pairs(groups) do all[#all + 1] = g end
        table.sort(all, function(a, b) return a.name < b.name end)
        for _, g in ipairs(all) do
            local d, t = addZone(entries, g, search, true)
            done, total = done + d, total + t
        end
        label = "All zones"
    else
        here = not key or key == "auto"
        if here then key = currentKey() end
        local g = key and groups[key]
        if g then done, total = addZone(entries, g, search, false) end
        label = g and g.name or "No quests here"
        here = here and g ~= nil
    end
    zoneField:SetText(label, here and "Here" or "")
    progress = total > 0 and string.format("%d of %d quests done", done, total) or ""
    drawNote()
    list:ShowSort(sortBy, sortDown)
    QCG.listView = entries -- for tools/test/run.lua
    list:SetEntries(entries, search and "No quest by that name" or "Nothing left here",
        search and "Try another name, or pick All zones." or "Pick another zone, or show more of its quests.")
end

-- Shows a zone: its key, "auto" (where you are) or "all".
local function showZone(key)
    QCG.db.listZone = key
    list.offset = 0
    QCG:RefreshList()
end

---------------------------------------------------------------------- the menus
QCG.ZONE_ROWS = 13 -- so many lines a menu of zones has at most, before it scrolls

-- The items of a menu to pick a zone from: the kinds of zones, each with its zones beside it. `chosen`: the key of the one
-- it is on; `pick(key)` is told which one was clicked. `more`: what else can be picked, { { text, key } }. Used by the
-- guide setup too.
function QCG:ZoneItems(chosen, pick, more)
    if not groups then buildGroups() end
    local function item(text, key) return { text = text, key = key, selected = key == chosen, onClick = function() pick(key) end } end
    local items, own = {}, groups[chosen] or groups[currentKey() or ""]
    for _, other in ipairs(more or {}) do items[#items + 1] = item(other.text, other.key) end
    for _, section in ipairs(SECTIONS) do
        items[#items + 1] = { text = section, open = own ~= nil and own.section == section, items = function()
            local zones = {}
            for _, g in pairs(groups) do if g.section == section then zones[#zones + 1] = item(g.name, g.key) end end
            table.sort(zones, function(a, b) return a.text < b.text end)
            return zones
        end }
    end
    return items
end

local function filterItems()
    local db, items = QCG.db, {}
    local function toggle(text, where, key)
        items[#items + 1] = { text = text, check = where[key] and true or false, onClick = function(info)
            where[key] = info.check
            list.offset = 0
            QCG:RefreshList()
        end }
    end
    items[1] = { title = "Quest types" }
    for _, cat in ipairs(QCG.CATEGORIES) do toggle(cat.label, db.listShow, cat.key) end
    items[#items + 1] = { separator = true }
    items[#items + 1] = { title = "Also show" }
    toggle("Completed", db, "listDone")
    toggle("Waiting on another quest", db, "listLocked")
    toggle("Can't be taken yet", db, "listCantTake")
    toggle("Can no longer be done", db, "listMissed")
    return items
end

---------------------------------------------------------------------- the page
local COLUMNS = {
    { key = "level", title = "Level", width = 56, sort = true },
    { key = "name", title = "Quest", sort = true },
    { key = "tag", width = 176, right = true },
}
local SAY = 5 -- seconds what a click had to say stays

local function say(text)
    message = text
    drawNote()
    C_Timer.After(SAY, function()
        if message == text then message = nil; drawNote() end
    end)
end

local function onClick(row)
    local qid = row.entry.qid
    local kind, id, map, x, y, area = QCG:StarterOf(qid)
    if QCG:FetchLeft(qid) then -- the item it is given for comes first
        kind, id = "obj", QCG:Fetch(qid).ents[1][2]
        map, x, y, area = QCG:SpawnOf(kind, id)
    end
    local who = kind == "npc" and QCG:NpcName(id) or kind == "obj" and QCG:ObjectName(id) or nil
    if map and QCG:SetWaypoint(map, x, y, who or QCG:Name(qid)) then
        say("Waypoint set: " .. (who or QCG:Name(qid)) .. ", " .. QCG:ZoneName(area))
    elseif kind == "item" then
        say("Starts from an item: " .. QCG:ItemName(id))
    else
        say("No known place for who gives it")
    end
end

local function createRow(row)
    row.level = Widget.CreateText(row.cells.level, "TheQuestOneFontMono")
    row.level:SetPoint("LEFT")
    row.name = Widget.CreateText(row.cells.name)
    row.name:SetPoint("LEFT")
    row.name:SetPoint("RIGHT")
    row.tag = Widget.CreateText(row.cells.tag, nil, "RIGHT")
    row.tag:SetPoint("LEFT")
    row.tag:SetPoint("RIGHT")
    row.PaintContent = function(self, content, quiet)
        Widget.SetTextColor(self.level, content)
        Widget.SetTextColor(self.name, self.open and content or quiet)
        Widget.SetTextColor(self.tag, quiet)
    end
    row.OnHover = function(self)
        local tip = Widget.Tip
        tip:Start(window, "beside")
        QCG:QuestTooltip(tip, self.entry.qid)
        tip:Show()
    end
end

local function updateRow(row, entry)
    local qid = entry.qid
    local status, reason = QCG:Status(qid)
    row.open = OPEN[status]
    row.level:SetText(QCG:Get(qid, "level") or "")
    row.name:SetText(QCG:Name(qid))
    row.tag:SetText(not OPEN[status] and status ~= "done" and reason
        or QCG:HasFlag(qid, QCG.FLAG.DUNGEON) and "Dungeon" or QCG:HasFlag(qid, QCG.FLAG.RAID) and "Raid"
        or QCG:HasFlag(qid, QCG.FLAG.BREADCRUMB) and "Breadcrumb" or "")
end

-- Fills the page of the settings window. `under`: the text in the bottom section of that window.
local ZONE_WIDTH, GAP = 280, SPACE.s8
function QCG:CreateQuestsPage(own, inWindow, width, height, under)
    if not groups then buildGroups() end
    page, window, note = own, inWindow, under

    -- The zone, the search and what to show.
    zoneField = Widget.Dropdown:New(page, { width = ZONE_WIDTH, maxRows = QCG.ZONE_ROWS, getItems = function()
        return QCG:ZoneItems(QCG.db.listZone or "auto", showZone, { { text = "Where I am", key = "auto" }, { text = "All zones", key = "all" } })
    end })
    zoneField:SetPoint("TOPLEFT")
    local filters
    local button = Widget.IconButton:New(page, "columns", function(self) filters:Toggle(self, "BOTTOMRIGHT", filterItems()) end, "What to show")
    button:SetPoint("TOPRIGHT")
    filters = Widget.Menu:New(page, Widget.MENU_WIDE, { keep = { button } })
    searchBox = Widget.SearchBox:New(page, width - ZONE_WIDTH - Widget.CONTROL_HEIGHT - 2 * GAP, "Quest name", function()
        if not list then return end
        list.offset = 0
        QCG:RefreshList()
    end)
    searchBox.holder:SetPoint("LEFT", zoneField, "RIGHT", GAP, 0)

    local top = Widget.CONTROL_HEIGHT + GAP
    list = Widget.Table:New(page, { width = width, height = height - top, columns = COLUMNS, headings = true, under = SPACE.s16,
        createRow = createRow, updateRow = updateRow, onClick = onClick, onSort = function(key, down)
            sortBy, sortDown = key, down
            QCG:RefreshList()
        end })
    list:SetPoint("TOPLEFT", 0, -top)
    list.collapsed.Completed = true
end

-- Follow the player from zone to zone when the list is on "where I am".
local zoneEvents = CreateFrame("Frame")
zoneEvents:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zoneEvents:SetScript("OnEvent", function()
    if QCG.db and (QCG.db.listZone == "auto" or not QCG.db.listZone) then
        if list then list.offset = 0 end
        QCG:RefreshList()
    end
end)
