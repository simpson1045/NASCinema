"""Real mpv, off the screen and silent: a film almost exactly as fast as the screen, counted every second."""
import json, os, subprocess, sys, time
B = chr(92); PIPE = B + B + "." + B + "pipe" + B + "nc-drift" + str(os.getpid())
fps = sys.argv[1]
plan = []
p = subprocess.Popen([r"C:\Temp\nascinema-uitest\mpv.exe", "--no-config", "--terminal=no", "--input-ipc-server=" + PIPE,
    "--no-border", "--geometry=1280x720+12000+12000", "--ao=null", "--vo=gpu-next", "--gpu-api=d3d11", "--hwdec=no",
    "--force-window=yes", "--focus-on=never", "--loop-file=inf", "--vf=fps=" + fps, r"C:\Temp\nascinema-uitest\reopen\clip.mkv"])
fd = None; err = None
for _ in range(60):
    try:
        fd = os.open(PIPE, os.O_RDWR | os.O_BINARY); break
    except OSError as e:
        err = e; time.sleep(.2)
if fd is None: p.kill(); raise SystemExit(f"no pipe: {err}, mpv exit {p.poll()}")
def cmd(*a):
    os.write(fd, (json.dumps({"command": a, "request_id": 7}) + "\n").encode()); b = b""
    while True:
        b += os.read(fd, 1)
        if b.endswith(b"\n"):
            j = json.loads(b); b = b""
            if j.get("request_id") == 7: return j.get("data")
g = lambda n: cmd("get_property", n)
try:
    time.sleep(4); print("display", g("display-fps"), "film", fps, flush=True)
    import random
    random.seed(4)
    for mode in sys.argv[2:]:
        cmd("set_property", "video-sync", mode); res = []
        for t in range(25):
            cmd("set_property", "pause", True); time.sleep(.3 + random.random() * .05); cmd("set_property", "pause", False); time.sleep(1.2)
            a = g("frame-drop-count") or 0; time.sleep(4); res.append(round(((g("frame-drop-count") or 0) - a) / 4, 1))
        print(f"{mode:14} drops a second at 25 random timings: {res}", flush=True)
finally:
    p.kill()
