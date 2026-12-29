"""Line every episode of a season up on its logo card; for each moment before it, how many other episodes show the same picture."""
import json, numpy as np
from pathlib import Path
T=Path("theme_out"); R=[json.loads(l) for l in open(T/"log.txt") if l[0]=="{"]
HZ=4; PRE=68
def load(e):
    a=np.fromfile(T/f"{e['id']}.gray",np.uint8).reshape(-1,36*64).astype(np.float32)
    a-=a.mean(1,keepdims=True); s=np.linalg.norm(a,axis=1); a/=np.maximum(s,1)[:,None]
    return a,s
E=[e for e in R if e["score"]>=.85]
for e in E:
    a,s=load(e); k=round((e["logo"]-e["from"])*HZ)
    e["v"]=np.zeros((PRE*HZ+4*HZ,2304),np.float32); e["flat"]=np.ones(len(e["v"]),bool)
    for i in range(len(e["v"])):
        j=k-PRE*HZ+i
        if 0<=j<len(a): e["v"][i]=a[j]; e["flat"][i]=s[j]<150
def same(x,y,w=3):
    """per moment of x: best likeness to y within +-w frames"""
    n=len(x); b=np.full(n,-1.,np.float32)
    for d in range(-w,w+1):
        i=np.arange(max(0,-d),min(n,n-d)); b[i]=np.maximum(b[i],(x[i]*y[i+d]).sum(1))
    return b
if __name__=="__main__":
    for e in E:
        near=[f for f in E if f is not e and abs(f["season"]-e["season"])<=1]
        m=np.array([same(e["v"],f["v"]) for f in near])
        hit=(m>.93)&~e["flat"]
        e["count"]=hit.sum(0)
        on=e["count"]>=3
        # walk back from the logo; the theme starts where shared pictures stop for 6 s
        i=PRE*HZ; last=i; 
        while i>0:
            i-=1
            if on[i]: last=i
            elif last-i>6*HZ: break
        e["theme"]=round((PRE*HZ-last)/HZ,2)
        cov=on[last:PRE*HZ].mean()
        print(e["season"],e["file"][14:20],e["file"][23:50].ljust(27),"logo",e["logo"],"theme",e["theme"],"shared %d%%"%(100*cov),"".join("#" if on[j:j+HZ].any() else "." for j in range(0,len(on),HZ)))
