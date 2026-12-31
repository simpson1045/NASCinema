"""Send a batch to the server: python send.py data/first-batch.json http://SERVER:8400"""
import json, os, sys, urllib.request as u
# NASCINEMA_TOKEN: a sign-in for scripts (python manage_users.py token NAME, on the server).
_op = u.build_opener(); _op.addheaders = [("Authorization", "Bearer " + os.environ.get("NASCINEMA_TOKEN", ""))]
u.install_opener(_op)
d = json.load(open(sys.argv[1], encoding="utf-8")); S = sys.argv[2].rstrip("/")
get = lambda p: json.load(u.urlopen(S + p, timeout=60))
shows = get("/api/shows"); shows = shows if isinstance(shows, list) else shows["shows"]
names = d.get("names", {})
for t in d["titles"]:
    if "show" in t:
        show = next(s for s in shows if s["title"] == t["show"])
        file = next(e["files"][0]["id"] for e in get(f"/api/shows/{show['id']}")["episodes"]
                    if (e["season_number"], e["episode_number"]) == (t["season"], t["episode"]))
    else:
        file = t["file"]
    body = json.dumps({"facts": t["facts"], "first": t["first"], "names": names}).encode()
    r = u.Request(f"{S}/api/player-info/{file}/trivia", data=body, method="PUT", headers={"Content-Type": "application/json"})
    print(file, json.load(u.urlopen(r, timeout=30)))
