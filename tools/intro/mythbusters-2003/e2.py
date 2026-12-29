import numpy as np, cv2, e1
R=e1.R; HZ=4
for e in R:
    o=(e["a"]@e1.old.T).max(1); n=(e["a"]@e1.new.T).max(1); o[e["s"]<150]=0; n[e["s"]<150]=0
    e["kind"]="old" if o.max()>=.85 else "new" if n.max()>=.95 else "?"
    b=o if e["kind"]=="old" else n
    hot=[i for i in range(len(b)) if b[i]>(.85 if e["kind"]!="?" else 2)]
    # the first run of card pictures that contains the best one
    if hot:
        k=int(b.argmax()); 
        while any(j in hot for j in range(k-6,k)): k=min(j for j in range(max(0,k-6),k) if j in hot)
        e["card"]=k
O=[e for e in R if e["kind"]=="old"]; P=44*HZ
def win(e): 
    v=np.zeros((P+8,2304),np.float32); k=e["card"]
    for i in range(P+8):
        j=k-P+i
        if 0<=j<len(e["a"]) and e["s"][j]>150: v[i]=e["a"][j]
    return v
if __name__=="__main__":
    W=[win(e) for e in O]
    def same(x,y,w=4):
        n=len(x); b=np.full(n,-1.,np.float32)
        for d in range(-w,w+1):
            i=np.arange(max(0,-d),min(n,n-d)); b[i]=np.maximum(b[i],(x[i]*y[i+d]).sum(1))
        return b
    for e,x in zip(O,W):
        c=np.sum([same(x,y)>.9 for f,y in zip(O,W) if f is not e],0)
        print(e["season"],e["file"][19:22],"card %.2f"%(e["card"]/HZ),"".join("." if v==0 else str(min(9,v)) for v in [c[j:j+HZ].max() for j in range(0,P+8,HZ)]),e["file"][25:45])
