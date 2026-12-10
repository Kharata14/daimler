#!/usr/bin/env python3
"""Time Machine for Daimler, on top of the Btrfs snapshots snapper already takes.

    timemachine.py versions <path>          earlier versions of a file or folder (JSON)
    timemachine.py deleted <folder>         things that were in this folder earlier but are gone now (JSON)
    timemachine.py restore <snap> <dest> replace|copy
                                            put an earlier version back: "replace" moves the current one to the
                                            Trash first (so even that can be undone), "copy" saves it next to it
    timemachine.py status                   how Time Machine is set up (JSON)
    timemachine.py update                   the last system update and what undoing it would do (JSON)

Snapshots: /home/.snapshots/N/snapshot (config "home") and /.snapshots/N/snapshot (config "root").
"""
import glob, json, os, re, shutil, subprocess, sys, time
from datetime import datetime

HOME = os.path.expanduser("~")
CACHE = "/var/cache/pacman/pkg"


def sh(*c, timeout=20):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def where(path):
    """-> (snapper config, folder holding its snapshots, path inside a snapshot)"""
    p = os.path.realpath(path)
    if p == "/home" or p.startswith("/home/"):
        return "home", "/home/.snapshots", p[len("/home/"):]
    return "root", "/.snapshots", p.lstrip("/")


def snapshots(cfg):
    try:
        d = json.loads(sh("snapper", "--jsonout", "-c", cfg, "list"))[cfg]
    except Exception:
        return []
    out = []
    for s in d:
        if not s.get("number") or not s.get("date"):
            continue
        try:
            t = datetime.strptime(s["date"], "%Y-%m-%d %H:%M:%S").timestamp()
        except ValueError:
            continue
        out.append({"num": s["number"], "t": t, "desc": s.get("description") or "", "type": s.get("type")})
    out.sort(key=lambda s: -s["t"])
    return out


def when(t):
    d = datetime.fromtimestamp(t)
    days = (datetime.now().date() - d.date()).days
    hm = d.strftime("%H:%M")
    if days == 0:
        return "Today " + hm
    if days == 1:
        return "Yesterday " + hm
    if days < 7:
        return d.strftime("%A ") + hm
    return d.strftime("%-d %b ") + hm


def size(n):
    for u in ("B", "KB", "MB", "GB"):
        if n < 1024 or u == "GB":
            return (f"{n:.0f} {u}" if u == "B" else f"{n:.1f} {u}")
        n /= 1024


def tree_size(p):
    t = 0
    for d, _, fs in os.walk(p, onerror=lambda e: None):
        for f in fs:
            try:
                t += os.lstat(os.path.join(d, f)).st_size
            except OSError:
                pass
    return t


def info(p):
    try:
        st = os.lstat(p)
    except OSError:
        return None
    isdir = os.path.isdir(p)
    return {"dir": isdir, "mtime": int(st.st_mtime), "size": 0 if isdir else st.st_size}


def versions(path):
    cfg, root, rel = where(path)
    cur = info(path)
    seen, out = set(), []
    if cur:
        seen.add((cur["mtime"], cur["size"]))
    for s in snapshots(cfg):
        sp = os.path.join(root, str(s["num"]), "snapshot", rel)
        i = info(sp)
        if not i:
            continue
        key = (i["mtime"], i["size"])
        if key in seen:          # the same version as a newer snapshot (or as now): show it once
            continue
        seen.add(key)
        out.append({"path": sp, "snap": s["num"], "saved": when(i["mtime"]), "taken": when(s["t"]),
                    "size": size(tree_size(sp) if i["dir"] and len(out) < 6 else i["size"]) if not i["dir"] or len(out) < 6 else "",
                    "dir": i["dir"], "t": i["mtime"]})
        if len(out) >= 60:
            break
    return {"path": os.path.realpath(path), "name": os.path.basename(os.path.realpath(path)) or path,
            "exists": bool(cur), "dir": bool(cur and cur["dir"]),
            "current": ({"saved": when(cur["mtime"]), "size": "" if cur["dir"] else size(cur["size"])} if cur else None),
            "versions": out, "snapshots": len(snapshots(cfg))}


def deleted(folder):
    cfg, root, rel = where(folder)
    now = set(os.listdir(folder)) if os.path.isdir(folder) else set()
    found = {}
    for s in snapshots(cfg)[:40]:            # the last ~40 snapshots (a week or so) is plenty
        d = os.path.join(root, str(s["num"]), "snapshot", rel)
        try:
            names = os.listdir(d)
        except OSError:
            continue
        for n in names:
            if n in now or n in found or n.startswith("."):
                continue
            sp = os.path.join(d, n)
            i = info(sp)
            if i:
                found[n] = {"name": n, "path": sp, "dir": i["dir"], "saved": when(i["mtime"]),
                            "lastSeen": when(s["t"]), "size": "" if i["dir"] else size(i["size"]), "t": s["t"]}
    items = sorted(found.values(), key=lambda x: -x["t"])[:80]
    return {"folder": os.path.realpath(folder), "items": items}


