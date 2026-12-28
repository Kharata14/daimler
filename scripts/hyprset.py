#!/usr/bin/env python3
"""Hyprland options Daimler Settings can change (mouse, touchpad, keyboard, zoom, motion, colour filter).

    hyprset.py get                  JSON {option: value} for every option below (what Hyprland uses now)
    hyprset.py set <option> <value> remember it in ~/.config/hypr/custom/daimler-settings.lua (loaded at login
                                    after your own settings) and apply it right away (hyprctl eval)
    hyprset.py reset <option>       forget Daimler's value (your own config's value applies after the next login)
    hyprset.py keys                 JSON {name: on} of the Windows-style shortcuts (Settings › Keyboard)
    hyprset.py key <name> <on|off>  turn one on or off: ~/.config/hypr/custom/daimler-keys.lua, read by
                                    Daimler's keys.lua; Hyprland reloads its config to use it right away
    hyprset.py mouse                JSON {findCursor, findCursorScale} (shake to find the cursor)
    hyprset.py mouse-set <name> <value>   ~/.config/hypr/custom/daimler-mouse.lua, then a reload
    hyprset.py windows              JSON {newApps}: where new apps open ("here" or "new", an empty workspace)
    hyprset.py windows-set newApps <here|new>   ~/.config/hypr/custom/daimler-windows.lua (hypr/rules.lua
                                    reads it), then a reload

Only options in OPTIONS can be set. Your own config files are never edited.
"""
import json, os, re, subprocess, sys

HOME = os.path.expanduser("~")
LUA = os.path.join(HOME, ".config/hypr/custom/daimler-settings.lua")
STATE = os.path.join(HOME, ".config/hypr/custom/daimler-settings.json")
OPTIONS = {   # option -> type
    "input:sensitivity": float, "input:accel_profile": str, "input:left_handed": bool,
    "input:natural_scroll": bool, "input:scroll_factor": float,
    "input:repeat_delay": int, "input:repeat_rate": int,
    "input:touchpad:natural_scroll": bool, "input:touchpad:tap-to-click": bool,
    "input:touchpad:disable_while_typing": bool, "input:touchpad:scroll_factor": float,
    "input:touchpad:clickfinger_behavior": bool,
    "cursor:zoom_factor": float, "animations:enabled": bool, "decoration:screen_shader": str,
    # Settings › Style (scripts/theme.py sets these): corners, gaps, borders, dimming
    "decoration:rounding": int, "general:gaps_in": int, "general:gaps_out": int, "general:border_size": int,
    "decoration:dim_inactive": bool, "decoration:dim_strength": float,
}

KEYS_LUA = os.path.join(HOME, ".config/hypr/custom/daimler-keys.lua")
KEYS = ("altTab", "altF4", "windowKeys", "search", "print")   # see the end of hypr/keys.lua


def hyprctl(*a):
    try:
        return subprocess.run(["hyprctl", *a], capture_output=True, text=True, timeout=4).stdout
    except Exception:
        return ""


def get(opt):
    out = hyprctl("getoption", opt)
    m = re.search(r"^(int|float|str|bool|custom type)\s*:\s*(.*)$", out, re.M)
    if not m:
        return None
    t, v = m.groups()
    v = v.strip()
    typ = OPTIONS[opt]
    try:
        if typ is bool:
            return v not in ("0", "false", "")
        if typ is int:
            return int(float(v))
        if typ is float:
            return float(v)
        return "" if v in ("[[EMPTY]]", "") else v
    except ValueError:
        return v


def lua_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    return json.dumps(str(v))


def lua_table(state):
    tree = {}
    for k, v in state.items():
        node = tree
        parts = k.split(":")
        for p in parts[:-1]:
            node = node.setdefault(p, {})
        node[parts[-1]] = v

    def emit(d, ind):
        lines = []
        for k, v in d.items():
            key = k.replace("-", "_")      # the Lua config spells tap-to-click as tap_to_click
            if isinstance(v, dict):
                lines.append(f"{ind}{key} = {{\n{emit(v, ind + '    ')}\n{ind}}},")
            else:
                lines.append(f"{ind}{key} = {lua_value(v)},")
        return "\n".join(lines)
    return "hl.config({\n" + emit(tree, "    ") + "\n})\n"


def load():
    try:
        return json.load(open(STATE))
    except (OSError, ValueError):
        return {}


def save(state):
    os.makedirs(os.path.dirname(LUA), exist_ok=True)
    json.dump(state, open(STATE, "w"), indent=1)
    with open(LUA, "w") as f:
        f.write("-- Written by Daimler Settings (mouse, touchpad, accessibility). Edit there, not here.\n")
        if state:
            f.write(lua_table(state))
    # Daimler's hyprland.lua loads this file after your own settings


def coerce(opt, raw):
    t = OPTIONS[opt]
    if t is bool:
        return raw.lower() in ("1", "true", "yes", "on")
    if t is int:
        return int(float(raw))
    if t is float:
        return float(raw)
    return raw

MOUSE_LUA = os.path.join(HOME, ".config/hypr/custom/daimler-mouse.lua")
MOUSE = {"findCursor": True, "findCursorScale": 3}        # the defaults (see the end of hypr/keys.lua)


