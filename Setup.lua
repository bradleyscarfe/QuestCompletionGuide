--[[ The guide setup, the only place a guide is started. In steps: the kind of guide, what it does and takes in
(QCG.OPTIONS), the dungeons for a dungeon guide, and where to begin, with what fits your level best. What it can
recommend is worked out in Modes.lua. The kind of guide you have only changes at the last step; the options and the
dungeons are kept as you tick them. ]]--
local _, QCG = ...
local Widget = QCG.UI.Widget
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local WIDTH, HEIGHT = Widget.MEDIUM_WIDTH, Widget.WINDOW_HEIGHT
local INNER, STEPS = WIDTH - 2 * (Widget.PAD + Widget.LINE), 20 -- STEPS: how tall their names are, over the page
local TOP = STEPS + SPACE.s16
local BODY = HEIGHT - 2 * Widget.LINE - Widget.HEADER_HEIGHT - Widget.PAD - Widget.ACTIONS_HEIGHT - TOP
local BEST = 4 -- so many zones or dungeons are recommended

---------------------------------------------------------------------- shared with the other windows
-- The buttons in a window's header that open the others. `own`: the window they are for, "setup" or "settings".
function QCG:WindowLinks(own)
    if own == "settings" then
        return { { icon = "route", tooltip = "Guide setup", onClick = function() QCG:ToggleSetup() end } }
    end
    return {
        { icon = "list", tooltip = "All quests", onClick = function() QCG:ToggleList() end },
        { icon = "general", tooltip = "Settings", onClick = function() QCG:ToggleOptions() end },
    }
end

---------------------------------------------------------------------- what is chosen so far
local frame, strip, nextButton, startButton, backButton
local pages = {}
local draft = { step = 1 } -- mode, step (a number), key (where to begin), best (the recommended ones)
local search -- for the levelling guide's zones

local NAMES = { mode = "Guide", options = "Options", dungeons = "Dungeons", zone = "Where to begin" }
local function steps()
    if draft.mode == "dungeon" then return { "mode", "options", "dungeons", "zone" } end
    return { "mode", "options", "zone" }
end
local show -- further down: draws the step you are at

---------------------------------------------------------------------- 1: the kind of guide
local ICONS = { complete = "map", dungeon = "dungeon", level = "level" }
local function createModes(page)
    local list = Widget.Items:New(page, INNER)
    list:SetPoint("TOPLEFT")
    for _, mode in ipairs(QCG.MODES) do
        list:Add({ title = mode.text, note = mode.tip, icon = ICONS[mode.value], large = true, onClick = function()
            draft.mode, draft.key = mode.value, nil
            show()
        end }).mode = mode.value
    end
    list:Layout()
    page.Refresh = function()
        for _, item in ipairs(list.items) do
            item.selected = item.mode == draft.mode
            item:Paint()
        end
    end
end

---------------------------------------------------------------------- 2: what it does and takes in
local function createOptions(page)
    page.boxes = {}
    local y = 0
    for _, option in ipairs(QCG.OPTIONS) do
        local box = Widget.CheckBox:New(page, { label = option.label, note = option.setup or option.tip, width = INNER, onToggle = function(on)
            QCG.db.options[draft.mode][option.key] = on
            QCG:Invalidate()
        end })
        box:SetPoint("TOPLEFT", 0, -y)
        y = y + box:GetHeight() + SPACE.s16
        page.boxes[option.key] = box
    end
    page.Refresh = function(self)
        for key, box in pairs(self.boxes) do box:SetChecked(QCG.db.options[draft.mode][key]) end
    end
end