def restore(src, dest, mode):
    if not (src.startswith("/home/.snapshots/") or src.startswith("/.snapshots/")):
        return {"ok": False, "error": "not a snapshot"}
    if mode == "copy":
        base, ext = os.path.splitext(os.path.basename(dest))
        if os.path.isdir(src):
            base, ext = os.path.basename(dest), ""
        stamp = datetime.fromtimestamp(os.lstat(src).st_mtime).strftime("%-d %b %H.%M")
        dest = os.path.join(os.path.dirname(dest), f"{base} (from {stamp}){ext}")
        n = 2
        while os.path.exists(dest):
            dest = os.path.join(os.path.dirname(dest), f"{base} (from {stamp}, {n}){ext}")
            n += 1
    elif os.path.lexists(dest):
        if subprocess.run(["gio", "trash", dest]).returncode != 0:
            return {"ok": False, "error": "couldn't move the current one to the Trash"}
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    r = subprocess.run(["cp", "-a", "--reflink=auto", src, dest], capture_output=True, text=True)
    return {"ok": r.returncode == 0, "path": dest, "error": r.stderr.strip()[:200]}


def status():
    out = {}
    for cfg in ("home", "root"):
        s = snapshots(cfg)
        conf = sh("snapper", "-c", cfg, "get-config")
        get = lambda k: (re.search(rf"^{k}\s*│\s*(\S*)", conf, re.M) or [None, ""])[1]
        out[cfg] = {"count": len(s), "oldest": when(s[-1]["t"]) if s else "", "newest": when(s[0]["t"]) if s else "",
                    "timeline": get("TIMELINE_CREATE") == "yes", "hourly": get("TIMELINE_LIMIT_HOURLY"),
                    "daily": get("TIMELINE_LIMIT_DAILY"), "weekly": get("TIMELINE_LIMIT_WEEKLY")}
    return out


def update():
    """The last pacman transaction that upgraded something, and the cached packages to go back to."""
    try:
        lines = open("/var/log/pacman.log", encoding="utf-8", errors="replace").read().splitlines()
    except OSError:
        return {}
    txs, cur, cmd = [], None, ""
    for ln in lines:
        m = re.match(r"\[([^\]]+)\] \[(\w+)\] (.*)", ln)
        if not m:
            continue
        ts, src, msg = m.groups()
        if src == "PACMAN" and msg.startswith("Running "):
            cmd = msg[len("Running "):].strip("'")
        elif src == "ALPM" and msg == "transaction started":
            cur = {"time": ts, "cmd": cmd, "up": [], "inst": [], "rm": []}
        elif src == "ALPM" and msg == "transaction completed" and cur:
            if cur["up"] or cur["inst"] or cur["rm"]:
                txs.append(cur)
            cur = None
        elif cur and src == "ALPM":
            m2 = re.match(r"(upgraded|installed|removed|downgraded) (\S+) \((.*)\)", msg)
            if m2:
                kind, name, ver = m2.groups()
                if kind == "upgraded":
                    old, _, new = ver.partition(" -> ")
                    cur["up"].append({"name": name, "old": old, "new": new})
                elif kind == "installed":
                    cur["inst"].append(name)
                elif kind == "removed":
                    cur["rm"].append(name)
    last = next((t for t in reversed(txs) if t["up"]), None)
    if not last:
        return {"none": True}
    files, missing = [], []
    for p in last["up"]:
        c = [f for f in glob.glob(os.path.join(CACHE, f"{p['name']}-{p['old']}-*.pkg.tar.*")) if not f.endswith(".sig")]
        (files.append(c[0]) if c else missing.append(p["name"]))
    try:
        t = datetime.fromisoformat(last["time"].replace("Z", "+00:00")).timestamp()
    except ValueError:
        t = time.time()
    core = [p["name"] for p in last["up"] if re.match(r"(linux|glibc|systemd|nvidia|mesa|pacman|grub|limine)", p["name"])]
    return {"when": when(t), "cmd": last["cmd"], "upgraded": last["up"], "installed": last["inst"], "removed": last["rm"],
            "files": files, "missing": missing, "core": core}


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a:
        sys.exit(2)
    if a[0] == "versions" and len(a) == 2:
        print(json.dumps(versions(a[1])))
    elif a[0] == "deleted" and len(a) == 2:
        print(json.dumps(deleted(a[1])))
    elif a[0] == "restore" and len(a) == 4:
        r = restore(a[1], a[2], a[3])
        print(json.dumps(r))
        sys.exit(0 if r.get("ok") else 1)
    elif a[0] == "status":
        print(json.dumps(status()))
    elif a[0] == "update":
        print(json.dumps(update()))
    else:
        sys.exit(2)
