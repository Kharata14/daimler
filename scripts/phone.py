#!/usr/bin/env python3
"""Your phone through KDE Connect, for the island.
    phone.py status        -> {"name", "id", "reachable", "battery", "charging"} or {} if none paired
    phone.py ring          make it ring (find it)
    phone.py share <path>  send a file
    phone.py clip          send this computer's clipboard to the phone
    phone.py reply <id> <text> / dismiss <id> / act <id> <action>   a phone notification
    phone.py shots [n]     copy the phone's newest screenshots to ~/Pictures/Phone (prints their paths)
"""
import os
import re
import shutil
import json
import subprocess
import sys


def sh(*c):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=6).stdout
    except Exception:
        return ""


def device():
    for line in sh("kdeconnect-cli", "-l", "--id-name-only").splitlines():
        p = line.split(" ", 1)
        if len(p) == 2:
            return p[0], p[1]
    return None, None


def prop(path, iface, name):
    out = sh("busctl", "--user", "get-property", "org.kde.kdeconnect", path, iface, name).split()
    return out[1] if len(out) >= 2 else None


def status():
    did, name = device()
    if not did:
        return {}
    base = f"/modules/kdeconnect/devices/{did}"
    r = {"id": did, "name": name, "reachable": prop(base, "org.kde.kdeconnect.device", "isReachable") == "true", "battery": -1, "charging": False}
    if r["reachable"]:
        c = prop(base + "/battery", "org.kde.kdeconnect.device.battery", "charge")
        r["battery"] = int(c) if c and c.lstrip("-").isdigit() else -1
        r["charging"] = prop(base + "/battery", "org.kde.kdeconnect.device.battery", "isCharging") == "true"
    return r


def shots(did, n):
    """The phone's newest screenshots, copied to ~/Pictures/Phone (only new ones are copied)."""
    sftp = f"/modules/kdeconnect/devices/{did}/sftp"
    sh("busctl", "--user", "call", "org.kde.kdeconnect", sftp, "org.kde.kdeconnect.device.sftp", "mountAndWait")
    mp = sh("busctl", "--user", "call", "org.kde.kdeconnect", sftp, "org.kde.kdeconnect.device.sftp", "mountPoint").split('"')
    if len(mp) < 2:
        return []
    root = mp[1] + "/storage/emulated/0"
    dest = os.path.join(os.path.expanduser("~/Pictures"), "Phone")
    os.makedirs(dest, exist_ok=True)
    found = []
    for sub in ("DCIM/Screenshots", "Pictures/Screenshots"):
        d = os.path.join(root, sub)
        try:
            for e in os.scandir(d):
                if e.is_file() and e.name.lower().endswith((".jpg", ".jpeg", ".png", ".webp")):
                    found.append((e.stat().st_mtime, e.path, e.name))
        except OSError:
            pass
    found.sort(reverse=True)
    out = []
    for mt, src, name in found[:n]:
        dst = os.path.join(dest, name)
        if not os.path.exists(dst):
            try:
                shutil.copy2(src, dst)
            except OSError:
                continue
        out.append({"path": dst, "name": name, "time": int(mt * 1000)})
    return out


if __name__ == "__main__":
    a = sys.argv[1:] or ["status"]
    did, _ = device()
    if a[0] == "status":
        print(json.dumps(status()))
    elif a[0] == "ring" and did:
        sh("kdeconnect-cli", "-d", did, "--ring")
    elif a[0] == "share" and did and len(a) == 2:
        sh("kdeconnect-cli", "-d", did, "--share", a[1])
    elif a[0] == "text" and did and len(a) == 2:
        sh("kdeconnect-cli", "-d", did, "--share-text", a[1])
    elif a[0] == "hotspot":
        # your phone's hotspot as this computer knows it (a saved Wi-Fi named like the phone)
        words = [w for w in re.split(r"[^a-z0-9]+", (sh("kdeconnect-cli", "-l", "--name-only").splitlines() or [""])[0].lower())
                 if len(w) >= 3 and w not in ("galaxy", "phone", "samsung", "xiaomi", "redmi", "pixel")]
        best = ""
        for line in sh("nmcli", "-t", "-f", "NAME,TYPE", "connection", "show").splitlines():
            name, _, typ = line.rpartition(":")
            if typ == "802-11-wireless" and any(w in name.lower() for w in words) and (not best or len(name) < len(best)):
                best = name.replace("\\:", ":")
        if len(a) > 1 and a[1] == "up" and best:
            r = subprocess.run(["nmcli", "connection", "up", "id", best], capture_output=True, text=True, timeout=40)
            print(json.dumps({"name": best, "ok": r.returncode == 0}))
        else:
            print(json.dumps({"name": best}))
    elif a[0] == "clip" and did:
        sh("kdeconnect-cli", "-d", did, "--send-clipboard")
    elif a[0] in ("reply", "dismiss") and did and len(a) >= 2:
        base = f"/modules/kdeconnect/devices/{did}/notifications"
        if a[0] == "reply":
            sh("busctl", "--user", "call", "org.kde.kdeconnect", f"{base}/{a[1]}", "org.kde.kdeconnect.device.notifications.notification", "sendReply", "s", " ".join(a[2:]))
        else:
            sh("busctl", "--user", "call", "org.kde.kdeconnect", f"{base}/{a[1]}", "org.kde.kdeconnect.device.notifications.notification", "dismiss")
    elif a[0] == "shots" and did:
        print(json.dumps(shots(did, int(a[1]) if len(a) > 1 else 8)))
