import numpy as np, cv2, contextlib, io
with contextlib.redirect_stdout(io.StringIO()): import e3
R=e3.R; HZ=4; by={(e["season"],e["file"][19:22]):e for e in R}
def fine(e,a,b,step=1,per=16,tag=""):
    c=[cv2.putText(cv2.resize(e["g"][min(max(k,0),len(e["g"])-1)],(118,66)),f"{k/HZ:.2f}",(2,12),0,.42,255,1) for k in range(a,b,step)]
    while len(c)%per: c.append(np.zeros((66,118),np.uint8))
    L=[np.hstack(c[i:i+per]) for i in range(0,len(c),per)]
    h=np.zeros((18,L[0].shape[1]),np.uint8); cv2.putText(h,tag,(4,14),0,.5,255,1); return [h]+L
o=[]
for k in ((2005,"E25"),(2005,"E26"),(2006,"E01"),(2006,"E02"),(2006,"E05"),(2006,"E14"),(2006,"E17")):
    e=by[k]; o+=fine(e,e["card"]-37*HZ,e["card"]-29*HZ,1,16,f"{k} card {e['card']/HZ}")
cv2.imwrite("e4_a.png",np.vstack(o)); o=[]
for k in ((2003,"E10"),(2005,"E07"),(2007,"E01"),(2008,"E15"),(2008,"E19")):
    e=by[k]; o+=fine(e,e["st"]-8,e["st"]+8,1,16,str(k))
cv2.imwrite("e4_b.png",np.vstack(o))
def sheet(e,a,b):
    im=cv2.imread(str(e3.e2.e1.T/f"{e['id']}.jpg")); r=[]
    for s in range(a,b):
        y,x=divmod(s,10); c=im[y*108:y*108+108,x*192:x*192+192].copy(); cv2.putText(c,str(s),(4,14),0,.45,(0,255,255),1); r.append(c)
    while len(r)%12: r.append(np.zeros_like(r[0]))
    return [np.hstack(r[i:i+12]) for i in range(0,len(r),12)]
o=[]
for k in ("E01","E02","E03"): o+=sheet(by[(2003,k)],8,56)
cv2.imwrite("e4_c.png",np.vstack(o))
