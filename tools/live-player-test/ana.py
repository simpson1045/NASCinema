import re,sys
from collections import Counter
L=[(int(l.split(' ',1)[0]),l.strip().split(' ',1)[1]) for l in open("C:/Temp/nascinema-xray/live/trace.txt") if l.strip()]
rnd=go=None; slow={}
for i,(t,e) in enumerate(L):
    if e=='SEEK': rnd='seeking'; go=None
    if e.startswith('ROUND'): rnd=e
    if e.startswith('GO'): go=(t,e)
    if e.startswith('SLOW') and go: slow.setdefault((rnd.split()[-1],go[1]),[]).append(int(e.split()[2]))
    if e.startswith('DROP'):
        near=[f"{a-t:+d} {b}" for a,b in L[max(0,i-60):i+3] if -450<a-t<30 and not re.match(r'(place|remove) (top|bottom|clock|logo|title|hints)',b)]
        print(rnd,e,'at',t,'| since',go and (go[1],t-go[0]),'|',near)
for k,v in slow.items(): print(k,len(v),'max',max(v),sorted(v)[-8:])
