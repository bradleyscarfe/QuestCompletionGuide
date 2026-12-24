--[[ The settings window, laid out as The Item One's: at the left a menu with the logo, at the right the page chosen in it.
The first page is the quest list (List.lua), the others are settings, each a row with a check box and its tip under the
mouse. It doesn't choose a guide: its kind and where it goes are for the setup (Setup.lua), which also asks for the
options under "Guide": those are kept for each kind of guide. What the quest list shows is in its own filters. ]]--
local _, QCG = ...
local Widget = QCG.UI.Widget
if not (Widget.NavItem and Widget.FormRow) then return end -- new files: missing until the game is restarted (Core.lua says so)
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local MENU, LOGO_ROOM = 144, 120 -- the menu's width, and how far down its items start
local WIDTH, HEIGHT = Widget.OPTIONS_WIDTH + MENU - 96, Widget.OPTIONS_HEIGHT -- the size of The Item One's
local PAGE = WIDTH - MENU - 2 * Widget.PAD
local ROW, INDENT = Widget.FORM_ROW_HEIGHT + SPACE.s10, Widget.CARD_PAD -- INDENT: of the rows under a heading
local LOGO_WIDTH, LOGO_HEIGHT = 124, 100
local ABOUT = Widget.JoinDots({ "The Quest One", "/quest" })

local window, info, message -- the two texts in its footer
local pages, current = {}, nil -- in the menu's order
local setting = "guide" -- the page of settings that was open last

