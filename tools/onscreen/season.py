"""One Brooklyn Nine-Nine season, one episode at a time: python season.py 6 http://SERVER:8400 go
(from=6 = that episode and the ones after it first).
Episodes that already have a scan are skipped. A file named STOP in W ends it after the current one."""
import json, os, subprocess, sys, time, urllib.request as u
from pathlib import Path
# NASCINEMA_TOKEN: a sign-in for scripts (python manage_users.py token NAME, on the server).
_op = u.build_opener(); _op.addheaders = [("Authorization", "Bearer " + os.environ.get("NASCINEMA_TOKEN", ""))]
u.install_opener(_op)
S, B, W = int(sys.argv[1]), sys.argv[2].rstrip("/"), Path("C:/Temp/nascinema-xray")
def get(p): return json.load(u.urlopen(B + p, timeout=60))
shows = get("/api/shows"); shows = shows if isinstance(shows, list) else shows.get("shows") or shows.get("items")
sid = next(s["id"] for s in shows if "Brooklyn" in (s.get("title") or s.get("name")))
d = get(f"/api/shows/{sid}")
eps = {}
def walk(x):
    if isinstance(x, dict):
        s, e = x.get("season_number", x.get("season")), x.get("episode_number", x.get("episode"))
        f = (x.get("files") or [{}])[0].get("id")
        if s == S and isinstance(e, int) and f: eps[e] = f
        for v in x.values(): walk(v)
    elif isinstance(x, list):
        for v in x: walk(v)
walk(d)
first = next((int(a[5:]) for a in sys.argv if a.startswith("from=")), 0)
order = [e for e in sorted(eps, key=lambda e: (e < first, e)) if not get(f"/api/player-info/{eps[e]}").get("on_screen")]
print(sid, "episodes", eps, "order", order, flush=True)
if "go" not in sys.argv: sys.exit(print(json.dumps(d)[:900]) if not eps else None)
for e in order:
    if (W / "STOP").exists(): print("stopped"); break
    r = subprocess.run([sys.executable, "D:/Programming/NASCinema/tools/onscreen/scan.py", str(eps[e]), "--server", B, "--models", str(W / "models"),
                        "--ffmpeg", "C:/ytdl/ffmpeg.exe"], capture_output=True, text=True, encoding="utf-8", errors="replace")
    out = [l for l in r.stdout.splitlines() if "faces named" in l]
    n = len(get(f"/api/player-info/{eps[e]}").get("on_screen") or {})
    print(time.strftime("%I:%M %p"), f"E{e}", out, "on server:", n, "people", "" if r.returncode == 0 else "FAILED " + r.stderr[-300:], flush=True)
    if r.returncode: break
