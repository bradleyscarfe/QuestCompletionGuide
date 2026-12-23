--[[ The options window: how the guide and the rest work, each a check box. It doesn't choose a guide: its kind and where it
goes are for the setup (Setup.lua), which also asks for the options under "Guide": those are kept for each kind of
guide. What the quest list shows is in its own filters. ]]--
local _, QCG = ...
local Widget = QCG.UI.Widget
local SPACE = Widget.SPACE

local GAP, ROW = Widget.CARD_GAP, SPACE.s28
local COLUMN = (Widget.MAIN_WIDTH - 2 * Widget.PAD - GAP) / 2
local frame
local boxes = {} -- { box, get }

-- The cards, by column. Each setting: label, tip, where it is kept ({ table, key }) and what else to do when it changes.
local function cards()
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
    local columns, tallest = cards(), 0
    local function heightOf(card) return Widget.CARD_HEADING_HEIGHT + #card * ROW + 2 * SPACE.s8 end
    for _, column in ipairs(columns) do
        local height = -GAP
        for _, card in ipairs(column) do height = height + heightOf(card) + GAP end
        tallest = math.max(tallest, height)
    end
    local links = QCG:WindowLinks("options")
    frame = Widget.Window:New(UIParent, { name = "QuestCompletionGuideOptions", title = "Options", width = Widget.MAIN_WIDTH,
        height = Widget.TITLE_HEIGHT + 2 * Widget.CONTENT_PAD + tallest, buttons = links, footer = false, stayInCombat = true, art = "Quests" })
    frame:SetPoint("CENTER")
    frame.dragged = true -- not in the row of Quartermaster's windows
    frame:HookScript("OnHide", function(self) self.dragged = true end)
    for c, column in ipairs(columns) do
        local top = 0
        for i, info in ipairs(column) do
            local card = Widget.Card:New(frame.content)
            card:SetPoint("TOPLEFT", (c - 1) * (COLUMN + GAP), -top)
            card:SetSize(COLUMN, i == #column and tallest - top or heightOf(info))
            top = top + heightOf(info) + GAP
            Widget.AddCardHeading(card, info.title, info.note)
            for r, setting in ipairs(info) do
                local label, tip, get, after = unpack(setting)
                local box = Widget.CheckBox:New(card, label, function(on)
                    local where, key = get()
                    where[key] = on
                    QCG:Invalidate()
                    if after then after() end
                end)
                box:SetPoint("TOPLEFT", card.pad, -Widget.CARD_HEADING_HEIGHT - SPACE.s8 - (r - 1) * ROW)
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
