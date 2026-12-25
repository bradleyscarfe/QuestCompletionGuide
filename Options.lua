--[[ The settings window: at the left a menu with the logo, at the right the page chosen in it. The first page is the quest
list (List.lua), the others are settings, a line each: what it is called, what it does, and a switch. It doesn't choose a
guide: its kind and where it goes are for the setup (Setup.lua), which also asks for the options under "Guide": those are
kept for each kind of guide. What the quest list shows is in its own menu. ]]--
local _, QCG = ...
local Widget = QCG.UI.Widget
if not (Widget.NavItem and Widget.Items) then return end -- new files: missing until the game is restarted (Core.lua says so)
local SPACE = Widget.SPACE

local WIDTH, HEIGHT = Widget.LARGE_WIDTH, Widget.WINDOW_HEIGHT
local PAGE = WIDTH - Widget.RAIL_WIDTH - 2 * (Widget.PAD + Widget.LINE)
local LIST = HEIGHT - 2 * Widget.LINE - Widget.HEADER_HEIGHT - Widget.PAD - Widget.ACTIONS_HEIGHT -- the quest list's page is over a bottom section
local LOGO, ITEM, ITEM_GAP = 56, 40, SPACE.s4

local window
local pages, current = {}, nil -- in the menu's order
local setting = "guide" -- the page of settings that was open last

