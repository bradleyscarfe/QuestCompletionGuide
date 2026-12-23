-- QuestCompletionGuide: what the widgets need from their addon. The widgets themselves are our own copy
-- of Quartermaster's, in Widgets/ (tools/sync_widgets.py brings newer ones over). They keep to QCG.UI,
-- so nothing here touches Quartermaster, whether it is installed or not.
local _, QCG = ...
local UI = {}
QCG.UI = UI

-- Game events, one frame for all of the widgets.
local frame, handlers = CreateFrame("Frame"), {}
function UI.RegisterEvent(event, callback)
    if not handlers[event] then
        handlers[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(handlers[event], callback)
end
frame:SetScript("OnEvent", function(_, event, ...)
    for _, callback in ipairs(handlers[event] or {}) do callback(event, ...) end
end)

UI.Util = { GetItemId = function(item) return tonumber(item) or tonumber(tostring(item):match("item:(%d+)")) end }

-- Quartermaster's side windows. We have none, but a window tells them when it closes.
UI.Dock = { HostHiding = function() end }
