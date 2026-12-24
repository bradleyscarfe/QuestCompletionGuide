--[[ The options window: how the guide and the rest work, each a check box. It doesn't choose a guide: its kind and where it
goes are for the setup (Setup.lua), which also asks for the options under "Guide": those are kept for each kind of
guide. What the quest list shows is in its own filters. ]]--
local _, QCG = ...
local Widget = QCG.UI.Widget
local SPACE = Widget.SPACE

local GAP, ROW, PAD = Widget.SECTION_GAP, SPACE.s28, SPACE.s8
local COLUMN_GAP = SPACE.s16
local COLUMN = (Widget.MAIN_WIDTH - 2 * Widget.PAD - COLUMN_GAP) / 2
local frame
local boxes = {} -- { box, get }

-- The sections, by column. Each setting: label, tip, where it is kept ({ table, key }) and what else to do when it changes.
local function sections()
    local db = QCG.db
    local function at(where, key) return function() return where, key end end
    local guide, kinds, auto = { title = "Guide" }, { title = "Kinds of quests" }, { title = "Automation", note = "Hold Shift to do it yourself" }
    for i, option in ipairs(QCG.OPTIONS) do
        guide[i] = { option.label, option.tip, function() return db.options[QCG:GuideMode()], option.key end }
    end
    for _, cat in ipairs(QCG.CATEGORIES) do -- the elite ones are in the guide's options
        if db.show[cat.key] ~= nil then kinds[#kinds + 1] = { cat.label, "In the guide and on the maps.", at(db.show, cat.key) } end
    end
    for i, a in ipairs(QCG.AUTOMATION or {}) do auto[i] = { a.label, a.tip, at(db.auto, a.key) } end
    local compass = { title = "Compass and radar",
        { "Compass to the next step", "At the top of the screen. It turns into a radar where the step is done.", at(db, "arrow"), function() QCG:UpdateGuideTarget() end },
        { "Enemy nameplates always on", "Mobs are found by their nameplates, so they are kept on as far as they reach.", at(db, "radarPlates") },
        { "Rares on the radar", "Lists a rare that is near you, under the compass or the radar, whatever the step is. The guide's own steps for rares have their switch under Guide.", at(db, "radarRares") },
    }
    local maps = { title = "Maps",
        { "Quest givers", "Who has a quest for you.", at(db, "mapPins") },
        { "Quests that aren't open yet", "Who has a quest that waits on another one.", at(db, "mapLocked") },
        { "Current step", "The guide's step, and the area to search.", at(db, "areas") },
    }
    return { { guide, compass, maps }, { auto, kinds } }
end

local function refresh()
    for _, b in ipairs(boxes) do
        local where, key = b.get()
        b.box:SetChecked(where[key])
    end
end

local function createFrame()
    local columns, tallest = sections(), 0
    local function heightOf(section) return Widget.HEADING_HEIGHT + #section * ROW + 2 * PAD end
    for _, column in ipairs(columns) do
        local height = -GAP
        for _, section in ipairs(column) do height = height + heightOf(section) + GAP end
        tallest = math.max(tallest, height)
    end
    local links = QCG:WindowLinks("options")
    frame = Widget.Window:New(UIParent, { name = "TheQuestOneOptions", title = "Options", width = Widget.MAIN_WIDTH,
        height = -Widget.CONTENT_TOP + tallest - PAD + Widget.CONTENT_BOTTOM, buttons = links, footer = false, stayInCombat = true })
    frame:SetPoint("CENTER")
    frame.dragged = true -- not in the row of Quartermaster's windows
    frame:HookScript("OnHide", function(self) self.dragged = true end)
    for c, column in ipairs(columns) do
        local top = 0
        for _, info in ipairs(column) do
            local section = CreateFrame("Frame", nil, frame.content)
            section:SetPoint("TOPLEFT", (c - 1) * (COLUMN + COLUMN_GAP), -top)
            section:SetSize(COLUMN, heightOf(info))
            top = top + heightOf(info) + GAP
            Widget.AddSectionHeading(section, info.title, info.note)
            for r, setting in ipairs(info) do
                local label, tip, get, after = unpack(setting)
                local box = Widget.CheckBox:New(section, label, function(on)
                    local where, key = get()
                    where[key] = on
                    QCG:Invalidate()
                    if after then after() end
                end)
                box:SetPoint("TOPLEFT", Widget.CARD_PAD, -Widget.HEADING_HEIGHT - PAD - (r - 1) * ROW)
                box:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(label, 1, 1, 1)
                    GameTooltip:AddLine(tip, nil, nil, nil, true)
                    GameTooltip:Show()
                end)
                box:SetScript("OnLeave", function() GameTooltip:Hide() end)
                boxes[#boxes + 1] = { box = box, get = get }
            end
        end
    end
    QCG:DrawLinks(links)
    frame:HookScript("OnShow", refresh)
end

function QCG:ToggleOptions()
    if not frame then createFrame() end
    frame:Toggle()
end

QCG:OnRefresh(function()
    if frame and frame:IsShown() then refresh() end
end)
