#!/usr/bin/env python3
"""The laptop screen's refresh rate on battery (Settings › Battery & power).

    refresh.py low       the built-in screen to its lowest rate at the same size (e.g. 144 -> 60 Hz)
    refresh.py restore   back to what it was

Only for now: nothing is written to monitors.lua, and what it was is kept in $XDG_RUNTIME_DIR, so a
restart of the laptop is back to normal anyway. External screens are left alone.
"""
import json
import os
import re
import subprocess
import sys

KEEP = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "daimler-refresh.json")


def monitors():
    try:
        return json.loads(subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True, timeout=5).stdout)
    except Exception:
        return []


def apply(m, mode):
    lua = (f'hl.monitor({{ output = {json.dumps(m["name"])}, mode = "{mode}", position = "{m["x"]}x{m["y"]}", '
           f'scale = {m["scale"]}, transform = {m.get("transform", 0)}, vrr = {1 if m.get("vrr") else 0} }})')
    return subprocess.run(["hyprctl", "eval", lua], capture_output=True, text=True, timeout=5).stdout.strip() == "ok"


def low():
    kept = load()
    done = []
    for m in monitors():
        if not m["name"].startswith(("eDP", "LVDS", "DSI")):
            continue
        rates = []
        for a in m.get("availableModes", []):
            r = re.match(r"(\d+)x(\d+)@([\d.]+)Hz", a)
            if r and int(r[1]) == m["width"] and int(r[2]) == m["height"]:
                rates.append(float(r[3]))
        slow = min((r for r in rates if r >= 48), default=None)
        if slow is None or slow >= m["refreshRate"] - 1:
            continue
        kept.setdefault(m["name"], f'{m["width"]}x{m["height"]}@{m["refreshRate"]:.2f}')
        if apply(m, f'{m["width"]}x{m["height"]}@{slow:.2f}'):
            done.append(f'{m["name"]} {slow:.0f} Hz')
    save(kept)
    print(json.dumps({"ok": True, "now": done}))


def restore():
    kept = load()
    for m in monitors():
        if m["name"] in kept:
            apply(m, kept.pop(m["name"]))
    save(kept)
    print(json.dumps({"ok": True}))


def load():
    try:
        return json.load(open(KEEP))
    except (OSError, ValueError):
        return {}


def save(d):
    if d:
        json.dump(d, open(KEEP, "w"))
    elif os.path.exists(KEEP):
        os.remove(KEEP)


if __name__ == "__main__":
    {"low": low, "restore": restore}.get(sys.argv[1] if len(sys.argv) > 1 else "", lambda: sys.exit(2))()
