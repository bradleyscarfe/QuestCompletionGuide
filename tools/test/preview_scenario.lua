-- What the character is like in the preview: a level 60 with nothing done yet, one stop in.
local key = ...
LEVEL = 60
fire("PLAYER_LEVEL_UP", 60); runTimers()
QCG.db.guideZone = key
if not (frame() and frame():IsShown()) then QCG:ToggleGuide() end
QCG:GuidePlan(key, true); QCG:RefreshGuide()
-- The first action of the first stop with several is done.
for _ = 1, 40 do
    local stop = QCG:CurrentStop()
    if not stop then break end
    if stop.steps[1].errand == "auction" then QCG:LeaveAuction(); stop = QCG:CurrentStop() end
    local n = 0
    for _, x in ipairs(stop.steps) do if not x.optional then n = n + 1 end end
    for _, x in ipairs(stop.steps) do
        if not x.optional and not QCG:StepDone(x) then
            if x.kind == "accept" then LOG[#LOG + 1] = x.qid
            elseif x.fetch then BAGS[x.target.item] = x.target.count
            elseif x.kind == "do" then READY[x.qid] = true
            else for i, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, i) break end end; FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid) end
            fire("QUEST_LOG_UPDATE"); runTimers()
            break
        end
    end
    if n >= 3 then break end
end
QCG:RefreshGuide()