-- The pages. Each setting: label, tip, where it is kept (table, key) and what else to do when it changes.
local function contents()
    local db = QCG.db
    local function at(where, key) return function() return where, key end end
    local guide = { key = "guide", title = "Guide", icon = "route" }
    local kinds = { key = "types", title = "Quest types", icon = "category" }
    local auto = { key = "automation", title = "Automation", guideIcon = "automation", heading = "Talking to people", note = "hold Shift to do it yourself" }
    for i, option in ipairs(QCG.OPTIONS) do
        guide[i] = { option.label, option.tip, function() return db.options[QCG:GuideMode()], option.key end }
    end
    for _, cat in ipairs(QCG.CATEGORIES) do -- the elite ones are in the guide's options
        if db.show[cat.key] ~= nil then kinds[#kinds + 1] = { cat.label, "In the guide and on the maps.", at(db.show, cat.key) } end
    end
    for i, a in ipairs(QCG.AUTOMATION or {}) do auto[i] = { a.label, a.tip, at(db.auto, a.key) } end
    return { { key = "quests", title = "Quests", icon = "list" }, guide, kinds, auto,
        { key = "compass", title = "Compass", icon = "compass",
            { "Compass to the next step", "At the top of the screen. It turns into a radar where the step is done.", at(db, "arrow"), function() QCG:UpdateGuideTarget() end },
            { "Enemy nameplates always on", "Mobs are found by their nameplates, so they are kept on as far as they reach.", at(db, "radarPlates") },
            { "Rares on the radar", "Lists a rare that is near you, under the compass or the radar, whatever the step is. The guide's own steps for rares have their switch under Guide.", at(db, "radarRares") },
        },
        { key = "maps", title = "Maps", icon = "map",
            { "Quest givers", "Who has a quest for you.", at(db, "mapPins") },
            { "Quests that aren't open yet", "Who has a quest that waits on another one.", at(db, "mapLocked") },
            { "Current step", "The guide's step, and the area to search.", at(db, "areas") },
        },
    }
end

---------------------------------------------------------------------- the pages
local function refresh()
    if current.boxes then
        info:SetText(ABOUT)
        for _, b in ipairs(current.boxes) do
            local where, key = b.get()
            b.box:SetChecked(where[key])
        end
    else
        QCG:RefreshList()
    end
end

-- A page of settings: a row each, under a heading if it has one.
local function fill(page, content)
    local top, inset = 0, 0
    page.boxes = {} -- { box, get }
    if content.heading then
        local heading = Widget.Heading:New(page)
        heading:SetText(content.heading, content.note)
        heading:SetPoint("TOPLEFT")
        heading:SetWidth(PAGE)
        top, inset = Widget.HEADING_HEIGHT + INDENT, INDENT
    end
    for i, one in ipairs(content) do
        local label, tip, get, after = unpack(one)
        local row = Widget.FormRow:New(page, label)
        row:SetPoint("TOPLEFT", inset, -top - (i - 1) * ROW)
        row:SetWidth(PAGE - 2 * inset)
        local box = row:SetControl(Widget.CheckBox:New(row, "", function(on)
            local where, key = get()
            where[key] = on
            QCG:Invalidate()
            if after then after() end
        end))
        box:SetHitRectInsets(-Widget.FormRow.CONTROL_X, 0, 0, 0) -- its label is part of it
        box.setting = label
        box:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
        page.boxes[i] = { box = box, get = get }
    end
end

local function choose(key)
    local before = current
    for _, page in ipairs(pages) do
        page.item:SetSelected(page.key == key)
        page:SetShown(page.key == key)
        if page.key == key then current = page end
    end
    if current.boxes then setting = key end
    window:SetTitle(current.title)
    message:SetText("")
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
local function createMenu()
    local menu = Widget.Container:New(window)
    menu:SetPoint("TOPLEFT", Widget.OUTLINE, -Widget.OUTLINE) -- inside the window's border
    menu:SetPoint("BOTTOMLEFT", Widget.OUTLINE, Widget.OUTLINE)
    menu:SetWidth(MENU - Widget.OUTLINE)
    Widget.PaintSlices(Widget.AddRound(menu, "BACKGROUND", 0, Widget.RADIUS, { [1] = true, [7] = true }), COLORS.headerDeep, COLORS.chrome)
    Widget.Line(menu, "BORDER", 0, "RIGHT", 0, COLORS.headerLine)
    local logo = Widget.CreateTexture(menu, "ARTWORK", 0, "Interface\\AddOns\\TheQuestOne\\Media\\Wordmark")
    logo:SetSize(LOGO_WIDTH, LOGO_HEIGHT)
    logo:SetTexCoord(0.06, 0.94, 0.12, 0.83) -- the part of the picture with something in it
    logo:SetPoint("TOP", 0, -(LOGO_ROOM - LOGO_HEIGHT) / 2)
    return menu
end

local function createWindow()
    local links = QCG:WindowLinks("settings")
    window = Widget.Window:New(UIParent, { name = "TheQuestOneSettings", width = WIDTH, height = HEIGHT,
        left = MENU, footerLeft = MENU, buttons = links, stayInCombat = true })
    -- It opens in the middle and stays where you drag it: not in the row of The Item One's windows.
    window:SetPoint("CENTER")
    window.dragged = true
    window:HookScript("OnHide", function(self) self.dragged = true end)
    QCG:DrawLinks(links)
    info, message = window.footer:AddText("LEFT"), window.footer:AddText("RIGHT")
    Widget.SetTextColor(info, COLORS.textMuted)
    Widget.SetTextColor(message, COLORS.textMuted)
    local menu = createMenu()
    for i, content in ipairs(contents()) do
        local page = CreateFrame("Frame", nil, window.content)
        page:SetAllPoints()
        page.key, page.title = content.key, content.title
        if content.key == "quests" then
            QCG:CreateQuestsPage(page, window, PAGE, Widget.ContentHeight(HEIGHT), info, message)
        else
            fill(page, content)
        end
        page.item = Widget.NavItem:New(menu, MENU - Widget.OUTLINE - 2 * Widget.NAV_MENU_PAD, content.title,
            content.icon or "general", function() choose(content.key) end)
        page.item:SetPoint("TOPLEFT", Widget.NAV_MENU_PAD, -(LOGO_ROOM + (i - 1) * Widget.NAV_ITEM_STEP))
        if content.guideIcon then QCG.SetGuideIcon(page.item.icon, content.guideIcon) end
        pages[i] = page
    end
    window:HookScript("OnShow", function()
        message:SetText("")
        refresh()
    end)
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
