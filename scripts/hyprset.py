#!/usr/bin/env python3
"""Hyprland options Daimler Settings can change (mouse, touchpad, keyboard, zoom, motion, colour filter).

    hyprset.py get                  JSON {option: value} for every option below (what Hyprland uses now)
    hyprset.py set <option> <value> remember it in ~/.config/hypr/custom/daimler-settings.lua (loaded at login
                                    after your own settings) and apply it right away (hyprctl eval)
    hyprset.py reset <option>       forget Daimler's value (your own config's value applies after the next login)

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
}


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


if __name__ == "__main__":
    a = sys.argv[1:]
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
