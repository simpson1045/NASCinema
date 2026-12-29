import json, cv2, numpy as np, theme as t
o=json.load(open("mb_starts.json")); HZ=4
fix={5290:85.0-35.25,5295:85.5-34.75}; earlier={(2010,"E05"):.25,(2010,"E10"):.25,(2010,"E13"):.25,(2014,"E07"):.5}
cells=[]; done=[]
for e,x in zip(t.R,o):
    x["start"]=fix.get(x["id"],x["start"])
    if x["start"] is None: continue
    x["start"]-=earlier.get((x["season"],x["ep"]),0)
    a,s=t.load(e); g=np.fromfile(t.T/f"{e['id']}.gray",np.uint8).reshape(-1,36,64)
    k=round((x["start"]-e["from"])*HZ); C=a[k+int(35.5*HZ):k+int(36.75*HZ)+1]
    w=range(k+33*HZ,min(k+45*HZ,len(a)))
    good=[i for i in w if (C@a[i]).max()>.75]
    end=good[0]
    for i in good:                      # the card, allowing its short flashes
        if i-end<=5: end=i
        else: break
    x["end"]=e["from"]+(end+1)/HZ; x["len"]=round(x["end"]-x["start"],2); x["cut"]=end+1<len(a)
    done.append(x)
    row=[cv2.resize(g[min(max(j,0),len(g)-1)],(128,72)) for j in (k-1,k,end-1,end,end+1,end+3)]
    c=cv2.cvtColor(np.hstack(row),cv2.COLOR_GRAY2BGR); cv2.line(c,(128,0),(128,72),(0,255,0),3); cv2.line(c,(512,0),(512,72),(0,0,255),3)
    cv2.putText(c,f"{x['season']} {x['ep']} {x['len']}",(3,13),0,.45,(0,255,255),1); cells.append(c)
json.dump(done,open("mb_final.json","w"),indent=1)
for y in range(2010,2015): print(y,sorted(d["len"] for d in done if d["season"]==y))
print("no cut seen:",[(d["season"],d["ep"]) for d in done if not d["cut"]])
cells=[np.pad(c,((0,2),(0,8),(0,0))) for c in cells]
while len(cells)%3: cells.append(np.zeros_like(cells[0]))
R=[np.hstack(cells[i:i+3]) for i in range(0,len(cells),3)]
cv2.imwrite("mb_c.png",np.vstack(R[:15])); cv2.imwrite("mb_d.png",np.vstack(R[15:]))
