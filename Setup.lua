--[[ The guide setup, the only place a guide is started. In steps: the kind of guide, what it does and takes in
(QCG.OPTIONS), the dungeons for a dungeon guide, and where to begin, with what fits your level best. What it can
recommend is worked out in Modes.lua. The kind of guide you have only changes at the last step; the options and the
dungeons are kept as you tick them. ]]--
local _, QCG = ...
local Widget = QCG.UI.Widget
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local WIDTH, STRIP, BODY = Widget.MAIN_WIDTH, SPACE.s28, 340
local INNER = WIDTH - 2 * Widget.PAD
local GAP = Widget.CARD_GAP
local BEST = 4 -- so many zones or dungeons are recommended

---------------------------------------------------------------------- shared with the other windows
-- The buttons in a window's title bar that open the others. `own`: the window they are for.
function QCG:WindowLinks(own)
    local out = {}
    for _, w in ipairs({
        { key = "setup", icon = QCG.GUIDE_SHEET, tooltip = "Guide setup", onClick = function() QCG:ToggleSetup() end },
        { key = "quests", icon = "list", tooltip = "All quests", onClick = function() QCG:ToggleList() end },
        { key = "options", icon = "general", tooltip = "Options", onClick = function() QCG:ToggleOptions() end },
    }) do
        if w.key ~= own then out[#out + 1] = w end
    end
    return out
end
function QCG:DrawLinks(links)
    for _, w in ipairs(links or {}) do
        if w.key == "setup" then QCG.SetGuideIcon(w.button.icon, "route") end
    end
end

local function modeInfo(mode)
    for _, m in ipairs(QCG.MODES) do if m.value == mode then return m end end
end

---------------------------------------------------------------------- what is chosen so far
local frame, strip, actions, nextButton, backButton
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
local function createModes(page)
    page.cards = {}
    local height = (BODY - 2 * GAP) / 3
    for i, mode in ipairs(QCG.MODES) do
        local card = CreateFrame("Button", nil, page)
        Widget.AddCard(card)
        card:SetSize(INNER, height)
        card:SetPoint("TOPLEFT", 0, -(i - 1) * (height + GAP))
        card.wash = Widget.CreateTexture(card, "BACKGROUND", -5)
        card.wash:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE)
        card.wash:SetPoint("BOTTOMRIGHT", -Widget.OUTLINE, Widget.OUTLINE)
        local icon = Widget.CreateTexture(card, "ARTWORK")
        icon:SetSize(SPACE.s32, SPACE.s32)
        icon:SetPoint("LEFT", SPACE.s24, 0)
        QCG.SetGuideIcon(icon, mode.value)
        local x = SPACE.s24 + SPACE.s32 + SPACE.s24
        local title = Widget.CreateText(card, "QuestCompletionGuideFontSubtitle")
        title:SetPoint("BOTTOMLEFT", card, "LEFT", x, SPACE.s10)
        title:SetText(mode.text)
        local tip = Widget.CreateText(card, "QuestCompletionGuideFontBody")
        tip:SetPoint("TOPLEFT", card, "LEFT", x, SPACE.s4)
        tip:SetWidth(INNER - x - SPACE.s24)
        tip:SetWordWrap(true)
        tip:SetText(mode.tip)
        Widget.SetTextColor(tip, COLORS.textMuted)
        card.Paint = function(self)
            local chosen = draft.mode == mode.value
            Widget.PaintSlices(self.cardRing, chosen and COLORS.accent or self.hovered and COLORS.border or COLORS.rule)
            Widget.SetColor(self.wash, chosen and COLORS.accentWash or self.hovered and COLORS.hover or COLORS.clear)
            Widget.SetColor(icon, chosen and COLORS.accent or COLORS.text)
        end
        card:SetScript("OnEnter", function(self) self.hovered = true; self:Paint() end)
        card:SetScript("OnLeave", function(self) self.hovered = false; self:Paint() end)
        card:SetScript("OnClick", function()
            draft.mode, draft.key = mode.value, nil
            show()
        end)
        page.cards[i] = card
    end
    page.Refresh = function(self) for _, card in ipairs(self.cards) do card:Paint() end end
end