def mouse_load():
    out = dict(MOUSE)
    try:
        text = open(MOUSE_LUA).read()
    except OSError:
        return out
    m = re.search(r"\bfindCursor\s*=\s*(true|false)\b", text)
    if m:
        out["findCursor"] = m.group(1) == "true"
    m = re.search(r"\bfindCursorScale\s*=\s*([\d.]+)", text)
    if m:
        out["findCursorScale"] = max(1.5, min(5.0, float(m.group(1))))
    return out


def mouse_save(o):
    os.makedirs(os.path.dirname(MOUSE_LUA), exist_ok=True)
    tmp = MOUSE_LUA + ".new"
    with open(tmp, "w") as f:
        f.write("-- Written by Daimler Settings › Mouse & touchpad. Edit there, not here.\n")
        f.write("return { findCursor = %s, findCursorScale = %g }\n" % ("true" if o["findCursor"] else "false", o["findCursorScale"]))
    os.replace(tmp, MOUSE_LUA)

WIN_LUA = os.path.join(HOME, ".config/hypr/custom/daimler-windows.lua")
WIN = {"newApps": ("here", "new")}                        # the first is the default


def win_load():
    out = {k: v[0] for k, v in WIN.items()}
    try:
        text = open(WIN_LUA).read()
    except OSError:
        return out
    for k, allowed in WIN.items():
        m = re.search(r'\b%s\s*=\s*"(\w+)"' % k, text)
        if m and m.group(1) in allowed:
            out[k] = m.group(1)
    return out


def win_save(o):
    os.makedirs(os.path.dirname(WIN_LUA), exist_ok=True)
    tmp = WIN_LUA + ".new"
    with open(tmp, "w") as f:
        f.write("-- Written by Daimler Settings › Desktop & dock › Windows. Edit there, not here.\n")
        f.write("return { " + ", ".join(f'{k} = "{o[k]}"' for k in WIN) + " }\n")
    os.replace(tmp, WIN_LUA)


def keys_load():
    try:
        text = open(KEYS_LUA).read()
    except OSError:
        return {}
    return {k: True for k in KEYS if re.search(r"\b%s\s*=\s*true\b" % k, text)}


def keys_save(on):
    os.makedirs(os.path.dirname(KEYS_LUA), exist_ok=True)
    tmp = KEYS_LUA + ".new"
    with open(tmp, "w") as f:
        f.write("-- Written by Daimler Settings › Keyboard › Windows-style shortcuts. Edit there, not here.\n")
        f.write("return { " + ", ".join(f"{k} = true" for k in KEYS if on.get(k)) + " }\n")
    os.replace(tmp, KEYS_LUA)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["keys"]:
        print(json.dumps({k: keys_load().get(k, False) for k in KEYS}))
        sys.exit(0)
    if a[:1] == ["key"] and len(a) == 3 and (a[1] in KEYS or a[1] == "all"):
        on = keys_load()
        for k in (KEYS if a[1] == "all" else [a[1]]):
            on[k] = a[2] in ("1", "true", "on")
        keys_save(on)
        out = hyprctl("reload").strip()
        print(json.dumps({"ok": out == "ok", **{k: on.get(k, False) for k in KEYS}}))
        sys.exit(0)
    if a[:1] == ["mouse"]:
        print(json.dumps(mouse_load()))
        sys.exit(0)
    if a[:1] == ["mouse-set"] and len(a) == 3 and a[1] in MOUSE:
        o = mouse_load()
        if a[1] == "findCursor":
            o[a[1]] = a[2] in ("1", "true", "on")
        else:
            try:
                o[a[1]] = max(1.5, min(5.0, float(a[2])))
            except ValueError:
                sys.exit(2)
        mouse_save(o)
        out = hyprctl("reload").strip()
        print(json.dumps({"ok": out == "ok", **o}))
        sys.exit(0)
    if a[:1] == ["windows"]:
        print(json.dumps(win_load()))
        sys.exit(0)
    if a[:1] == ["windows-set"] and len(a) == 3 and a[1] in WIN and a[2] in WIN[a[1]]:
        o = win_load()
        o[a[1]] = a[2]
        win_save(o)
        out = hyprctl("reload").strip()
        print(json.dumps({"ok": out == "ok", **o}))
        sys.exit(0)
    if a[:1] == ["get"]:
        print(json.dumps({o: get(o) for o in OPTIONS}))
    elif a[:1] == ["set"] and len(a) == 3 and a[1] in OPTIONS:
        st = load()
        st[a[1]] = coerce(a[1], a[2])
        save(st)
        out = hyprctl("eval", lua_table({a[1]: st[a[1]]}))
        print(json.dumps({"ok": out.strip() == "ok", "value": st[a[1]], "error": "" if out.strip() == "ok" else out.strip()[:200]}))
    elif a[:1] == ["reset"] and len(a) == 2 and a[1] in OPTIONS:
        st = load()
        st.pop(a[1], None)
        save(st)
        print(json.dumps({"ok": True}))
    else:
        sys.exit(2)
