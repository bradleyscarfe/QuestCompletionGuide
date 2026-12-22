-- Plays the guide of every zone and dungeon to the end, through game events only. No quest is named
-- here: whatever the guide does has to hold for all of them. Run from the repo's root:
--   for k in 0 1 2 3; do lua5.1 tools/test/zones.lua $k 4 Alliance 60 & done; wait
local part, parts, side, level = tonumber(arg[1]), tonumber(arg[2]), arg[3], tonumber(arg[4])
local src=io.open("tools/test/run.lua"):read("*a")
local i=src:find("\nlocal function fire%(") ; local j=select(2,src:find("runTimers%(%)",i))
src=src:sub(1,j)
if side=="Horde" then src=src:gsub('return "Alliance" end','return "Horde" end',1):gsub('return "Human", "Human", 1','return "Orc", "Orc", 2',1) end
src=src:gsub("LEVEL = 20","LEVEL = "..level,1)
assert(loadstring(src..[[
 
local part, parts = ...
local QCG = ns
if not QuestCompletionGuideGuide or not QuestCompletionGuideGuide:IsShown() then QCG:ToggleGuide() end
local keys={} for k in pairs(QCG:GetGroups()) do keys[#keys+1]=k end table.sort(keys)
-- You walk from step to step. MODE=fixed keeps the first plan, MODE=always plans anew after each stop;
-- without it the guide decides, as in the game. For comparing how far each way walks.
local here={1429,42,65}
C_Map.GetBestMapForUnit=function() return here[1] end
C_Map.GetPlayerMapPosition=function() return vec(here[2]/100,here[3]/100) end
local checks,changes,failures,whys=0,0,0,{}
do local check,mode=QCG.CheckPlan,os.getenv("MODE")
  function QCG:CheckPlan()
    checks=checks+1
    if mode=="fixed" then return end
    if mode=="always" then changes=changes+1 self:GuidePlan(self.db.guideZone,true) return end
    local why=check(self)
    if why then changes=changes+1 why=why:match("^%d+ (yards shorter)") or why:match("^[^:]+") whys[why]=(whys[why] or 0)+1 end
    return why
  end end
for n,key in ipairs(keys) do if n%parts==part then
  LOG,READY,FLAGGED,FAILED={}, {}, {}, {}
  QCG:Resync() fire("QUEST_LOG_UPDATE") runTimers()
  QCG.db.guideZone=key
  local t0=os.clock()
  local ok,err=pcall(function()
    here={1429,42,65} checks,changes=0,0 QCG:GuidePlan(key,true) local plan=os.clock()-t0
    local total=#QCG:GuideSteps()
    local seen,bad={},0
    for _,x in ipairs(QCG:GuideSteps()) do local s=seen[x.qid] or {} seen[x.qid]=s
      if x.kind~="accept" and not s.accept and QCG:Status(x.qid)~="active" then bad=bad+1 end
      if s.turnin then bad=bad+1 end s[x.kind]=true end
    local played,arrow,walked=0,0,0 local last local lostOnce={}
    while played<900 do
      local stop=QCG:CurrentStop() if not stop then break end
      local x for _,y in ipairs(stop.steps) do if not y.optional and not QCG:StepDone(y) then x=y break end end
      if not x then error("stop with nothing to do") end
      -- What was on the way is done before the route goes to another map without its mobs.
      if last and last~=stop and stop.spot.map and stop.spot.map~=last.spot.map then
        for _,y in ipairs(last.steps) do
          if y.optional and y.kind=="do" and QCG:IsInLog(y.qid) and not QCG:StepDone(y) then
            local there=QCG:ObjectiveOverlaps(y.target,stop.spot)
            for _,sp in ipairs(y.target.spots) do there=there or sp.map==stop.spot.map end
            if not there then error("left behind: "..y.qid.." "..QCG:Name(y.qid)) end
          end
        end
      end
      last=stop
      -- One kind of work in a stop: talking, or objectives. What's on the way is extra, last, and still in the plan.
      local talk,aside for _,y in ipairs(stop.steps) do
        local t=y.kind=="turnin" or y.kind=="accept" and not y.starter
        if y.optional then
          aside=true if t then error("talking on the way") end
          if y.kind=="do" and QCG:IsInLog(y.qid) and not QCG:StepDone(y) then
            local kept for _,z in ipairs(QCG:GuideSteps()) do kept=kept or z.qid==y.qid and z.kind=="do" end
            if not kept then error("on the way, but not a step later: "..y.qid) end
          end
        else
          if y.extra and y.kind=="accept" then
            for _,other in ipairs(QCG:Get(y.qid,"excl") or {}) do
              for _,z in ipairs(QCG:GuideSteps()) do if z.qid==other then error("an extra quest that closes a planned one: "..y.qid) end end
            end
          end
          if aside then error("a step after what's on the way") end
          if talk~=nil and talk~=t then error("talking and objectives in one stop") end
          talk=t
        end
      end
      stopText(stop,true)
      -- Whoever the step is about can be targeted from its lines.
      local on={} for _,l in ipairs(QCG:StopLines(stop,true)) do for _,name in ipairs(l.names or {}) do on[name]=true end end
      if x.kind~="do" and not x.starter and x.spot and x.spot.label and x.spot.label~="?" and not on[x.spot.label] then
        local kind=x.kind=="accept" and (x.giver or (QCG:StarterOf(x.qid))) or x.kind=="turnin" and select(6,QCG:EnderOf(x.qid))
        if kind=="npc" then error("nobody to target for "..x.kind.." "..x.qid) end
      end
      for _,e in ipairs(QCG:StopItems(stop)) do if QCG:ItemCount(e.item)==0 then error("an item you don't have") end end
      if played%10==0 then QuestCompletionGuideGuide:Show() QCG:RefreshGuide() QCG:UpdateGuideTarget() if x.spot and x.spot.map and not QCG:GetTarget() then arrow=arrow+1 end QuestCompletionGuideGuide:Hide() end
      if x.spot and x.spot.cont then
        local c,a,b=QCG:PlayerWorldPos()
        walked=walked+(QCG:Yards(c,a,b,x.spot.cont,x.spot.north,x.spot.west) or 20000)
        here={x.spot.map,x.spot.x,x.spot.y}
      end
      local st=QCG:Status(x.qid)
      if x.kind=="accept" and st~="available" or x.kind~="accept" and st~="active" then error("not possible yet: "..x.kind.." "..x.qid.." "..st) end
      -- Now and then a quest fails: the guide must have it taken again, and say to abandon it first.
      local fails=x.kind=="do" and not lostOnce[x.qid] and played%5==0 and not os.getenv("MODE")
      if fails then
        lostOnce[x.qid]=true FAILED[x.qid]=true fire("QUEST_LOG_UPDATE") runTimers()
        local again for _,y in ipairs(QCG:GuideSteps()) do
          if y.qid==x.qid then again=y.kind break end end
        if again~="accept" then error("failed, but not taken again: "..x.qid.." "..tostring(again)) end
        if QCG:IsInLog(x.qid) or QCG:StepDone(x) then error("failed, but still going: "..x.qid) end
        failures=failures+1
      end
      if FAILED[x.qid] and x.kind=="accept" then
        if not stopText(stop,true):find("Abandon ") then error("not told to abandon "..x.qid) end
        FAILED[x.qid]=nil for i,q in ipairs(LOG) do if q==x.qid then table.remove(LOG,i) break end end
      end
      if fails then -- nothing gained
      elseif x.kind=="accept" then table.insert(LOG,x.qid) elseif x.kind=="do" then READY[x.qid]=true
      else for i,q in ipairs(LOG) do if q==x.qid then table.remove(LOG,i) break end end FLAGGED[x.qid]=true fire("QUEST_TURNED_IN",x.qid) end
      fire("QUEST_LOG_UPDATE") 
      runTimers() played=played+1
      if not fails and not QCG:StepDone(x) then error("stuck: "..x.kind.." "..x.qid.." "..QCG:Name(x.qid).." "..QCG:Status(x.qid)) end
    end
    io.write(("R %s %s steps=%d played=%d left=%d bad=%d noarrow=%d plan=%.2f checks=%d changes=%d walked=%d secs=%.1f\n"):format(key,QCG:GetGroups()[key].name,total,played,#QCG:GuideSteps(),bad,arrow,plan,checks,changes,walked,os.clock()-t0))
  end)
  if not ok then io.write("FAIL ",key," ",tostring(err),"\n") end
end end
for why,n in pairs(whys) do io.write("WHY ",why," = ",n,"\n") end
io.write("FAILED ON PURPOSE ",failures,"\n") io.write("END\n")]]))(part,parts)
