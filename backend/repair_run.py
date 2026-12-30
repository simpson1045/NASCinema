"""One-shot repair: restore zero-filled NAS files from healthy D: originals.
Reads repair_manifest.json; per file: copy to .repairtmp on the NAS, verify
header+size, delete the corpse, rename into place. JP-style doubled filenames
get un-doubled. Progress -> repair_log.txt (one line per file)."""
import json, os, re, shutil, time

BASE = r"D:\Programming\NASCinema\backend"
LOG = os.path.join(BASE, "repair_log.txt")

def log(msg):
    with open(LOG, "a", encoding="utf-8") as fh:
        fh.write(f"[{time.strftime('%H:%M:%S')}] {msg}\n")

def healthy(p):
    with open(p, "rb") as fh:
        head = fh.read(16)
    return head[:4] == b"\x1aE\xdf\xa3" or head[4:8] == b"ftyp"

def undouble(name):
    m = re.match(r"^(.*?\(\d{4}\))\1(.*)$", name)
    return (m.group(1) + m.group(2)).strip() if m else name

def main():
    with open(os.path.join(BASE, "repair_manifest.json"), encoding="utf-8") as fh:
        manifest = json.load(fh)
    log(f"=== repair start: {len(manifest)} files ===")
    ok = fail = 0
    for i, m in enumerate(manifest, 1):
        src, nas = m["src"], m["nas"]
        folder = os.path.dirname(nas)
        final = os.path.join(folder, undouble(os.path.basename(nas)))
        tmp = final + ".repairtmp"
        try:
            t0 = time.time()
            shutil.copyfile(src, tmp)
            if os.path.getsize(tmp) != os.path.getsize(src) or not healthy(tmp):
                raise RuntimeError("verify failed after copy")
            if os.path.exists(nas):
                os.remove(nas)
            if os.path.exists(final):
                os.remove(final)
            os.rename(tmp, final)
            gb = os.path.getsize(final) / 1e9
            ok += 1
            log(f"({i}/{len(manifest)}) OK {gb:.1f}GB {int(time.time()-t0)}s -> {final}")
        except Exception as e:
            fail += 1
            log(f"({i}/{len(manifest)}) FAIL {nas}: {e}")
            try:
                if os.path.exists(tmp):
                    os.remove(tmp)
            except OSError:
                pass
    log(f"=== repair done: ok={ok} fail={fail} ===")

main()
