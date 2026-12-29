import json, numpy as np, cv2, e2, contextlib, io
with contextlib.redirect_stdout(io.StringIO()): import start2
R,HZ=e2.R,4; TP=start2.P
O=e2.O; W=[e2.win(e) for e in O]
def same(x,y,w=4):
    n=len(x); b=np.full(n,-1.,np.float32)
    for d in range(-w,w+1):
        i=np.arange(max(0,-d),min(n,n-d)); b[i]=np.maximum(b[i],(x[i]*y[i+d]).sum(1))
    return b
def diff(e,k): return 9 if k<=0 or k>=len(e["g"]) else float(np.abs(e["g"][k].astype(int)-e["g"][k-1]).mean())
for e,x in zip(O,W):
    c=np.sum([same(x,y)>.9 for f,y in zip(O,W) if f is not e],0)
    ks=[i for i in range(2*HZ,e2.P-15*HZ) if c[i]>=2 and (c[i:i+8]>=2).sum()>=4]
    e["st"]=None
    if ks:
        k=e["card"]-e2.P+ks[0]
        e["st"]=max(range(max(1,k-4),k+2),key=lambda j:diff(e,j))
for e in R:
    if e["kind"]!="new" and e["kind"]!="?": continue
    s=(e["a"]@TP.T).max(1); s[e["s"]<150]=0
    if e["kind"]=="new": lo,hi=max(0,e["card"]-50*HZ),e["card"]-24*HZ
    else: lo,hi=30*HZ,len(s)-8
    ks=[i for i in range(lo,hi) if s[i]>.8 and (s[i:i+7]>.8).sum()>=4]
    e["st"]=None
    if ks: k=ks[0]; e["st"]=max(range(max(1,k-4),k+2),key=lambda j:diff(e,j))
if __name__=="__main__":
    cells=[]
    for e in R:
        k=e["st"]; q=k if k is not None else e.get("card",200)-28*HZ
        gap=None if k is None or "card" not in e else (e["card"]-k)/HZ
        c=cv2.cvtColor(np.hstack([cv2.resize(e["g"][min(max(q+d,0),len(e["g"])-1)],(128,72)) for d in (-2,-1,0,1,4)]),cv2.COLOR_GRAY2BGR)
        cv2.line(c,(256,0),(256,72),(0,255,0) if k is not None else (0,0,255),3)
        cv2.putText(c,f"{e['season']} {e['file'][19:22]} {gap if gap else ('NONE' if k is None else 'nocard')}",(3,13),0,.45,(0,255,255),1)
        cells.append(np.pad(c,((0,2),(0,8),(0,0))))
        print(e["season"],e["file"][19:22],e["kind"],gap,end=" | ")
    while len(cells)%3: cells.append(np.zeros_like(cells[0]))
    L=[np.hstack(cells[i:i+3]) for i in range(0,len(cells),3)]
    for n in range(3): cv2.imwrite(f"e3_{n}.png",np.vstack(L[n*14:n*14+14]))
