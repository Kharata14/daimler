#!/usr/bin/env python3
"""How the laptop is doing: disks, battery wear, temperatures, apps that keep crashing.

    health.py check            JSON: everything, for Settings › Health
    health.py check --alerts   the same, plus "alerts": warnings worth telling you about now (each one
                               is said once, then again only after its quiet time: see QUIET)
Everything is read from sysfs / UDisks / the journal: no root, no extra programs, ~30 ms.
"""
import glob, json, os, re, shutil, subprocess, sys, time

STATE = os.path.expanduser("~/.local/state/quickshell/daimler-health.json")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import growth   # noqa: E402

QUIET = {"disk": 86400, "space": 86400, "battery": 30 * 86400, "hot": 1800, "crash": 86400}


def sh(*c, timeout=6):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def read(p, default=None):
    try:
        with open(p) as f:
            return f.read().strip()
    except OSError:
        return default


def disks():
    out = []
    tree = sh("busctl", "--list", "tree", "org.freedesktop.UDisks2")
    for d in sorted(set(re.findall(r"/org/freedesktop/UDisks2/drives/\w+", tree))):
        model = re.sub(r"_+", " ", d.rsplit("/", 1)[1]).rsplit(" ", 1)[0]
        a = sh("busctl", "call", "org.freedesktop.UDisks2", d, "org.freedesktop.UDisks2.NVMe.Controller",
               "SmartGetAttributes", "a{sv}", "0")
        if not a:
            continue
        v = lambda k: (re.search(rf'"{k}" \w+ (\d+)', a) or [None, None])[1]
        crit = sh("busctl", "get-property", "org.freedesktop.UDisks2", d, "org.freedesktop.UDisks2.NVMe.Controller", "SmartCriticalWarning")
        hours = sh("busctl", "get-property", "org.freedesktop.UDisks2", d, "org.freedesktop.UDisks2.NVMe.Controller", "SmartPowerOnHours")
        temp = sh("busctl", "get-property", "org.freedesktop.UDisks2", d, "org.freedesktop.UDisks2.NVMe.Controller", "SmartTemperature")
        used = int(v("percent_used") or 0)
        spare, thresh = int(v("avail_spare") or 100), int(v("spare_thresh") or 10)
        errors = int(v("media_errors") or 0)
        warn = (crit.strip() not in ("as 0", "")) or errors > 0 or used >= 90 or spare <= thresh
        out.append({"model": model, "health": max(0, 100 - used), "spare": spare, "errors": errors,
                    "hours": int((hours.split() or [0, 0])[-1]), "temp": max(0, int((temp.split() or [0, 0])[-1]) - 273),
                    "warn": warn})
    return out


def battery():
    for b in glob.glob("/sys/class/power_supply/BAT*"):
        full = read(b + "/energy_full") or read(b + "/charge_full")
        design = read(b + "/energy_full_design") or read(b + "/charge_full_design")
        if full and design and int(design) > 0:
            cyc = int(read(b + "/cycle_count", "0") or 0)
            return {"health": round(100 * int(full) / int(design)), "cycles": cyc or None}
    return None


def temps():
    t = {}
    for h in glob.glob("/sys/class/hwmon/hwmon*"):
        name = read(h + "/name", "")
        v = read(h + "/temp1_input")
        if not v:
            continue
        c = int(v) // 1000
        if name == "k10temp" or name == "coretemp":
            t["cpu"] = max(t.get("cpu", 0), c)
        elif name == "amdgpu":
            t["gpu"] = c
    # the NVIDIA card: only ask it if it's awake anyway (asking would wake it up)
    for d in glob.glob("/sys/bus/pci/devices/*"):
        if read(d + "/vendor") == "0x10de" and (read(d + "/class") or "").startswith("0x03"):
            if read(d + "/power/runtime_status") == "active" and shutil.which("nvidia-smi"):
                v = sh("nvidia-smi", "--query-gpu=temperature.gpu", "--format=csv,noheader,nounits").strip()
                if v.isdigit():
                    t["nvidia"] = int(v)
    return t


def crashes(days=7):
    out = {}
    raw = sh("coredumpctl", "--json=short", "--no-pager", "list", f"--since=-{days}d", timeout=8)
    try:
        items = json.loads(raw) if raw.strip() else []
    except ValueError:
        items = []
    now = time.time()
    for c in items:
        exe = os.path.basename(c.get("exe") or c.get("comm") or "?")
        t = (c.get("time") or 0) / 1e6
        e = out.setdefault(exe, {"app": exe, "count": 0, "day": 0, "last": 0})
        e["count"] += 1
        e["last"] = max(e["last"], t)
        if now - t < 86400:
            e["day"] += 1
    return sorted(out.values(), key=lambda e: -e["last"])


def space():
    out = []
    for m in ("/", "/home"):
        try:
            st = os.statvfs(m)
        except OSError:
            continue
        free = st.f_bavail * st.f_frsize
        total = st.f_blocks * st.f_frsize
        if total and all(o["total"] != total for o in out):
            out.append({"mount": m, "free": free, "total": total})
    return out


def alerts(d):
    try:
        state = json.load(open(STATE))
    except (OSError, ValueError):
        state = {}
    now, new = time.time(), []

    def say(key, kind, title, sub):
        if now - state.get(key, 0) >= QUIET[kind]:
            state[key] = now
            new.append({"key": key, "kind": kind, "title": title, "sub": sub})

    for k in d["disks"]:
        if k["warn"]:
            say("disk:" + k["model"], "disk", "Your disk needs attention",
                f"{k['model']}: " + ("errors reading data" if k["errors"] else f"{k['health']}% life left") + ". Back up what matters")
    for s in d["space"]:
        # 5%, or earlier on a smaller disk: 10%, up to 50 GB. It names what grew most (growth.py)
        if s["free"] < max(0.05 * s["total"], min(0.1 * s["total"], 50 * 2**30)):
            say("space:" + s["mount"], "space", f"Disk almost full: {growth.gb(s['free'])} left", growth.short() or "See what can be freed")
    b = d["battery"]
    if b and b["health"] < 60:
        say("battery", "battery", "The battery has worn down", f"It holds {b['health']}% of what it did when new")
    t = d["temps"]
    if t.get("cpu", 0) >= 95 or t.get("nvidia", 0) >= 90:
        say("hot", "hot", "The laptop is running very hot", "Check the vents aren't blocked; closing heavy apps helps")
    for c in d["crashes"]:
        if c["day"] >= 3:
            say("crash:" + c["app"], "crash", f"{c['app']} keeps crashing", f"{c['day']} times today. Updating or reinstalling it may help")
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    with open(STATE, "w") as f:
        json.dump(state, f)
    return new


if __name__ == "__main__":
    d = {"disks": disks(), "battery": battery(), "temps": temps(), "crashes": crashes(), "space": space()}
    if "--alerts" in sys.argv:
        d["alerts"] = alerts(d)
    print(json.dumps(d))
