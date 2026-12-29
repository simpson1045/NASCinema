"""2003-2008: find the logo card (both kinds) and the pictures many episodes share before it."""
import json, cv2, numpy as np
from pathlib import Path
T=Path("theme2_out"); R=[json.loads(l) for l in open(T/"log.txt") if l[0]=="{"]; HZ=4
def load(i):
    g=np.fromfile(T/f"{i}.gray",np.uint8).reshape(-1,36,64); a=g.reshape(-1,2304).astype(np.float32)
    a=a-a.mean(1,keepdims=True); s=np.linalg.norm(a,axis=1); return g,a/np.maximum(s,1)[:,None],s
for e in R: e["g"],e["a"],e["s"]=load(e["id"])
def at(i,sec): return next(x for x in R if x["id"]==i)["a"][round(sec*HZ)]
old=np.array([at(5149,82),at(5156,72),at(5164,72),at(5200,78),at(5214,102),at(5143,52)]); new=np.array([at(5239,92),at(5249,116),at(5259,84)])
if __name__=="__main__":
    for e in R:
        o=(e["a"]@old.T).max(1); n=(e["a"]@new.T).max(1); o[e["s"]<150]=0; n[e["s"]<150]=0
        e["old"]=(round(float(o.max()),2),int(o.argmax())/HZ); e["new"]=(round(float(n.max()),2),int(n.argmax())/HZ)
        now=e["now"] and (e["now"]["start"],e["now"]["end"])
        print(e["season"],e["file"][19:22],e["id"],"old",e["old"],"new",e["new"],"now",now,e["file"][25:50])
