import json, cv2, numpy as np, theme as t
HZ,PRE=t.HZ,t.PRE
# title-shot pictures: shared by many episodes, right where the theme opens
fr=[]
for e in t.E:
    a,s=t.load(e); e["a"],e["s"]=a,s
    e["k"]=round((e["logo"]-e["from"])*HZ)
for e in t.R: 
    if "a" not in e: e["a"],e["s"]=t.load(e); e["k"]=None
V=[(e["id"],i) for e in t.E for i in range(max(0,e["k"]-38*HZ),e["k"]-30*HZ) if e["s"][i]>150]
A=np.array([next(x for x in t.E if x["id"]==i)["a"][j] for i,j in V]); I=np.array([v[0] for v in V])
S=A@A.T
n=np.array([len(set(I[S[r]>.92])) for r in range(len(A))])
P=A[n>=8]; PI=I[n>=8]; print("title pictures",len(P),"episodes",len(set(PI)))
out=[]
for e in t.R:
    sim=(e["a"]@P[PI!=e["id"]].T).max(1); sim[e["s"]<150]=0
    logo=e["logo"] if e["score"]>=.85 else None
    lo,hi=(max(0,e["k"]-40*HZ),e["k"]-29*HZ) if logo else (0,len(sim)-8)
    th=.8 if logo else .9
    ks=[i for i in range(lo,hi) if sim[i]>th and (sim[i:i+7]>th).sum()>=(4 if logo else 5)]
    k=ks[0] if ks else None
    e["st"]=k
    out.append(dict(id=e["id"],season=e["season"],ep=e["file"][19:22],name=e["file"][25:-4],logo=logo,score=e["score"],
        start=None if k is None else e["from"]+k/HZ,length=None if k is None or not logo else (e["k"]-k)/HZ))
json.dump(out,open("mb_starts.json","w"),indent=1)
for y in range(2010,2015):
    L=[o["length"] for o in out if o["season"]==y and o["length"]]; print(y,sum(o["season"]==y for o in out),"found",len(L),sorted(L))
print([ (o["season"],o["ep"],o["name"],o["logo"],o["start"]) for o in out if o["start"] is None or o["logo"] is None])
cells=[]
raw={}
for e,o in zip(t.R,out):
    g=np.fromfile(t.T/f"{e['id']}.gray",np.uint8).reshape(-1,36,64)
    k=e["st"] if e["st"] is not None else (e["k"]-34*HZ if e["k"] else 0)
    row=[cv2.resize(g[min(max(k+d,0),len(g)-1)],(128,72)) for d in (-2,-1,0,1,4)]
    c=cv2.cvtColor(np.hstack(row),cv2.COLOR_GRAY2BGR); cv2.line(c,(256,0),(256,72),(0,255,0) if e["st"] is not None else (0,0,255),3)
    cv2.putText(c,f"{o['season']} {o['ep']} {o['length'] or ('nologo' if o['start'] else 'NONE')}",(3,13),0,.45,(0,255,255),1); cells.append(c)
while len(cells)%3: cells.append(np.zeros_like(cells[0]))
R=[np.hstack([np.pad(c,((0,2),(0,8),(0,0))) for c in cells[i:i+3]]) for i in range(0,len(cells),3)]
cv2.imwrite("mb_a.png",np.vstack(R[:16])); cv2.imwrite("mb_b.png",np.vstack(R[16:]))
