"""Decode QuestieDB baked TOC metadata into JSON (one file per entity)."""
import re, base64, cbor2, sys, json, collections, os
toc, metadir, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
def names(entity):
    src=open(os.path.join(metadir,entity.lower()+'Meta.lua'),encoding='utf-8').read()
    blk=src.split('names = {',1)[1].split('}',1)[0]
    return {int(i):n for i,n in re.findall(r"\[(\d+)\]='(\w+)'",blk)}
raw=collections.defaultdict(lambda: collections.defaultdict(dict))
pat=re.compile(r'## X-(Quest|Npc|Object|Item)-(\d+)-(S|\d+)(?:-(\d+))?: (.*)')
chunks={}
lines=open(toc,encoding='utf-8').read().split('\n')
for line in lines:
    m=pat.match(line)
    if m:
        if m[4]: chunks[(m[1],int(m[2]),m[3],int(m[4]))]=m[5]
        else: raw[m[1]][int(m[2])][m[3]]=m[5]
def plain(v):
    if isinstance(v,bytes): return v.decode('utf-8','replace')
    if isinstance(v,list): return [plain(x) for x in v]
    if isinstance(v,dict):
        # CBOR maps with int keys 1..n -> list-like dicts kept as dict with str keys
        return {str(k):plain(x) for k,x in v.items()}
    return v
for ent,rows in raw.items():
    nm=names(ent); out={}; bad=0
    for eid,fields in rows.items():
        rec={}
        for k,v in fields.items():
            cm=re.match(r'^~(\d+)~$',v)
            if cm:
                try: v=''.join(chunks[(ent,eid,k,i)] for i in range(1,int(cm[1])+1))
                except KeyError: bad+=1; continue
            try: d=cbor2.loads(base64.b64decode(v))
            except Exception: bad+=1; continue
            if k=='S':
                if isinstance(d,dict):
                    for fi,val in d.items():
                        if isinstance(fi,int) and fi in nm: rec[nm[fi]]=plain(val)
                elif isinstance(d,list):
                    for fi,val in enumerate(d,1):
                        if val is not None and fi in nm: rec[nm[fi]]=plain(val)
            else:
                rec[nm.get(int(k),k)]=plain(d)
        out[eid]=rec
    json.dump(out,open(os.path.join(outdir,ent+'.json'),'w'),ensure_ascii=False)
    print(ent,len(out),'undecoded',bad)
