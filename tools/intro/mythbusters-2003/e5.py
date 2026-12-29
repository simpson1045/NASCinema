import json, numpy as np, cv2, contextlib, io, e4
R=e4.R; HZ=4; by=e4.by; e1=e4.e3.e2.e1
o=[]
for k,a,b in (((2003,"E01"),17.5,20),((2003,"E02"),15.5,18),((2003,"E03"),22.5,25),((2006,"E14"),62.5,65.25),((2006,"E17"),43,45.75)): o+=e4.fine(by[k],int(a*4),int(b*4),1,12,str(k))
cv2.imwrite("e5_s.png",np.vstack(o))
man={(2005,"E25"):34.75,(2005,"E26"):52.25,(2006,"E01"):50.75,(2006,"E02"):36.75,(2006,"E05"):49.25,(2003,"E10"):50.25,(2005,"E07"):78.0,(2007,"E01"):44.25,(2008,"E15"):40.75,(2008,"E19"):37.0}
cells=[]
for e in R:
    k=(e["season"],e["file"][19:22]); e["start"]=man.get(k,None if e["st"] is None else e["st"]/HZ)
    if e["kind"]=="?": c0=round((e["start"]+37.5)*HZ); own=e["a"][c0:c0+4]; begin=c0
    else: begin=e["card"]; b=(e["a"]@(e1.old if e["kind"]=="old" else e1.new).T).max(1); best=int(b[begin:begin+24].argmax())+begin; own=np.vstack([e1.old if e["kind"]=="old" else e1.new,e["a"][best:best+1]])
    s=(e["a"]@own.T).max(1); end=begin
    for i in range(begin,min(begin+10*HZ,len(s))):
        if s[i]>.7: 
            if i-end<=6: end=i
            else: break
    e["end"]=(end+1)/HZ
    g=e["g"]; c=cv2.cvtColor(np.hstack([cv2.resize(g[min(j,len(g)-1)],(128,72)) for j in (end-3,end-1,end,end+1,end+2,end+4)]),cv2.COLOR_GRAY2BGR)
    cv2.line(c,(384,0),(384,72),(0,0,255),3); cv2.putText(c,f"{k[0]} {k[1]} {'' if e['start'] is None else e['end']-e['start']}",(3,13),0,.45,(0,255,255),1); cells.append(np.pad(c,((0,2),(0,8),(0,0))))
while len(cells)%3: cells.append(np.zeros_like(cells[0]))
L=[np.hstack(cells[i:i+3]) for i in range(0,len(cells),3)]
for n in range(3): cv2.imwrite(f"e5_{n}.png",np.vstack(L[n*14:n*14+14]))
for y in range(2003,2009): print(y,sorted(round(e["end"]-e["start"],2) for e in R if e["season"]==y and e["start"]))
