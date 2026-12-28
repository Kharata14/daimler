#!/usr/bin/env python3
"""Your own keyboard shortcuts (Settings › Keyboard › Your shortcuts).

    shortcuts.py list               JSON [{keys, kind, what, name}]
    shortcuts.py taken              JSON ["SUPER + A", …]: key combos already in use
    shortcuts.py add KEYS KIND WHAT NAME
                                    KIND: app (a .desktop id), web (an address), folder (a path),
                                    command (a shell command). Refused if KEYS are in use already
    shortcuts.py remove KEYS
    shortcuts.py pick-folder        a folder dialog: JSON {ok, path}

Kept in ~/.config/hypr/custom/daimler-shortcuts.json and written out as daimler-shortcuts.lua,
which Daimler's keys.lua reads (after all of its own shortcuts, which never change); then
Hyprland reloads its config so they work at once.
"""
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
DIR = os.path.join(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config", "hypr", "custom")
JSON = os.path.join(DIR, "daimler-shortcuts.json")
LUA = os.path.join(DIR, "daimler-shortcuts.lua")
MODS = {"SUPER": 64, "CTRL": 4, "ALT": 8, "SHIFT": 1}
KEY = re.compile(r"^[A-Z0-9]$|^F([1-9]|1[0-2])$|^(Space|Return|Comma|Period|Slash|Minus|Equal|Semicolon|Apostrophe|Grave|"
                 r"Backslash|BracketLeft|BracketRight|Delete|Insert|Home|End|Prior|Next|Up|Down|Left|Right)$")


def load():
    try:
        with open(JSON, encoding="utf-8") as f:
            d = json.load(f)
        return [x for x in d if isinstance(x, dict) and {"keys", "kind", "what"} <= set(x)]
    except (OSError, ValueError):
        return []


def norm(keys):
    """'super+shift + b' -> 'SUPER + SHIFT + B' (mods in a fixed order), or '' if it isn't valid."""
    parts = [p.strip() for p in keys.split("+") if p.strip()]
    if not parts:
        return ""
    key, mods = parts[-1], {p.upper() for p in parts[:-1]}
    key = key.upper() if len(key) == 1 else key[:1].upper() + key[1:]
    if not mods or not mods <= set(MODS) or not KEY.match(key):
        return ""
    if mods == {"SHIFT"}:                     # Shift + a letter is just typing a capital
        return ""
    return " + ".join([m for m in MODS if m in mods] + [key])


def mask(keys):
    *mods, key = keys.split(" + ")
    return sum(MODS[m] for m in mods), key.lower()


def taken():
    try:
        r = subprocess.run(["hyprctl", "binds", "-j"], capture_output=True, text=True, timeout=5)
        binds = json.loads(r.stdout or "[]")
    except (OSError, subprocess.SubprocessError, ValueError):
        binds = []
    mine = {mask(x["keys"]) for x in load()}
    out = set()
    for b in binds:
        k = (b.get("modmask", 0), str(b.get("key", "")).lower())
        if k[1] and k not in mine:
            out.add(k)
    return out


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def command(x):
    q = lambda s: "'" + s.replace("'", "'\\''") + "'"
    if x["kind"] == "app":
        return "gtk-launch " + q(x["what"]) if not x["what"].startswith("/") else "gio launch " + q(x["what"])
    if x["kind"] in ("web", "folder"):
        return "xdg-open " + q(x["what"])
    return x["what"]


def write(items):
    os.makedirs(DIR, exist_ok=True)
    tmp = JSON + ".new"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(items, f, indent=1, ensure_ascii=False)
    os.replace(tmp, JSON)
    lines = ["-- Your own shortcuts, from Daimler Settings › Keyboard (written by Daimler; edit them there)", "return {"]
    for x in items:
        lines.append("    { keys = %s, cmd = %s, name = %s }," % (lua_str(x["keys"]), lua_str(command(x)), lua_str(x.get("name") or x["what"])))
    lines.append("}")
    with open(LUA + ".new", "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(LUA + ".new", LUA)
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "reload"], capture_output=True, timeout=10)


def add(keys, kind, what, name):
    k = norm(keys)
    if not k:
        return {"ok": False, "error": "Use Super, Ctrl or Alt with a letter, number or F-key"}
    if kind not in ("app", "web", "folder", "command") or not what.strip() or len(what) > 500:
        return {"ok": False, "error": "Say what it should open"}
    what = what.strip()
    if kind == "web" and not re.match(r"^[a-z][a-z0-9+.-]*://", what):
        what = "https://" + what
    if kind == "folder":
        what = os.path.expanduser(what)
        if not os.path.isdir(what):
            return {"ok": False, "error": "There's no such folder"}
    if kind == "app" and not re.fullmatch(r"[\w.+-]+(\.desktop)?|/[^\0]+\.desktop", what):
        return {"ok": False, "error": "Choose an app from the list"}
    if mask(k) in taken():
        return {"ok": False, "error": k + " is already used by another shortcut"}
    items = [x for x in load() if x["keys"] != k]
    items.append({"keys": k, "kind": kind, "what": what, "name": " ".join(name.split())[:40]})
    write(items)
    return {"ok": True, "keys": k}


def main(a):
    if a[:1] == ["list"]:
        return load()
    if a[:1] == ["taken"]:
        return sorted(" + ".join([m for m in MODS if MODS[m] & mm] + [k.upper() if len(k) == 1 else k]) for mm, k in taken())
    if a[:1] == ["add"] and len(a) == 5:
        return add(*a[1:])
    if a[:1] == ["remove"] and len(a) == 2:
        items = [x for x in load() if x["keys"] != a[1]]
        write(items)
        return {"ok": True}
    if a[:1] == ["pick-folder"]:
        r = subprocess.run(["kdialog", "--getexistingdirectory", HOME, "--title", "Folder for the shortcut"], capture_output=True, text=True)
        p = r.stdout.strip()
        return {"ok": bool(p), "path": p}
    print(__doc__.strip())
    sys.exit(2)


if __name__ == "__main__":
    print(json.dumps(main(sys.argv[1:])))
