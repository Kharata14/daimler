#!/usr/bin/env python3
"""What grew on the disk (Settings › Storage, and the "almost full" note on the island).

    growth.py sample     once a day: remember how big the folders in your home are (~1 s, lowest priority)
    growth.py report     JSON {days, items: [{path, name, grew, size}]}: what grew most since about a week ago

Folder names and sizes only, 15 days, in ~/.local/state/daimler/growth.json. Nothing is ever deleted.
"""
import json, os, subprocess, sys, time

HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".local/state/daimler/growth.json")
DAY, MIN, KEEP = 86400, 50 << 20, 15          # folders under 50 MB don't matter here
NICE = {".cache": "App caches", ".local/share/Trash": "Trash", ".local/share/Steam": "Steam games", ".local/share/flatpak": "Flatpak apps", ".var/app": "Flatpak apps' data"}


def measure():
    """{folder, from home: bytes}, three levels deep"""
    cmd = ["du", "-x", "-b", "-d3", f"--threshold={MIN}", HOME]
    try:
        r = subprocess.run(["nice", "-n19", "ionice", "-c3", *cmd], capture_output=True, text=True, errors="replace", timeout=600)
    except (OSError, subprocess.TimeoutExpired):
        return {}
    out = {}
    for line in r.stdout.splitlines():
        n, _, p = line.partition("\t")
        if n.isdigit() and p.startswith(HOME + "/"):
            out[p[len(HOME) + 1:]] = int(n)
    return out


def load():
    try:
        d = json.load(open(STATE))
        return d if isinstance(d, list) else []
    except (OSError, ValueError):
        return []


def sample(now=None, force=False):
    now = now or time.time()
    days = load()
    if days and not force and now - days[-1]["t"] < 20 * 3600:
        return
    s = measure()
    if not s:
        return
    days = [d for d in days if now - d["t"] < KEEP * DAY] + [{"t": int(now), "s": s}]
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".new"
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(days, f)
    os.replace(tmp, STATE)


def report(fresh=None):
    """Compared with the look closest to a week ago. The deepest folder that explains the growth is the one named."""
    days = load()
    now = time.time()
    new = fresh or (days[-1]["s"] if days else {})
    old = [d for d in days if now - d["t"] >= 0.8 * DAY]
    if not new or not old:
        return {"days": 0, "items": []}
    base = min(old, key=lambda d: abs(now - d["t"] - 7 * DAY))
    # a folder that wasn't there (or was under 50 MB) grew by all of it
    grew = {p: n - base["s"].get(p, 0) for p, n in new.items()}
    grew = {p: g for p, g in grew.items() if g >= 200 << 20}
    items = []
    for p, g in sorted(grew.items(), key=lambda x: (-x[1], x[0])):
        inner = max((v for q, v in grew.items() if q.startswith(p + "/")), default=0)
        if inner >= 0.7 * g:                      # one folder inside explains it: that one is named instead
            continue
        if any(p.startswith(i["path"] + "/") or i["path"].startswith(p + "/") for i in items):
            continue
        items.append({"path": p, "name": NICE.get(p, os.path.basename(p)), "grew": g, "size": new[p]})
    for i in items:
        i["path"] = os.path.join(HOME, i["path"])
    return {"days": max(1, round((now - base["t"]) / DAY)), "items": items[:6]}


def gb(n):
    return f"{n / 2**30:.0f} GB" if n >= 10 * 2**30 else f"{n / 2**30:.1f} GB" if n >= 2**30 else f"{n >> 20} MB"


def short():
    """One line for the island: "Downloads +14 GB this week" ("" if nothing stands out)"""
    r = report()
    if not r["items"]:
        return ""
    i = r["items"][0]
    return f"{i['name']} +{gb(i['grew'])} " + ("this week" if 5 <= r["days"] <= 9 else "since yesterday" if r["days"] == 1 else f"in {r['days']} days")


if __name__ == "__main__":
    if sys.argv[1:] == ["sample"]:
        sample()
    elif sys.argv[1:] == ["report"]:
        print(json.dumps(report(measure()), ensure_ascii=False))
    else:
        print(__doc__.strip())
        sys.exit(2)
