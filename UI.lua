-- The Quest One: what the widgets (Widgets/) need from the addon.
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
