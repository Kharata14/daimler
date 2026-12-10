#!/usr/bin/env python3
"""Which apps used the battery today: processor time per app while unplugged (an estimate --
the processor is most of what an app costs you on battery). Daimler calls `sample` every 5 minutes.
    drain.py sample <on_battery 0|1>     add what each app used since the last sample
    drain.py report                      -> {"day", "minutes", "apps": [{"name", "share", "seconds"}]}
"""
import json
import os
import sys
import time

STATE = os.path.expanduser("~/.local/state/quickshell/daimler-drain.json")
HZ = os.sysconf("SC_CLK_TCK")
# the processes behind one app
MERGE = {"Isolated Web Co": "Firefox", "Web Content": "Firefox", "WebExtensions": "Firefox", "RDD Process": "Firefox",
         "Socket Process": "Firefox", "Privileged Cont": "Firefox", "Utility Process": "Firefox", "firefox": "Firefox",
         "firefox-bin": "Firefox", "chrome": "Chrome", "chromium": "Chromium", "brave": "Brave", "Discord": "Discord",
         "spotify": "Spotify", "steam": "Steam", "steamwebhelper": "Steam", "telegram-deskto": "Telegram", "Telegram": "Telegram",
         "qs": "Daimler (desktop)", "claude-desktop": "Claude", "pw-record": "Atlas", "quickshell": "Daimler (desktop)", "Hyprland": "Hyprland (screen)", "pipewire": "Sound",
         "pipewire-pulse": "Sound", "wireplumber": "Sound", "kitty": "Terminal", "dolphin": "Files", "code": "VS Code",
         "electron": "Electron app", "rider": "Rider", "rider64": "Rider", "java": "Java app", "claude": "Claude"}
SKIP = {"kworker", "ksoftirqd", "rcu_preempt", "migration", "kthreadd", "irq", "systemd", "dbus-broker", "kcompactd"}


def load():
    try:
        return json.load(open(STATE))
    except (OSError, ValueError):
        return {}


def name_of(pid, comm):
    if comm in MERGE:
        return MERGE[comm]
    try:   # python / node scripts: name them by what they run
        if comm in ("python3", "python", "node"):
            argv = open(f"/proc/{pid}/cmdline", "rb").read().split(b"\0")
            for a in argv[1:]:
                a = a.decode(errors="ignore")
                if a and not a.startswith("-"):
                    base = os.path.basename(a)
                    if "gemini-assistant" in a or base in ("assistant.py", "wake.py"):
                        return "Atlas"
                    return base
    except OSError:
        pass
    return comm


def ticks():
    out = {}
    for p in os.listdir("/proc"):
        if not p.isdigit():
            continue
        try:
            s = open(f"/proc/{p}/stat").read()
            comm = s[s.index("(") + 1:s.rindex(")")]
            f = s[s.rindex(")") + 2:].split()
            out[p] = (comm, int(f[11]) + int(f[12]), int(f[19]))   # utime + stime, start time
        except (OSError, ValueError, IndexError):
            pass
    return out


def sample(on_batt):
    st = load()
    day = time.strftime("%Y-%m-%d")
    if st.get("day") != day:
        st = {"day": day, "apps": {}, "minutes": 0, "last": st.get("last", {})}
    now = ticks()
    last = st.get("last", {})
    if on_batt:
        for pid, (comm, t, start) in now.items():
            if any(comm.startswith(k) for k in SKIP):
                continue
            prev = last.get(pid)
            used = t - prev[0] if prev and prev[1] == start else 0
            if used > 0:
                n = name_of(pid, comm)
                st["apps"][n] = st["apps"].get(n, 0) + used / HZ
        if st.get("lastAt") and time.time() - st["lastAt"] < 900:
            st["minutes"] = st.get("minutes", 0) + (time.time() - st["lastAt"]) / 60
    st["last"] = {pid: [t, start] for pid, (comm, t, start) in now.items()}
    st["lastAt"] = time.time() if on_batt else 0
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".tmp"
    json.dump(st, open(tmp, "w"))
    os.replace(tmp, STATE)


def report():
    st = load()
    if st.get("day") != time.strftime("%Y-%m-%d"):
        return {"day": time.strftime("%Y-%m-%d"), "minutes": 0, "apps": []}
    apps = st.get("apps", {})
    total = sum(apps.values()) or 1
    top = sorted(apps.items(), key=lambda x: -x[1])
    out = [{"name": n, "seconds": round(s), "share": round(100 * s / total, 1)} for n, s in top[:8] if s / total >= 0.01]
    return {"day": st["day"], "minutes": round(st.get("minutes", 0)), "apps": out}


if __name__ == "__main__":
    a = sys.argv[1:] or ["report"]
    if a[0] == "sample":
        sample(len(a) > 1 and a[1] == "1")
    else:
        print(json.dumps(report()))
