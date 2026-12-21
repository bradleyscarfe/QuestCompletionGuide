"""Run ATT's Forever (Camelot) category files in a stub Lua env and dump every quest with context."""
import lupa, json, sys, os, glob
d=sys.argv[1]; out=sys.argv[2]
lua=lupa.LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
local any
any = setmetatable({}, {__index=function() return any end, __call=function() return any end})
_ATT = {handlers={}}
local mt = {__index=function(t,k)
  if type(k)=="string" and k:sub(1,6)=="Create" then
    local kind=k:sub(7)
    local f=function(...)
      local args={...}; local t2=nil; local id=nil; local nums={}
      for i=1,select('#',...) do local a=args[i]
        if type(a)=="table" and a~=any and t2==nil then t2=a elseif type(a)=="number" then table.insert(nums,a) end end
      t2=t2 or {}; id=nums[#nums] or nums[1]
      if kind=="ItemSource" then kind2="Item" else kind2=kind end
      t2.__kind=kind2; t2.__id=id; return t2 end
    rawset(t,k,f); return f
  end
  return any
end}
setmetatable(_ATT, mt)
function _ATT.AddEventHandler(ev, fn) table.insert(_ATT.handlers, fn) end
''')
att=lua.globals()._ATT
cats=lua.table()
for f in sorted(glob.glob(os.path.join(d,'*.lua'))):
    src=open(f,encoding='utf-8').read().replace('local g=t.g for','local g=t.g or {} for')
    try:
        fn=lua.execute('return function(...) '+'\n'+src+'\nend')
        fn('AllTheThings',att)
    except Exception as e:
        print('ERR',os.path.basename(f),str(e)[:200])
h=att.handlers
for i in range(1,len(h)+1):
    try: h[i](cats)
    except Exception as e: print('handler err',str(e)[:200])
quests={}
def tolist(t):
    if t is None: return None
    if lupa.lua_type(t)!='table': return t
    keys=list(t.keys())
    if all(isinstance(k,int) for k in keys) and keys==list(range(1,len(keys)+1)):
        return [tolist(t[k]) for k in keys]
    return {str(k):tolist(v) for k,v in t.items() if k!='g'}
SCAL=('altQuests','isBreadcrumb','sourceQuests','providers','qis','cost','lc','nextQuests','u','qgs','crs','coords','lvl','races','r','c','classes','requireSkill','learnedAt','repeatable','isDaily','isWeekly','minReputation','maxReputation','maps','description','isLimited','sourceAchievements','timeline','awp','rwp','e','pvp','inGroupWith')
seen=set()
def walk(t,path):
    if lupa.lua_type(t)!='table' or id(t) in seen: return
    kind=t['__kind']; tid=t['__id']
    label=None
    if kind in ('Map','Header','CustomHeader','Profession','NPC','Object','Faction'):
        label=f"{kind}:{tid}"
    np=path+[label] if label else path
    if kind=='Quest' and tid is not None:
        rec={k:tolist(t[k]) for k in SCAL if t[k] is not None}
        rewards=[]
        g=t['g']
        if g is not None:
            for k in g:
                c=g[k]
                if lupa.lua_type(c)=='table' and c['__kind']=='Item': rewards.append(c['__id'])
        if rewards: rec['rewardItems']=rewards
        rec['path']=np
        quests.setdefault(int(tid),[]).append(rec)
    g=t['g']
    if g is not None:
        for k in g: walk(g[k],np)
    for k,v in t.items():
        if k not in ('g',) and lupa.lua_type(v)=='table' and v['__kind'] is not None: walk(v,np)
for k in cats: 
    v=cats[k]
    if lupa.lua_type(v)=='table':
        if v['__kind']: walk(v,[f'cat:{k}'])
        else:
            for kk in v: walk(v[kk],[f'cat:{k}'])
json.dump(quests,open(out,'w'))
print('quests',len(quests))
