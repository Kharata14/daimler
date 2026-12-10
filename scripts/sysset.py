#!/usr/bin/env python3
"""System settings for Daimler Settings pages (date & time, privacy & security, printers).

    sysset.py time                   JSON {zone, ntp, synced, zones[]}
    sysset.py set-zone <Area/City>   (asks for your password through polkit)
    sysset.py set-ntp on|off
    sysset.py security               JSON {firewall, encrypted, lockAfter, screenOff, sleepAfter}
    sysset.py idle <lock|screen|sleep> <minutes, 0 = never>   rewrite that timeout in hypridle.conf, restart hypridle
    sysset.py printers               JSON {cups, printers[{name, state, default}], default}
"""
import glob, json, os, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
IDLE = os.path.join(HOME, ".config/hypr/hypridle.conf")


def sh(*c, timeout=8):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def time_info():
    show = dict(l.split("=", 1) for l in sh("timedatectl", "show").splitlines() if "=" in l)
    zones = sh("timedatectl", "list-timezones").split()
    return {"zone": show.get("Timezone", ""), "ntp": show.get("NTP") == "yes",
            "synced": show.get("NTPSynchronized") == "yes", "zones": zones}


def idle_blocks():
    try:
        txt = open(IDLE).read()
    except OSError:
        return "", []
    blocks = [(m.start(), m.end(), m.group(0)) for m in re.finditer(r"listener\s*\{[^}]*\}", txt)]
    return txt, blocks


def idle_kind(block):
    if "lock-session" in block or "lock_cmd" in block:
        return "lock"
    if "dpms" in block:
        return "screen"
    if "suspend" in block:
        return "sleep"
    return ""


def security():
    enabled = False
    try:
        enabled = re.search(r"^ENABLED=yes", open("/etc/ufw/ufw.conf").read(), re.M) is not None
    except OSError:
        pass
    crypt = "crypt" in sh("lsblk", "-no", "TYPE")
    txt, blocks = idle_blocks()
    t = {"lock": 0, "screen": 0, "sleep": 0}
    for _, _, b in blocks:
        k = idle_kind(b)
        m = re.search(r"timeout\s*=\s*(\d+)", b)
        if k and m and not re.search(r"^\s*#", b, re.M):
            t[k] = int(m.group(1)) // 60
    return {"firewall": enabled, "ufw": bool(shutil.which("ufw")), "encrypted": crypt,
            "lockAfter": t["lock"], "screenOff": t["screen"], "sleepAfter": t["sleep"]}


def set_idle(kind, minutes):
    txt, blocks = idle_blocks()
    for s, e, b in reversed(blocks):
        if idle_kind(b) != kind:
            continue
        if minutes <= 0:   # never: a timeout so long it doesn't happen (keeps the block for later)
            nb = re.sub(r"timeout\s*=\s*\d+[^\n]*", "timeout = 31536000 # never (Daimler Settings)", b)
        else:
            nb = re.sub(r"timeout\s*=\s*\d+[^\n]*", f"timeout = {minutes * 60} # {minutes} min (Daimler Settings)", b)
        txt = txt[:s] + nb + txt[e:]
        shutil.copy2(IDLE, IDLE + ".before-daimler")
        open(IDLE, "w").write(txt)
        subprocess.run(["pkill", "-x", "hypridle"])
        subprocess.Popen(["setsid", "hypridle"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True
    return False


def printers():
    if not shutil.which("lpstat"):
        return {"cups": False, "printers": []}
    d = sh("lpstat", "-d")
    default = d.split(":", 1)[1].strip() if ":" in d and "no system default" not in d else ""
    out = []
    for line in sh("lpstat", "-p").splitlines():
        m = re.match(r"printer (\S+) (.*)", line)
        if m:
            out.append({"name": m.group(1), "state": "idle" if "idle" in m.group(2) else "printing" if "printing" in m.group(2) else "off" if "disabled" in m.group(2) else m.group(2)[:40],
                        "default": m.group(1) == default})
    # driverless printers on the network (IPP Everywhere / AirPrint) the dialogs can use as they are
    for line in sh("lpstat", "-e").splitlines():
        n = line.strip()
        if n and all(p["name"] != n for p in out):
            out.append({"name": n, "state": "on the network", "default": n == default})
    active = subprocess.run(["systemctl", "is-active", "--quiet", "cups.socket"]).returncode == 0 or \
        subprocess.run(["systemctl", "is-active", "--quiet", "cups.service"]).returncode == 0
    return {"cups": True, "running": active, "printers": out, "default": default}


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["time"]:
        print(json.dumps(time_info()))
    elif a[:1] == ["set-zone"] and len(a) == 2:
        sys.exit(subprocess.run(["timedatectl", "set-timezone", a[1]]).returncode)
    elif a[:1] == ["set-ntp"] and len(a) == 2:
        sys.exit(subprocess.run(["timedatectl", "set-ntp", "true" if a[1] == "on" else "false"]).returncode)
    elif a[:1] == ["security"]:
        print(json.dumps(security()))
    elif a[:1] == ["idle"] and len(a) == 3:
        sys.exit(0 if set_idle(a[1], int(a[2])) else 1)
    elif a[:1] == ["printers"]:
        print(json.dumps(printers()))
    else:
        sys.exit(2)
