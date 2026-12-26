--[[ The pages in the options menu of The Pod (its Options/Pages.lua): the quest list (List.lua) and the settings. They don't
choose a guide: its kind and where it goes are for the setup (Setup.lua), which also asks for the options under "Guide":
those are kept for each kind of guide. What the quest list shows is in its own menu. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Pod = QCG.Pod

local function add(key, title, icon, settings)
    Pod.AddPage({ key = key, title = title, icon = icon, settings = settings, refreshOn = { "REFRESHED" }, changed = function() QCG:Invalidate() end })
end
-- A switch, by where it is kept: a function that gives the table, and the key in it.
local function switch(label, note, store, key)
    return { type = "toggle", label = label, note = note, store = store, key = key }
end
local function db() return QCG.db end

Pod.AddPage({ key = "quests", title = "Quests", icon = "list", actions = true, aside = true, refreshOn = { "REFRESHED" },
    create = function(page, width, height, actions) QCG:CreateQuestsPage(page, width, height, actions.note) end,
    refresh = function() QCG:RefreshList() end })

local guide = {}
for i, option in ipairs(QCG.OPTIONS) do
    guide[i] = switch(option.label, option.tip, function() return QCG.db.options[QCG:GuideMode()] end, option.key)
end
guide[#guide + 1] = { type = "button", label = "Another guide", note = "Its kind, its options and where it goes.", text = "Guide setup",
    onClick = function() QCG:ToggleSetup() end }
add("guide", "Guide", "route", guide)

local kinds = { { type = "heading", label = "Kinds of quest", note = "that show in the guide and on the maps" } }
for _, cat in ipairs(QCG.CATEGORIES) do
    if cat.key ~= "elite" then -- that one is in the guide's options
        kinds[#kinds + 1] = switch(cat.label, nil, function() return QCG.db.show end, cat.key)
    end
end
add("types", "Quest types", "types", kinds)

add("automation", "Automation", "automation", function()
    local auto = { { type = "heading", label = "Talking to people", note = "hold Shift to do it yourself" } }
    for _, a in ipairs(QCG.AUTOMATION or {}) do auto[#auto + 1] = switch(a.label, a.tip, function() return QCG.db.auto end, a.key) end
    return auto
end)

local compass = switch("Compass to the next step", "At the top of the screen. It turns into a radar where the step is done.", db, "arrow")
compass.changed = function() QCG:UpdateGuideTarget() end
add("compass", "Compass", "explore", {
    compass,
    switch("Enemy nameplates always on", "Mobs are found by their nameplates, so they are kept on as far as they reach.", db, "radarPlates"),
    switch("Rares on the radar", "Lists a rare that is near you, under the compass or the radar.", db, "radarRares"),
})

add("maps", "Maps", "map", {
    switch("Quest givers", "Who has a quest for you.", db, "mapPins"),
    switch("Quests that aren't open yet", "Who has a quest that waits on another one.", db, "mapLocked"),
    switch("Current step", "The guide's step, and the area to search.", db, "areas"),
})

function QCG:ToggleList() Pod.ToggleOptions("quests") end
function QCG:ToggleOptions() Pod.ToggleOptions() end

QCG:OnRefresh(function() Pod.SendMessage("REFRESHED") end)
