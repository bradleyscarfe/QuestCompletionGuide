-- Plays the guide of every zone and dungeon to the end, through game events only. No quest is named
-- here: whatever the guide does has to hold for all of them. Run from the repo's root:
--   for k in 0 1 2 3; do lua5.1 tools/test/zones.lua $k 4 Alliance 60 & done; wait
-- CLASS=9 plays a warlock; KEY=m1429 one zone; OFFSET=1 or 2 takes other sides of the choices.
local part, parts, side, level = tonumber(arg[1]), tonumber(arg[2]), arg[3], tonumber(arg[4])
local src=io.open("tools/test/run.lua"):read("*a")
local i=src:find("\nlocal function fire%(") ; local j=select(2,src:find("runTimers%(%)",i))
src=src:sub(1,j)
if side=="Horde" then src=src:gsub('return "Alliance" end','return "Horde" end',1):gsub('return "Human", "Human", 1','return "Orc", "Orc", 2',1) end
src=src:gsub("LEVEL = 20","LEVEL = "..level,1)
if os.getenv("CLASS") then src=src:gsub('"Warrior", "WARRIOR", 1','"Class", "CLASS", '..os.getenv("CLASS"),1) end -- 2 paladin, 3 hunter, ... 11 druid
assert(loadstring(src..[[
 
local part, parts = ...
local QCG = ns
QCG.THINK_ROUNDS=false -- looking for better routes in the background takes longer than playing them
if not QuestCompletionGuideGuide or not QuestCompletionGuideGuide:IsShown() then QCG:ToggleGuide() end
local besides=not (os.getenv("MODE") or os.getenv("QUESTS")) QCG.db.options.complete.places,QCG.db.options.complete.rares=besides,besides -- QUESTS=1: only quests
local keys={} for k in pairs(QCG:GetGroups()) do keys[#keys+1]=k end table.sort(keys)
-- You walk from step to step. MODE=fixed keeps the first plan, MODE=always plans anew after each stop;
-- without it the guide decides, as in the game. For comparing how far each way walks.
local here={1429,42,65}
C_Map.GetBestMapForUnit=function() return here[1] end
C_Map.GetPlayerMapPosition=function() return vec(here[2]/100,here[3]/100) end
local checks,changes,failures,whys=0,0,0,{}
-- What each quest closes, straight from the data: taking one must never lose another that can still be
-- done, unless it is one of a choice the guide shows.
local shutsEnd={} -- what is gone once a quest is handed in
local F,shuts,offered,switched,elsewhere=QCG.QuestFields,{},tonumber(os.getenv("OFFSET") or 0),0,0
for qid,q in pairs(QCG.Quests) do
  local function by(c) shuts[c]=shuts[c] or {} shuts[c][#shuts[c]+1]=qid end
  for _,c in ipairs(q[F.excl] or {}) do by(c) end
  local function byEnd(c) if c~=qid and not QCG:HasFlag(qid,QCG.FLAG.REPEATABLE) then shutsEnd[c]=shutsEnd[c] or {} shutsEnd[c][#shutsEnd[c]+1]=qid end end
  for _,c in ipairs(q[F.lock_by] or {}) do byEnd(c) if c~=q[F.after] and c~=q[F.parent] then by(c) end end
  if q[F.parent] then byEnd(q[F.parent]) end
  if q[F.bc_for] then by(q[F.bc_for]) end
end
-- Whether a quest is only got to through one of the quests in a list: further along that branch.
local function through(qid,list,depth)
  local q=QCG.Quests[qid] if not q or depth>12 then return false end
  if list[qid] then return true end
  for _,p in ipairs(q[F.pre_all] or {}) do if through(p,list,depth+1) then return true end end
  local any=q[F.pre_any] or {} for _,p in ipairs(any) do if not through(p,list,depth+1) then return false end end
  return #any>0
end
local function planned(kind,qid) for _,x in ipairs(QCG:GuideSteps()) do if x.qid==qid and (not kind or x.kind==kind) then return true end end return false end
do local check,mode=QCG.CheckPlan,os.getenv("MODE")
  function QCG:CheckPlan()
    checks=checks+1
    if mode=="fixed" then return end
    if mode=="always" then changes=changes+1 self:GuidePlan(self.db.guideZone,true) return end
    local why=check(self)
    if why then changes=changes+1 why=why:match("^%d+ (yards better)") or why:match("^[^:]+") whys[why]=(whys[why] or 0)+1 end
    return why
  end end
for n,key in ipairs(keys) do if n%parts==part and (not os.getenv("KEY") or os.getenv("KEY")==key) then
  LOG,READY,FLAGGED,FAILED={}, {}, {}, {} QCG.db.picks=nil QCG.db.refused=nil QCG.db.skipped=nil
  QCG:Resync() fire("QUEST_LOG_UPDATE") runTimers()
  QCG.db.guideZone=key
  local t0=os.clock()
  local ok,err=pcall(function()
    here={1429,42,65} checks,changes=0,0 QCG:GuidePlan(key,true) local plan=os.clock()-t0
    local total=#QCG:GuideSteps()
    local seen,bad={},0
    for _,x in ipairs(QCG:GuideSteps()) do local s=seen[x.qid] or {} seen[x.qid]=s
      if x.fetch and (s.accept or not QCG:FetchLeft(x.qid)) or x.kind=="accept" and QCG:FetchLeft(x.qid) and not s["do"] then bad=bad+1 end
      if x.kind~="accept" and not x.fetch and not s.accept and QCG:Status(x.qid)~="active" then bad=bad+1 end
      if s.turnin then bad=bad+1 end s[x.kind]=true end
    local played,arrow,walked=0,0,0 local last local lostOnce={}
    while played<900 do
      local stop=QCG:CurrentStop()
      -- Places to discover and rares to look for, done as the guide has them.
      for _=1,200 do local e for _,y in ipairs(stop and stop.steps or {}) do if not e and not y.optional and not QCG:StepDone(y) then e=y end end if not (e and e.errand) then break end
        local c,a,b=QCG:PlayerWorldPos() walked=walked+(QCG:Yards(c,a,b,e.spot.cont,e.spot.north,e.spot.west) or 20000)
        here={e.spot.map,e.spot.x,e.spot.y} errands=(errands or 0)+1
        if e.errand=="auction" then fire("AUCTION_HOUSE_CLOSED") bought=(bought or 0)+1
        elseif e.errand=="place" then EXPLORED[e.qid:match("^place(.*)$")]=true NOW=NOW+3 fire("MAP_EXPLORATION_UPDATED")
        elseif e.errand=="flight" then fire("UI_INFO_MESSAGE",1,ERR_NEWTAXIPATH) learned=(learned or 0)+1
        else QCG:CheckErrands() NOW=NOW+2 QCG:CheckErrands() end
        runTimers() stop=QCG:CurrentStop() if _==200 then error("stuck at "..QCG:Name(e.qid)) end end
      if not stop then break end
      local x for _,y in ipairs(stop.steps) do if not y.optional and not QCG:StepDone(y) then x=y break end end
      if not x then error("stop with nothing to do") end
      for _,y in ipairs(stop.steps) do if not y.optional and y~=stop.steps[1] and not QCG.SameAction(stop.steps[1],y) then
        error("two things in one step: "..stop.steps[1].kind.." "..QCG:Name(stop.steps[1].qid).." and "..y.kind.." "..QCG:Name(y.qid)) end end
      if x.spot and x.spot.label and x.kind~="do" then for id,n in pairs(QCG.Npcs) do if n[1]==x.spot.label and (n[4]=="A" or n[4]=="H") and not QCG:CanMeet(id) then
        for _,f in ipairs({"st_npc","en_npc"}) do local ids,mine,ok=QCG:Get(x.qid,f) or {} for _,i in ipairs(ids) do mine=mine or i==id ok=ok or QCG:CanMeet(i) end
          if (x.kind=="accept")==(f=="st_npc") and mine and ok and not (function() for _,i in ipairs(ids) do if QCG:CanMeet(i) and QCG:NpcName(i)==n[1] then return true end end end)() then error("sent to the other side's "..n[1].." for "..x.qid) end end end end end
      -- What was on the way is done before the route goes to another map without its mobs.
      if last and last~=stop and stop.spot.map and stop.spot.map~=last.spot.map then
        for _,y in ipairs(last.steps) do
          if y.optional and y.kind=="do" and QCG:IsInLog(y.qid) and not QCG:IsSkipped(y.qid) and not QCG:StepDone(y) then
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
            if "m"..y.spot.map~=key then error("a quest of another zone, while passing through: "..y.qid) end
            for _,other in ipairs(shuts[y.qid] or {}) do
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
      if (x.kind=="accept" or x.fetch) and st~="available" or x.kind~="accept" and not x.fetch and st~="active" then error("not possible yet: "..x.kind.." "..x.qid.." "..st) end
      if x.kind=="accept" and QCG:FetchLeft(x.qid) then error("not offered without its item: "..x.qid) end
      local took=x.qid
      if x.kind=="turnin" then
        for _,v in ipairs(shutsEnd[x.qid] or {}) do
          local rival for _,id in ipairs(QCG:RivalsOf(v)) do rival=rival or id==x.qid end
          if not rival and QCG:CanStillDo(v) and not (QCG:IsInLog(v) and QCG:Get(v,"parent")~=x.qid) then
            error("handing in "..x.qid.." loses "..v.." "..QCG:Name(v)) end
        end
      end
      if x.kind=="accept" and not FAILED[x.qid] then
        local ids,shown=QCG:ChoicesOf(x.qid),{}
        for _,l in ipairs(QCG:StopLines(stop,true)) do if l.choice then shown[l.choice]=true end end
        for _,id in ipairs(ids or {}) do if not shown[id] then error("a choice not shown: "..id.." for "..x.qid) end end
        local names={} for id in pairs(shown) do names[QCG:Name(id)]=true end names[QCG:Name(x.qid)]=true
        for _,v in ipairs(shuts[x.qid] or {}) do
          if v~=x.qid and not through(v,shown,0) and not QCG:HasFlag(v,QCG.FLAG.REPEATABLE) and not names[QCG:Name(v)] and QCG:CanStillDo(v) and not QCG:IsInLog(v)
            and not (QCG:Get(v,"after")==x.qid or QCG:Get(v,"parent")==x.qid or (function() for _,f in ipairs(QCG:FinishBefore(x.qid)) do if f==v then return true end end end)()) then error("taking "..x.qid.." loses "..v.." "..QCG:Name(v)) end
          if v~=x.qid and not shown[v] and QCG:Get(v,"bc_for")==x.qid and QCG:CanStillDo(v) then error("taking "..x.qid.." skips the breadcrumb "..v) end
        end
        if ids then offered=offered+1
          local other for _,id in ipairs(ids) do if id~=x.qid and QCG:Status(id)=="available" then other=id end end
          if other and offered%3==1 then -- pick another one in the window
            QCG:PickQuest(other,key) QCG:GuidePlan(key,true) switched=switched+1
            if not planned("accept",other) then error("picked, but not in the guide: "..other) end
            if planned(nil,x.qid) then error("another was picked, but still in the guide: "..x.qid) end
            local st2=QCG:CurrentStop() x=nil
            for _,y in ipairs(st2.steps) do if not y.optional and not QCG:StepDone(y) then x=y break end end
            stop,last,took=st2,st2,x.qid
            if x.spot and x.spot.x then here={x.spot.map,x.spot.x,x.spot.y} end
            if QCG:Status(x.qid)~=(x.kind=="accept" and "available" or "active") then error("not possible after picking: "..x.kind.." "..x.qid) end
            if x.kind=="accept" and x.qid~=other then goto_next=true end
          elseif other and offered%3==2 then took=other elsewhere=elsewhere+1 end -- take another one in the game, without telling the guide
        end
      end
      -- Now and then the giver turns out not to offer it: the guide must go on without it.
      local npc=x and x.kind=="accept" and not x.starter and (x.giver or QCG:StarterOf(x.qid))=="npc" and select(2,QCG:StarterOf(x.qid))
      NOW=NOW+100
      if npc and not goto_next and took==x.qid and not FAILED[x.qid] and played%13==7 and not os.getenv("MODE") then
        TALKING,OFFERED=npc,{} fire("GOSSIP_SHOW") runTimers() TALKING=nil
        if QCG:Status(x.qid)~="needs" then error("not offered, but "..QCG:Status(x.qid)..": "..x.qid) end
        QCG:CurrentStop()
        if planned(nil,x.qid) then error("not offered, but still in the guide: "..x.qid) end
        refused=(refused or 0)+1 goto_next=true
      end
      -- Now and then you skip an elite or group quest with its button.
      if not goto_next and played%4==1 and not os.getenv("MODE") then
        for _,l in ipairs(QCG:StopLines(stop,true)) do if l.skip then
          QCG.SkipInGuide(l.skip) local now=QCG:CurrentStop()
          if planned(nil,l.skip) then error("skipped, but still in the guide: "..l.skip) end
          for _,y in ipairs(now and now.steps or {}) do if y.qid==l.skip then error("skipped, but still in the step: "..l.skip) end end
          skippedAll=(skippedAll or 0)+1 goto_next=true break
        end end
      end
      -- What is on the way is under the step, and not listed again after it.
      if played%7==3 then
        local shown=QuestCompletionGuideGuide and QuestCompletionGuideGuide:IsShown() if not shown then QCG:ToggleGuide() end
        QCG:RefreshGuide() local seen={}
        for _,r in ipairs(QCG.guideRows) do local y=r.line and not r.line.giver and not r.line.skip and not r.line.choice and r.line.x
          if y and y.kind then local k=y.kind..y.qid..(y.target and y.target.label..(y.target.ents and y.target.ents[1] and y.target.ents[1][2] or "") or "")
            if seen[k] and seen[k]~=r.section then error("listed twice: "..y.kind.." "..QCG:Name(y.qid)) end seen[k]=r.section end end
        -- What is done is gone, except in a section with more to kill, loot or gather for.
        for _,r in ipairs(QCG.guideRows) do if r.line and r.line.done then local left=0
          for _,l in ipairs(r.section.lines) do if l.x and l.x.kind=="do" and not l.done then left=left+1 end end
          if r.line.giver or not r.line.x or r.line.x.kind~="do" or left==0 then error("done, but still shown: "..r.line.text) end end end
        -- A section is one thing: talking, or objectives to kill, loot or gather for, or one other thing.
        for _,r in ipairs(QCG.guideRows) do if r.last then local a
          for _,l in ipairs(r.section.lines) do local y=not l.giver and not l.skip and l.x and l.x.kind and l.x
            if y then a=a or y if y~=a and not QCG.SameAction(a,y) then error("two things in one section: "..QCG:Name(a.qid).." and "..QCG:Name(y.qid)) end end end end end
        -- Of a talk only the next line is highlighted; what is on the way is too.
        local lit,talk=0,stop.steps[1].kind=="turnin" or stop.steps[1].kind=="accept" and not stop.steps[1].starter
        for _,r in ipairs(QCG.guideRows) do if r.line and r.active then
          if not r.section.current or r.line.done and not (r.line.x and r.line.x.optional) then error("highlighted, but not to do now") end
          if r.line.x and not r.line.x.optional and not r.line.choice or r.line.leg then lit=lit+1 end end end
        if (talk or #QCG:TravelNow()>0) and lit>1 or not talk and #QCG:TravelNow()==0 and lit==0 then error("highlighted lines: "..lit) end
        if not shown then QCG:ToggleGuide() end twice=(twice or 0)+1
      end
      -- And any step at all with the button in the header.
      if not goto_next and played%23==9 and not os.getenv("MODE") then
        local gone={} for _,y in ipairs(stop.steps) do if not y.optional and not QCG:StepDone(y) then gone[y.qid]=true end end
        if #QCG:TravelNow()>0 then QCG:SkipStep() if QCG:CurrentStop()~=stop or #QCG:TravelNow()>0 then error("the trip isn't skipped") end end
        QCG:SkipStep() local now=QCG:CurrentStop()
        for q in pairs(gone) do if planned(nil,q) then error("skipped step, still in the guide: "..q) end
          for _,y in ipairs(now and now.steps or {}) do if y.qid==q then error("skipped step, still in the step: "..q) end end end
        stepsSkipped=(stepsSkipped or 0)+1 goto_next=true
      end
      if x and x.errand then goto_next=true end -- done as the others are, at the start of the next turn
      if goto_next then goto_next=nil played=played+1 else
      -- Now and then a quest fails: the guide must have it taken again, and say to abandon it first.
      local waits for _,b in ipairs(QCG:FinishBefore(x.qid)) do waits=waits or QCG:IsSkipped(b) end -- it can't be done any more then
      local fails=x.kind=="do" and not waits and not x.fetch and not lostOnce[x.qid] and played%5==0 and not os.getenv("MODE")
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
      elseif x.kind=="accept" then table.insert(LOG,took) elseif x.fetch then BAGS[x.target.item]=x.target.count fire("BAG_UPDATE_DELAYED") fetched=(fetched or 0)+1 elseif x.kind=="do" then READY[x.qid]=true
      else for i,q in ipairs(LOG) do if q==x.qid then table.remove(LOG,i) break end end FLAGGED[x.qid]=true fire("QUEST_TURNED_IN",x.qid) end
      fire("QUEST_LOG_UPDATE") 
      runTimers() played=played+1
      if not fails and not QCG:StepDone(x) then error("stuck: "..x.kind.." "..x.qid.." "..QCG:Name(x.qid).." "..QCG:Status(x.qid)) end
      if took~=x.qid and not planned("turnin",took) and not QCG:IsInLog(took) then error("taken in the game, but not in the guide: "..took) end
      end
    end
    -- Nothing that can be done now is left over in the zone.
    for _,q in ipairs(QCG:GetGroups()[key].quests) do
      local first=QCG:HeldBy(q)
      if QCG:IsSkipped(q) then
      elseif first and QCG:IsSkipped(first) then waiting=(waiting or 0)+1
      elseif played<900 and QCG:CategoryShown(q) then
        local s,why=QCG:Status(q) if s=="available" then io.write("LEFT ",q," ",QCG:Name(q),"\n") elseif QCG:HeldBy(q) and s=="locked" then io.write("HELD ",q," ",QCG:Name(q),": ",why,"\n") end
      end
    end
    io.write(("R %s %s steps=%d played=%d left=%d bad=%d noarrow=%d plan=%.2f checks=%d changes=%d walked=%d secs=%.1f\n"):format(key,QCG:GetGroups()[key].name,total,played,#QCG:GuideSteps(),bad,arrow,plan,checks,changes,walked,os.clock()-t0))
  end)
  if not ok then io.write("FAIL ",key," ",tostring(err),"\n") end
end end
for why,n in pairs(whys) do io.write("WHY ",why," = ",n,"\n") end
io.write("ERRANDS ",errands or 0,"\n") io.write("FLIGHT PATHS ",learned or 0,"\n") io.write("AUCTION HOUSES ",bought or 0,"\n") io.write("FETCHED FIRST ",fetched or 0,"\n") io.write("CHOICES ",offered,", picked another ",switched,", took another ",elsewhere,"\n") io.write("NOT OFFERED ",refused or 0,"\n") io.write("LISTS CHECKED ",twice or 0,"\n") io.write("STEPS SKIPPED ",stepsSkipped or 0,"\n") io.write("SKIPPED ",skippedAll or 0,", waiting on a skipped one ",waiting or 0,"\n") io.write("FAILED ON PURPOSE ",failures,"\n") io.write("END\n")]]))(part,parts)
