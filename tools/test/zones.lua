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
-- You walk from step to step: each finished step plans the rest again from there.
-- FIXED=1 keeps the first plan instead, to compare how far each way walks.
local here={1429,42,65}
C_Map.GetBestMapForUnit=function() return here[1] end
C_Map.GetPlayerMapPosition=function() return vec(here[2]/100,here[3]/100) end
local plans=0
do local plan=QCG.GuidePlan
  function QCG:GuidePlan(key,force) if force=="test" or not os.getenv("FIXED") then if force then plans=plans+1 end return plan(self,key,force) end return plan(self,key) end end
for n,key in ipairs(keys) do if n%parts==part then
  LOG,READY,FLAGGED={}, {}, {}
  QCG:Resync() fire("QUEST_LOG_UPDATE") runTimers()
  QCG.db.guideZone=key
  local t0=os.clock()
  local ok,err=pcall(function()
    here={1429,42,65} plans=0 QCG:GuidePlan(key,"test") local plan=os.clock()-t0
    local total=#QCG:GuideSteps()
    local seen,bad={},0
    for _,x in ipairs(QCG:GuideSteps()) do local s=seen[x.qid] or {} seen[x.qid]=s
      if x.kind~="accept" and not s.accept and QCG:Status(x.qid)~="active" then bad=bad+1 end
      if s.turnin then bad=bad+1 end s[x.kind]=true end
    local played,arrow,walked=0,0,0
    while played<900 do
      local stop=QCG:CurrentStop() if not stop then break end
      local x for _,y in ipairs(stop.steps) do if not y.optional and not QCG:StepDone(y) then x=y break end end
      if not x then error("stop with nothing to do") end
      stopText(stop)
      if played%10==0 then QuestCompletionGuideGuide:Show() QCG:RefreshGuide() QCG:UpdateGuideTarget() if x.spot and x.spot.map and not QCG:GetTarget() then arrow=arrow+1 end QuestCompletionGuideGuide:Hide() end
      if x.spot and x.spot.cont then
        local c,a,b=QCG:PlayerWorldPos()
        walked=walked+(QCG:Yards(c,a,b,x.spot.cont,x.spot.north,x.spot.west) or 20000)
        here={x.spot.map,x.spot.x,x.spot.y}
      end
      local st=QCG:Status(x.qid)
      if x.kind=="accept" and st~="available" or x.kind~="accept" and st~="active" then error("not possible yet: "..x.kind.." "..x.qid.." "..st) end
      if x.kind=="accept" then table.insert(LOG,x.qid) elseif x.kind=="do" then READY[x.qid]=true
      else for i,q in ipairs(LOG) do if q==x.qid then table.remove(LOG,i) break end end FLAGGED[x.qid]=true fire("QUEST_TURNED_IN",x.qid) end
      fire("QUEST_LOG_UPDATE") 
      runTimers() played=played+1
      if not QCG:StepDone(x) then error("stuck: "..x.kind.." "..x.qid.." "..QCG:Name(x.qid).." "..QCG:Status(x.qid)) end
    end
    io.write(("R %s %s steps=%d played=%d left=%d bad=%d noarrow=%d plan=%.2f plans=%d walked=%d secs=%.1f\n"):format(key,QCG:GetGroups()[key].name,total,played,#QCG:GuideSteps(),bad,arrow,plan,plans,walked,os.clock()-t0))
  end)
  if not ok then io.write("FAIL ",key," ",tostring(err),"\n") end
end end
io.write("END\n")]]))(part,parts)
