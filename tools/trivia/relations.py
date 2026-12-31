"""Who in a season is married or related: python relations.py http://SERVER:8400 FIRST_FILE LAST_FILE"""
import json, os, sys, urllib.request as u, urllib.parse as p
# NASCINEMA_TOKEN: a sign-in for scripts (python manage_users.py token NAME, on the server).
_op = u.build_opener(); _op.addheaders = [("Authorization", "Bearer " + os.environ.get("NASCINEMA_TOKEN", ""))]
u.install_opener(_op)
B=sys.argv[1].rstrip("/"); ids={}; ep={}
for f in range(int(sys.argv[2]),int(sys.argv[3])+1):
    j=json.load(u.urlopen(f"{B}/api/player-info/{f}",timeout=60)); ep[f]=(j["line"].split()[-1],j["title"],{c["id"]:c for c in j["cast"]})
    for c in j["cast"]: ids[c["id"]]=c
print(len(ids),"people")
q='''SELECT ?a ?b ?aLabel ?bLabel ?r ?end WHERE { VALUES ?a {%s} ?x wdt:P4985 ?a . VALUES (?r ?ps) {(p:P26 ps:P26) (p:P451 ps:P451) (p:P3373 ps:P3373) (p:P22 ps:P22) (p:P25 ps:P25)} ?x ?r ?st . ?st ?ps ?y . OPTIONAL { ?y wdt:P4985 ?b } OPTIONAL { ?st pq:P582 ?end } OPTIONAL { ?x rdfs:label ?aLabel . FILTER(LANG(?aLabel)="en") } OPTIONAL { ?y rdfs:label ?bLabel . FILTER(LANG(?bLabel)="en") } }'''%" ".join(f'"{i}"' for i in ids)
import subprocess
open("q.txt","w").write(q)
o=subprocess.run(["curl","-sS","--fail","-m","90","-H","User-Agent: media-library/1.0","-H","Accept: application/sparql-results+json","--data-urlencode","query@q.txt","https://query.wikidata.org/sparql"],capture_output=True,text=True,encoding="utf-8")
if o.returncode: raise SystemExit(o.stderr)
rows=[{k:v["value"] for k,v in b.items()} for b in json.loads(o.stdout)["results"]["bindings"]]
N={"P26":"married to","P451":"partner of","P3373":"sibling of","P22":"father is","P25":"mother is"}
print(len(rows),"relations")
for x in rows:
    a,b=int(x["a"]),int(x.get("b") or 0); both=[f"E{v[0]} {v[1]}" for v in ep.values() if a in v[2] and b in v[2]]
    x["both"]=both
print("BOTH IN THE SAME EPISODE:")
for x in rows:
    if x["both"]: print(" ",x.get("aLabel","?"),N[x["r"].split("/")[-1]],x.get("bLabel","?"),"ended "+x["end"][:4] if x.get("end") else "",x["both"][:3],len(x["both"]))
print("OTHERS:"); print("; ".join(f'{x.get("aLabel","?")} {N[x["r"].split("/")[-1]]} {x.get("bLabel","?")}'+(f' (ended {x["end"][:4]})' if x.get("end") else "") for x in rows if not x["both"])[:2600])
print("----- BY EPISODE")
main={62861,1220767,53256,21131,968367,6861,123016,88950,1240868}
for x in rows:
    a=int(x["a"])
    if x.get("end"): continue
    print(("REGULAR" if a in main else "guest"),x.get("aLabel"),N[x["r"].split("/")[-1]],x.get("bLabel"),"tmdb",x.get("b"),"| as",[f"E{v[0]} {v[2][a]['character']}" for v in ep.values() if a in v[2]][:3])
