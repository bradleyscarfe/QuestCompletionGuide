import re,json,sys
src='\n'.join(open(f,encoding='utf-8').read().replace('\r','') for f in sys.argv[1:-1])
out={}
# split into top-level tables
for m in re.finditer(r'^(qc\w+) ?= ?\{\n(.*?)^\}',src,re.S|re.M):
    name,body=m[1],m[2]
    t={}
    for line in body.split('\n'):
        mm=re.match(r'\[(-?\d+)\] ?= ?(.*?),?$',line.strip())
        if not mm: continue
        v=mm[2]
        if v.startswith('{'):
            # simple lua array -> json
            v=v.rstrip(',')
            js=re.sub(r'\bnil\b','null',v).replace('{','[').replace('}',']')
            try: v=json.loads(js)
            except Exception: pass
        else:
            try: v=json.loads(v)
            except Exception: pass
        t[mm[1]]=v
    out[name]=t
json.dump(out,open(sys.argv[-1],'w'),ensure_ascii=False)
print({k:len(v) for k,v in out.items()})
