#!/usr/bin/env python3
"""Touchpad gestures you choose (Settings › Mouse & touchpad › Gestures).

    gestures.py get                  JSON {slot: action} for every slot (defaults filled in)
    gestures.py set <slot> <action>  remember it and reload Hyprland, which reads
                                     ~/.config/hypr/custom/daimler-gestures.lua (hypr/look.lua);
                                     the desktop reads the .json next to it (services/Gesture.qml)
    gestures.py reset                back to Daimler's own gestures

Slots: 3 or 4 fingers, then side (left or right), up, down, in (pinch in) or out (pinch out).
"""
import json, os, subprocess, sys

HOME = os.path.expanduser("~")
DIR = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "hypr/custom")
LUA, JSON = os.path.join(DIR, "daimler-gestures.lua"), os.path.join(DIR, "daimler-gestures.json")

DEFAULTS = {"3side": "move", "3up": "move", "3down": "move", "3in": "fullscreen", "3out": "fullscreen",
            "4side": "workspace", "4up": "library", "4down": "cc", "4in": "none", "4out": "none"}
# things that follow the fingers only work on a swipe; changing workspace only sideways
FOLLOW = {"move", "resize"}
ONCE = {"none", "fullscreen", "float", "close", "library", "cc", "overview", "scratchpad", "screenshot",
        "media", "lock", "lightDark"}


def allowed(slot):
    kind = slot[1:]
    if kind == "side":
        return FOLLOW | {"workspace"} | ONCE
    if kind in ("up", "down"):
        return FOLLOW | ONCE
    return ONCE


def load():
    out = dict(DEFAULTS)
    try:
        saved = json.load(open(JSON))
    except (OSError, ValueError):
        saved = {}
    for k, v in saved.items():
        if k in DEFAULTS and v in allowed(k):
            out[k] = v
    return out


def save(g):
    os.makedirs(DIR, exist_ok=True)
    for path, text in ((JSON, json.dumps(g, indent=1) + "\n"),
                       (LUA, "-- Written by Daimler Settings › Mouse & touchpad › Gestures. Edit there, not here.\n"
                             "return { " + ", ".join(f'["{k}"] = "{v}"' for k, v in g.items()) + " }\n")):
        tmp = path + ".new"
        with open(tmp, "w") as f:
            f.write(text)
        os.replace(tmp, path)


def reload():
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return True
    try:
        return subprocess.run(["hyprctl", "reload"], capture_output=True, text=True, timeout=5).stdout.strip() == "ok"
    except (OSError, subprocess.SubprocessError):
        return False


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["get"]:
        print(json.dumps(load()))
    elif a[:1] == ["set"] and len(a) == 3 and a[1] in DEFAULTS:
        if a[2] not in allowed(a[1]):
            print(json.dumps({"ok": False, "error": "That doesn't work as this gesture"}))
            sys.exit(0)
        g = load()
        g[a[1]] = a[2]
        save(g)
        print(json.dumps({"ok": reload(), **g}))
    elif a[:1] == ["reset"]:
        save(dict(DEFAULTS))
        print(json.dumps({"ok": reload(), **DEFAULTS}))
    else:
        sys.exit(2)