---------------------------------------------------------------------- 3: the dungeons of a dungeon guide
-- A line each with a check box: the name, the level the guide goes there, and how many of its quests are done.
local COLUMNS = {
    { key = "name", title = "Name", sort = true },
    { key = "level", title = "Level", width = 88, right = true, sort = true },
    { key = "done", title = "Quests done", width = 128, right = true, sort = true },
}
local function createDungeons(page)
    local by, down = "level", false
    local title = Widget.CreateText(page, "TheQuestOneFontTitle")
    title:SetPoint("LEFT", page, "TOPLEFT", 0, -Widget.CONTROL_HEIGHT / 2)
    title:SetText("Dungeons and raids")
    local last
    for i, text in ipairs({ "Clear all", "Choose all" }) do
        local button = Widget.Button:New(page, { label = text, onClick = function()
            for _, d in ipairs(QCG:DungeonList()) do QCG:ChooseDungeon(d.area, i == 2) end
            page:Refresh()
        end })
        button:SetPoint("TOPRIGHT", last or page, last and "TOPLEFT" or "TOPRIGHT", last and -SPACE.s12 or 0, 0)
        last = button
    end
    local top = Widget.CONTROL_HEIGHT + SPACE.s8
    local dungeons = Widget.Table:New(page, { width = INNER, height = BODY - top, columns = COLUMNS, headings = true, under = SPACE.s16,
        onSort = function(key, back)
            by, down = key, back
            page:Refresh()
        end,
        onClick = function(row)
            QCG:ChooseDungeon(row.entry.area, not row.entry.chosen)
            page:Refresh()
        end,
        createRow = function(row)
            row.check = Widget.CreateCheck(row.cells.name)
            row.check:SetPoint("LEFT")
            row.name = Widget.CreateText(row.cells.name)
            row.name:SetPoint("LEFT", row.check, "RIGHT", SPACE.s8, 0)
            for _, key in ipairs({ "level", "done" }) do
                row[key] = Widget.CreateText(row.cells[key], nil, "RIGHT")
                row[key]:SetPoint("RIGHT")
            end
        end,
        updateRow = function(row, d)
            row.check:SetOn(d.chosen)
            row.name:SetText(d.name)
            row.level:SetText(d.level)
            row.done:SetText(d.done .. " of " .. d.quests)
        end })
    dungeons:SetPoint("TOPLEFT", 0, -top)
    page.Refresh = function()
        local groups = { {}, {} }
        for i, d in ipairs(QCG:DungeonList()) do
            d.at = i -- easiest first, which also settles what is the same
            table.insert(groups[d.raid and 2 or 1], d)
        end
        local entries = {}
        for i, group in ipairs(groups) do
            if by ~= "level" or down then
                table.sort(group, function(a, b)
                    if a[by] ~= b[by] then
                        if down then a, b = b, a end
                        return a[by] < b[by]
                    end
                    return a.at < b.at
                end)
            end
            if group[1] then entries[#entries + 1] = { header = true, title = i == 2 and "Raids" or "Dungeons", note = tostring(#group) } end
            for _, d in ipairs(group) do entries[#entries + 1] = d end
        end
        dungeons:ShowSort(by, down)
        dungeons:SetEntries(entries)
    end
end

---------------------------------------------------------------------- the last: where to begin
-- An even number, as this is reckoned and not measured.
local function rough(n)
    local step = n >= 10000 and 1000 or 100
    local s = tostring(math.floor(n / step + 0.5) * step)
    return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end

local DETAILS = {
    complete = function(z) return count(z.near, "quest", "quests") .. " around your level, " .. z.done .. " of " .. z.total .. " done" end,
    dungeon = function(z) return "Level " .. z.level .. ", " .. z.done .. " of " .. z.quests .. " quests done" end,
    level = function(z) return "About " .. rough(z.rate) .. " experience an hour, " .. count(z.quests, "quest", "quests") end,
}

local function pick(key)
    draft.key, draft.touched = key, true
    show()
end

local function createZones(page)
    local head = Widget.CreateTitle(page)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    local top = Widget.TITLE_HEIGHT + Widget.TITLE_GAP
    local list = Widget.Items:New(page, INNER)
    list:SetPoint("TOPLEFT", 0, -top)
    for i = 1, BEST do list:Add({ title = "", onClick = function(item) pick(item.entry.key) end }) end
    local empty = Widget.CreateEmpty(page, INNER)
    empty:SetPoint("TOPLEFT", 0, -top)

    -- Every zone, dungeon, class and profession, for the completionist guide.
    local other = Widget.Items:New(page, INNER)
    local field = Widget.Dropdown:New(other, { width = Widget.RAIL_WIDTH, maxRows = QCG.ZONE_ROWS, side = "BOTTOMRIGHT",
        getItems = function() return QCG:ZoneItems(draft.key, pick) end })
    other:Add({ title = "Any other zone", control = field })
    other:Layout()

    local EMPTY = {
        complete = { "Nothing left around your level", "Choose any zone below, or turn on more quest types in the settings." },
        dungeon = { "No dungeon for you now" },
        level = { "No zone for you now", QCG.NO_ZONE },
    }
    page.Refresh = function()
        head:SetText(draft.mode == "dungeon" and "Best for the dungeons you chose" or "Best for level " .. (UnitLevel("player") or 1),
            draft.looking and draft.best[1] and "Still looking for better ones" or "")
        local none = EMPTY[draft.mode]
        if draft.looking then none = { "Looking for the quickest zones", "This takes a few seconds." } end
        local any = draft.best[1] ~= nil
        empty:SetText(none[1], draft.why or none[2])
        empty:SetShown(not any)
        list:SetShown(any)
        for i, item in ipairs(list.items) do
            local z = draft.best[i]
            item.entry = z
            item:SetShown(z ~= nil)
            if z then
                local open = false
                for _, tab in ipairs(QCG:OpenGuides()) do open = open or tab.key == z.key end
                item.selected = z.key == draft.key
                item:SetWords(z.name, DETAILS[draft.mode](z))
                item:SetEnd(i == 1 and "Best for you" or open and "Already open" or "", i == 1)
                item:Paint()
            end
        end
        list:Layout()
        other:SetShown(draft.mode == "complete")
        other:ClearAllPoints()
        other:SetPoint("TOPLEFT", any and list or empty, "BOTTOMLEFT", 0, -Widget.BLOCK_GAP)
        local group = draft.mode == "complete" and draft.key and QCG:GetGroups()[draft.key]
        field:SetText(group and group.name or "Choose a zone")
    end
    -- What to recommend: worked out when you come to this step.
    page.Enter = function()
        draft.best, draft.why, draft.looking, draft.touched, draft.key = {}, nil, false, false, nil
        if draft.mode == "level" then
            draft.looking = true
            search = QCG:FindZones(function(found, done)
                draft.best, draft.looking = {}, not done
                for i = 1, math.min(BEST, #found) do draft.best[i] = found[i] end
                if not draft.touched then draft.key = found[1] and found[1].key end
                if frame:IsShown() then show() end
            end)
        else
            QCG:AsMode(draft.mode, function()
                if draft.mode == "complete" then draft.best = QCG:BestGroups(BEST) else draft.best, draft.why = QCG:BestDungeons(BEST) end
            end)
        end
        draft.key = draft.best[1] and draft.best[1].key
    end
end

---------------------------------------------------------------------- the window
local CREATE = { mode = createModes, options = createOptions, dungeons = createDungeons, zone = createZones }

local function go(to)
    if search then search.stop = true; search = nil end
    draft.step = to
    local page = pages[steps()[to]]
    if page.Enter then page:Enter() end
    show()
end

function show()
    local list = steps()
    local name = list[draft.step]
    for key, page in pairs(pages) do page:SetShown(key == name) end
    pages[name]:Refresh()
    local x = 0
    for i, text in ipairs(strip.texts) do
        local key = list[i]
        text:SetShown(key ~= nil)
        text.icon:SetShown(key ~= nil and i > 1)
        if key then
            if i > 1 then
                text.icon:SetPoint("LEFT", x + SPACE.s4, 0)
                x = x + Widget.ICON_SIZE + 2 * SPACE.s4
            end
            text:SetText(NAMES[key])
            Widget.SetTextColor(text, i == draft.step and COLORS.primary or COLORS.onSurfaceVariant)
            text:SetPoint("LEFT", x, 0)
            x = x + math.ceil(text:GetStringWidth())
        end
    end
    local last = draft.step == #list
    backButton:SetShown(draft.step > 1)
    nextButton:SetShown(not last)
    startButton:SetShown(last)
    -- The other two find their way without a pick.
    startButton:SetEnabled(draft.key ~= nil or draft.mode ~= "complete")
end

local function createFrame()
    frame = Widget.Window:New(UIParent, { name = "TheQuestOneSetup", title = "Guide setup", width = WIDTH, height = HEIGHT,
        buttons = QCG:WindowLinks("setup") })
    frame:HookScript("OnHide", function()
        if search then search.stop = true; search = nil end
    end)
    local actions = frame:AddActions()
    strip = CreateFrame("Frame", nil, frame.content)
    strip:SetPoint("TOPLEFT")
    strip:SetSize(INNER, STEPS)
    strip.texts = {}
    for i = 1, 4 do
        local text = Widget.CreateText(strip, "TheQuestOneFontLabel")
        text.icon = Widget.CreateIcon(strip, "right")
        strip.texts[i] = text
    end
    for name, create in pairs(CREATE) do
        local page = CreateFrame("Frame", nil, frame.content)
        page:SetPoint("TOPLEFT", 0, -TOP)
        page:SetSize(INNER, BODY)
        create(page)
        pages[name] = page
    end
    backButton = actions:Add(Widget.Button:New(actions, { label = "Back", icon = "left", onClick = function() go(draft.step - 1) end }), "LEFT")
    nextButton = actions:Add(Widget.Button:New(actions, { label = "Next", icon = "right", kind = "filled",
        onClick = function() go(draft.step + 1) end }))
    startButton = Widget.Button:New(actions, { label = "Start guide", icon = "explore", kind = "filled", onClick = function()
        local mode, key = draft.mode, draft.key
        frame:Hide()
        QCG:StartGuide(mode, key)
    end })
    startButton:SetPoint("RIGHT") -- in the place of Next
    frame:HookScript("OnShow", function()
        draft.mode = QCG:GuideMode()
        go(1)
    end)
end

function QCG:ToggleSetup()
    if not frame then createFrame() end
    frame:Toggle()
end

-- Your level, your quests or the options changed.
QCG:OnRefresh(function()
    if frame and frame:IsShown() then show() end
end)