---------------------------------------------------------------------- 2: what it does and takes in
local function createOptions(page)
    local card = Widget.Card:New(page)
    card:SetAllPoints()
    page.boxes = {}
    local row = (BODY - 2 * card.pad) / #QCG.OPTIONS
    for i, option in ipairs(QCG.OPTIONS) do
        local top = -card.pad - (i - 1) * row
        local box = Widget.CheckBox:New(card, option.label, function(on)
            QCG.db.options[draft.mode][option.key] = on
            QCG:Invalidate()
        end)
        box:SetPoint("TOPLEFT", card.pad, top - SPACE.s4)
        local tip = Widget.CreateText(card, "QuestCompletionGuideFontSmall")
        tip:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 26, 0)
        tip:SetWidth(INNER - 2 * card.pad - 26)
        tip:SetText(option.tip)
        page.boxes[option.key] = box
    end
    page.Refresh = function(self)
        for key, box in pairs(self.boxes) do box:SetChecked(QCG.db.options[draft.mode][key]) end
    end
end

---------------------------------------------------------------------- 3: the dungeons of a dungeon guide
-- One line each with a check box: the name, the level the guide goes there, and how many of its quests are done.
local function createDungeons(page)
    local dungeons = Widget.List:New(page, { width = INNER, height = BODY, rowHeight = Widget.TABLE_ROW_HEIGHT, cards = true, headings = true,
        createRow = function(row)
            Widget.MakeSelectable(row, function(self)
                QCG:ChooseDungeon(self.entry.area, not self.entry.chosen)
                page:Refresh()
            end)
            row.box = Widget.CheckBox:New(row, "")
            row.box:SetPoint("LEFT", SPACE.s12, 0)
            row.box:EnableMouse(false) -- the whole row is the button
            row.count = Widget.CreateText(row, "QuestCompletionGuideFontSmall", "RIGHT")
            row.count:SetPoint("RIGHT", -Widget.ROW_PAD, 0)
            row.count:SetWidth(130)
            row.level = Widget.CreateText(row, "QuestCompletionGuideFontSmall", "RIGHT")
            row.level:SetPoint("RIGHT", row.count, "LEFT", -SPACE.s8, 0)
            row.level:SetWidth(80)
        end,
        updateRow = function(row, d)
            if not d then return end
            row.box:SetLabel(d.name)
            row.box:SetChecked(d.chosen)
            row.level:SetText("Level " .. d.level)
            row.count:SetText(d.done .. " of " .. d.quests .. " quests done")
        end })
    dungeons:SetPoint("TOPLEFT")
    page.buttons = {} -- beside Back
    for i, text in ipairs({ "All dungeons", "Clear all" }) do
        page.buttons[i] = actions:Add(Widget.Button:New(actions, text, nil, nil, function()
            for _, d in ipairs(QCG:DungeonList()) do
                if i == 2 or not d.raid then QCG:ChooseDungeon(d.area, i == 1) end
            end
            page:Refresh()
        end), "LEFT")
    end
    page.Refresh = function()
        local entries, raids = { { header = true, title = "Dungeons" } }, false
        for _, d in ipairs(QCG:DungeonList()) do
            if d.raid and not raids then raids, entries[#entries + 1] = true, { header = true, title = "Raids" } end
            entries[#entries + 1] = d
        end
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
    local card = Widget.Card:New(page, 0)
    card:SetPoint("TOPLEFT")
    card:SetPoint("TOPRIGHT")
    local head = Widget.AddCardHeading(card, "")
    local list = Widget.List:New(card, { width = INNER, height = BEST * Widget.TILE_HEIGHT, rowHeight = Widget.TILE_HEIGHT,
        createRow = function(row)
            Widget.MakeSelectable(row, function(self) pick(self.entry.key) end)
            row.name = Widget.CreateText(row, "QuestCompletionGuideFontBody")
            row.name:SetPoint("TOPLEFT", Widget.ROW_PAD, -SPACE.s6)
            row.detail = Widget.CreateText(row, "QuestCompletionGuideFontSmall")
            row.detail:SetPoint("BOTTOMLEFT", Widget.ROW_PAD, SPACE.s6)
            row.tag = Widget.CreateText(row, "QuestCompletionGuideFontSmall", "RIGHT")
            row.tag:SetPoint("RIGHT", -Widget.ROW_PAD, 0)
        end,
        updateRow = function(row, z)
            if not z then return end
            row.name:SetText(z.name)
            row.detail:SetText(DETAILS[draft.mode](z))
            local open
            for _, tab in ipairs(QCG:OpenGuides()) do open = open or tab.key == z.key end
            row.tag:SetText(z == draft.best[1] and (open and "Best for you, already open" or "Best for you") or open and "Already open" or "")
            Widget.SetTextColor(row.tag, z == draft.best[1] and COLORS.accent or COLORS.textMuted)
            row.selected = z.key == draft.key
            row:UpdateColor()
        end })
    list:SetPoint("TOPLEFT", 0, -Widget.CARD_HEADING_HEIGHT)
    card:SetHeight(Widget.CARD_HEADING_HEIGHT + BEST * Widget.TILE_HEIGHT + Widget.OUTLINE)

    -- Every zone, dungeon, class and profession, for the completionist guide.
    local other = Widget.Card:New(page)
    other:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -GAP)
    other:SetPoint("TOPRIGHT", card, "BOTTOMRIGHT", 0, -GAP)
    other:SetHeight(Widget.FIELD_HEIGHT + 2 * other.pad)
    local label = Widget.CreateText(other)
    label:SetPoint("LEFT", other.pad, 0)
    label:SetText("Or choose any zone")
    local field = Widget.Dropdown:New(other, { width = 280, maxRows = 1 })
    field:SetPoint("RIGHT", -other.pad, 0)
    QCG:CreateZonePicker(field, function() return draft.key end, pick)

    local EMPTY = {
        complete = { "Nothing left around your level", "Choose any zone below, or turn on more kinds of quests in the options." },
        dungeon = { "No dungeon for you now" },
        level = { "No zone for you now", QCG.NO_ZONE },
    }
    page.Refresh = function()
        head:SetText("Best for level " .. (UnitLevel("player") or 1), draft.looking and draft.best[1] and "Still looking for better ones" or "")
        local empty = EMPTY[draft.mode]
        if draft.looking and not draft.best[1] then empty = { "Looking for the quickest zones", "This takes a few seconds." } end
        list:SetEntries(draft.best, empty[1], draft.why or empty[2])
        other:SetShown(draft.mode == "complete")
        local group = draft.mode == "complete" and draft.key and QCG:GetGroups()[draft.key]
        field.label:SetText(group and group.name or "Choose a zone")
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
        text.chevron:SetShown(key ~= nil and i > 1)
        if key then
            if i > 1 then
                text.chevron:ClearAllPoints()
                text.chevron:SetPoint("LEFT", strip, "LEFT", x + SPACE.s8, 0)
                x = x + SPACE.s8 + 12 + SPACE.s8
            end
            text:SetText(NAMES[key])
            Widget.SetTextColor(text, i == draft.step and COLORS.accent or i < draft.step and COLORS.text or COLORS.textMuted)
            text:ClearAllPoints()
            text:SetPoint("LEFT", strip, "LEFT", x, 0)
            x = x + math.ceil(text:GetStringWidth())
        end
    end
    local last = draft.step == #list
    backButton:SetShown(draft.step > 1)
    for _, button in ipairs(pages.dungeons.buttons) do button:SetShown(name == "dungeons") end
    actions:Layout()
    nextButton:SetLabel(last and "Start guide" or "Next")
    -- The other two find their way without a pick.
    nextButton:SetEnabled(not last or draft.key ~= nil or draft.mode ~= "complete")
end

local function createFrame()
    local links = QCG:WindowLinks("setup")
    frame = Widget.Window:New(UIParent, { name = "QuestCompletionGuideSetup", title = "Guide setup", width = WIDTH,
        height = Widget.TITLE_HEIGHT + 2 * Widget.CONTENT_PAD + STRIP + GAP + BODY + Widget.ACTIONS_SPACE,
        buttons = links, footer = false, stayInCombat = true, art = "Quests" })
    frame:SetPoint("CENTER")
    frame.dragged = true -- not in the row of Quartermaster's windows
    frame:HookScript("OnHide", function(self)
        self.dragged = true
        if search then search.stop = true; search = nil end
    end)
    local content = frame.content
    strip = CreateFrame("Frame", nil, content)
    strip:SetPoint("TOPLEFT")
    strip:SetSize(INNER, STRIP)
    strip.texts = {}
    for i = 1, 4 do
        local text = Widget.CreateText(strip, "QuestCompletionGuideFontBodyMedium")
        text.chevron = Widget.CreateChevron(strip)
        Widget.PointChevron(text.chevron, "right")
        strip.texts[i] = text
    end
    actions = Widget.PlaceActions(Widget.ActionRow:New(content), content)
    backButton = actions:Add(Widget.Button:New(actions, "Back", nil, nil, function() go(draft.step - 1) end), "LEFT")
    for name, create in pairs(CREATE) do
        local page = CreateFrame("Frame", nil, content)
        page:SetPoint("TOPLEFT", 0, -(STRIP + GAP))
        page:SetSize(INNER, BODY)
        create(page)
        pages[name] = page
    end
    nextButton = actions:Add(Widget.Button:New(actions, "Next", nil, nil, function()
        if draft.step < #steps() then go(draft.step + 1); return end
        local mode, key = draft.mode, draft.key
        frame:Hide()
        QCG:StartGuide(mode, key)
    end):MakeMain(), "RIGHT")
    QCG:DrawLinks(links)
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
