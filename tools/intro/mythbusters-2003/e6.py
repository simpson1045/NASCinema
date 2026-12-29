import json, numpy as np, cv2, contextlib, io, sys
with contextlib.redirect_stdout(io.StringIO()): import e5
by=e5.by; R=e5.R
n=by[(2008,"E10")]; s=int((n["start"]+36)*4)
cv2.imwrite("e6_n.png",np.vstack(e5.e4.fine(n,s,s+48,1,16,"NASA start %s"%n["start"])))
fs={(2003,"E01"):19.25,(2003,"E02"):16.75,(2003,"E03"):24.0,(2006,"E14"):65.0,(2006,"E17"):45.0}
for k,v in fs.items(): by[k]["start"]=v
by[(2005,"E25")]["end"]+=.25
if len(sys.argv)>1: n["end"]=float(sys.argv[1])
P=[dict(id=e["id"],season=e["season"],ep=e["file"][19:22],name=e["file"][25:-4],start=e["start"],end=e["end"],len=round(e["end"]-e["start"],2),kind=e["kind"],now=e["now"] and [e["now"]["start"],e["now"]["end"]]) for e in R]
json.dump(P,open("mb_plan2.json","w"),indent=1)
print(len(P),"missing",[p["ep"] for p in P if p["start"] is None],"len",min(p["len"] for p in P),max(p["len"] for p in P))
for y in range(2003,2009): L=[p["len"] for p in P if p["season"]==y]; print(y,len(L),min(L),np.median(L),max(L))
for p in P:
    if not 28<=p["len"]<=45: print("ODD",p)
N=[p for p in P if p["now"]]; print("replacing",len(N),"starts late by >3 s:",sum(p["now"][0]>p["start"]+3 for p in N),"starts early >1:",[(p["season"],p["ep"],p["now"][0],p["start"]) for p in N if p["now"][0]<p["start"]-1],"ends early >3 s:",sum(p["now"][1]<p["end"]-3 for p in N))