-- The pages. Each setting: label, what it does, where it is kept (table, key) and what else to do when it changes.
local function contents()
    local db = QCG.db
    local function at(where, key) return function() return where, key end end
    local guide = { key = "guide", title = "Guide", icon = "route" }
    local kinds = { key = "types", title = "Quest types", icon = "types", heading = "Kinds of quest", note = "that show in the guide and on the maps" }
    local auto = { key = "automation", title = "Automation", icon = "automation", heading = "Talking to people", note = "hold Shift to do it yourself" }
    for i, option in ipairs(QCG.OPTIONS) do
        guide[i] = { option.label, option.tip, function() return db.options[QCG:GuideMode()], option.key end }
    end
    for _, cat in ipairs(QCG.CATEGORIES) do -- the elite ones are in the guide's options
        if db.show[cat.key] ~= nil then kinds[#kinds + 1] = { cat.label, nil, at(db.show, cat.key) } end
    end
    for i, a in ipairs(QCG.AUTOMATION or {}) do auto[i] = { a.label, a.tip, at(db.auto, a.key) } end
    return { { key = "quests", title = "Quests", icon = "list" }, guide, kinds, auto,
        { key = "compass", title = "Compass", icon = "explore",
            { "Compass to the next step", "At the top of the screen. It turns into a radar where the step is done.", at(db, "arrow"), function() QCG:UpdateGuideTarget() end },
            { "Enemy nameplates always on", "Mobs are found by their nameplates, so they are kept on as far as they reach.", at(db, "radarPlates") },
            { "Rares on the radar", "Lists a rare that is near you, under the compass or the radar.", at(db, "radarRares") },
        },
        { key = "maps", title = "Maps", icon = "map",
            { "Quest givers", "Who has a quest for you.", at(db, "mapPins") },
            { "Quests that aren't open yet", "Who has a quest that waits on another one.", at(db, "mapLocked") },
            { "Current step", "The guide's step, and the area to search.", at(db, "areas") },
        },
        { key = "general", title = "General", icon = "general", colours = true },
    }
end

---------------------------------------------------------------------- the pages
local function refresh()
    if current.key == "quests" then QCG:RefreshList(); return end
    for _, s in ipairs(current.switches) do
        local where, key = s.get()
        if s.switch.checked ~= (where[key] and true or false) then s.switch:SetChecked(where[key]) end
    end
    if current.chips then current.chips:SetValue(QCG.db.theme) end
end

-- Colours are fixed when something is made, so the interface has to load again for the others.
local COLOURS = { { value = "dark", text = "Dark" }, { value = "light", text = "Light" } }
local function askColours(value)
    Widget.Ask({ title = "Change to " .. value .. "?", text = "The interface reloads, which takes a moment.", action = "Reload",
        onAccept = function()
            QCG.db.theme = value
            ReloadUI()
        end })
end

-- A page of settings: a line each, under a title if it has one. A click anywhere on a line turns its switch.
local function fill(page, content)
    local top = 0
    if content.heading then
        local title = Widget.CreateTitle(page)
        title:SetPoint("TOPLEFT")
        title:SetPoint("TOPRIGHT")
        title:SetText(content.heading, content.note)
        top = Widget.TITLE_HEIGHT + Widget.TITLE_GAP
    end
    local list = Widget.Items:New(page, PAGE)
    list:SetPoint("TOPLEFT", 0, -top)
    page.switches = {} -- { switch, get }
    for i, one in ipairs(content) do
        local label, note, get, after = one[1], one[2], one[3], one[4]
        local switch = Widget.Switch:New(list, function(on)
            local where, key = get()
            where[key] = on
            QCG:Invalidate()
            if after then after() end
        end)
        switch.setting = label
        list:Add({ title = label, note = note, control = switch, onClick = function() switch:Toggle() end })
        page.switches[i] = { switch = switch, get = get }
    end
    if content.colours then
        page.chips = Widget.Chips:New(list, COLOURS, askColours)
        list:Add({ title = "Colours", note = "Dark or light, for every window. Reloads the interface.", control = page.chips })
    end
    list:Layout()
end

local function choose(key)
    local before = current
    for _, page in ipairs(pages) do
        page.item:SetSelected(page.key == key)
        page:SetShown(page.key == key)
        if page.key == key then current = page end
    end
    if key ~= "quests" then setting = key end
    window.actions:SetShown(key == "quests")
    window:SetTitle(current.title)
    QCG.UI.Anim.Stop(current, "fade")
    if window:IsShown() and current ~= before then -- else it comes in with the window
        current:SetAlpha(0)
        QCG.UI.Anim.Fade(current, 1)
    else
        current:SetAlpha(1)
    end
    if window:IsShown() then refresh() end
end

---------------------------------------------------------------------- the window
-- The logo and the addon's name, over the menu. Returns how far down the menu starts.
local function createLogo(rail)
    local y = Widget.LINE + Widget.RAIL_PAD + SPACE.s4
    local logo = Widget.CreateTexture(rail, "ARTWORK", 0, "Interface\\AddOns\\TheQuestOne\\Media\\Logo")
    logo:SetSize(LOGO, LOGO)
    logo:SetPoint("TOP", 0, -y)
    local name = Widget.CreateText(rail, "TheQuestOneFontLabel", "CENTER")
    name:SetPoint("TOP", 0, -(y + LOGO + SPACE.s4 + 3))
    name:SetText("The Quest One")
    return y + LOGO + SPACE.s4 + 20 + SPACE.s12 + ITEM_GAP
end

local function createWindow()
    window = Widget.Window:New(UIParent, { name = "TheQuestOneSettings", width = WIDTH, height = HEIGHT, rail = true,
        buttons = QCG:WindowLinks("settings") })
    window:AddActions()
    local top = createLogo(window.rail)
    for i, content in ipairs(contents()) do
        local page = CreateFrame("Frame", nil, window.content)
        page:SetAllPoints()
        page.key, page.title = content.key, content.title
        if content.key == "quests" then
            QCG:CreateQuestsPage(page, window, PAGE, LIST, window.actions.note)
        else
            fill(page, content)
        end
        page.item = Widget.NavItem:New(window.rail, content.title, content.icon, function() choose(content.key) end)
        page.item:SetWidth(Widget.RAIL_WIDTH - 2 * Widget.RAIL_PAD)
        page.item:SetPoint("TOPLEFT", Widget.LINE + Widget.RAIL_PAD, -(top + (i - 1) * (ITEM + ITEM_GAP)))
        pages[i] = page
    end
    window:HookScript("OnShow", refresh)
end

-- Opens the window on a page, or goes to that page, or closes the window if it is on it already.
local function toggle(key)
    if not window then createWindow() end
    if window:IsShown() and not window.closing and current.key == key then
        window:Hide()
    else
        choose(key)
        window:Show()
    end
end
function QCG:ToggleList() toggle("quests") end
function QCG:ToggleOptions() toggle(setting) end

QCG:OnRefresh(function()
    if window and window:IsShown() then refresh() end
end)
