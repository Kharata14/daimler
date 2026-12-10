#!/usr/bin/env python3
"""Daimler Settings > Display: read the screens, write ~/.config/hypr/monitors.lua, undo.
    display.py get                 -> JSON list of screens with their modes
    display.py apply '<json>'      [{name, mode: "1920x1080@60.00", x, y, scale}] -> writes, reloads
    display.py revert              puts the previous monitors.lua back
Every apply keeps the old file in ~/Backups/monitors/ and as the "previous" one for revert.
"""
import json
import os
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/hypr/monitors.lua")
PREV = os.path.join(HOME, ".local/state/quickshell/daimler-monitors-prev.lua")
BACK = os.path.join(HOME, "Backups/monitors")


def get():
    out = []
    mons = json.loads(subprocess.run(["hyprctl", "monitors", "all", "-j"], capture_output=True, text=True).stdout or "[]")
    for m in mons:
        modes = []
        for s in m.get("availableModes", []):
            res, hz = s.replace("Hz", "").split("@")
            w, h = res.split("x")
            modes.append({"w": int(w), "h": int(h), "hz": float(hz), "id": f"{res}@{hz}"})
        desc = (m.get("description") or "").strip()
        out.append({"name": m["name"], "desc": desc, "make": m.get("make", ""), "model": m.get("model", ""),
                    "w": m["width"], "h": m["height"], "hz": round(m["refreshRate"], 2), "x": m["x"], "y": m["y"],
                    "scale": m["scale"], "disabled": m.get("disabled", False), "modes": modes,
                    "laptop": m["name"].startswith(("eDP", "LVDS", "DSI"))})
    return out


def apply(cfg):
    os.makedirs(BACK, exist_ok=True)
    os.makedirs(os.path.dirname(PREV), exist_ok=True)
    if os.path.exists(CONF):
        shutil.copy2(CONF, PREV)
        shutil.copy2(CONF, os.path.join(BACK, "monitors.lua." + time.strftime("%Y-%m-%d_%H%M%S")))
    lines = ["-- Written by Daimler Settings > Display. Older versions: ~/Backups/monitors/", ""]
    for m in cfg:
        lines += ["hl.monitor({", f'    output = "{m["name"]}",', f'    mode = "{m["mode"]}",',
                  f'    position = "{int(m["x"])}x{int(m["y"])}",', f'    scale = {m["scale"]},', "    vrr = 0", "})"]
    with open(CONF, "w") as f:
        f.write("\n".join(lines) + "\n")
    subprocess.run(["hyprctl", "reload"], capture_output=True)
    print(json.dumps({"ok": True}))


def revert():
    if os.path.exists(PREV):
        shutil.copy2(PREV, CONF)
        subprocess.run(["hyprctl", "reload"], capture_output=True)
        print(json.dumps({"ok": True}))
    else:
        print(json.dumps({"ok": False}))


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["get"]:
        print(json.dumps(get()))
    elif a[:1] == ["apply"] and len(a) == 2:
        apply(json.loads(a[1]))
    elif a[:1] == ["revert"]:
        revert()
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
