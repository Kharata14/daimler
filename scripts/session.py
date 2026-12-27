#!/usr/bin/env python3
"""Reopen your apps after a restart, on the workspaces they were on.

    session.py save        remember the open apps (~/.local/state/quickshell/daimler-session.json)
    session.py rotate      at login: set the last session aside (peek / restore use it)
    session.py peek        JSON {t, apps: [names]} of what would be reopened
    session.py restore     open them again (each on its first workspace, without switching to it)

Layouts (Settings › Layouts, and search): a named set of apps on their workspaces, opened in one go.
    session.py layouts                 JSON [{id, name, apps: [names], windows, spaces, t}]
    session.py layout-save <name> [id] the windows open now (over layout <id> if given)
    session.py layout-open <id>        open what's missing, each on its workspace; then go to the first
    session.py layout-rename <id> <name> / layout-remove <id>
Kept in ~/.config/daimler/layouts.json.

    session.py reopen <class> <initialClass> <workspace>   open a closed window's app again (Super+Shift+Z)

Screens (Settings › Display › When a screen is plugged in):
    session.py screen <monitor> <move: all|none> [layout id]
        a screen was just plugged in: move the laptop screen's workspaces to it (the one you were on
        stays the one you see), then open a layout there. Unplugging it brings them back by itself.

Daimler saves every 2 minutes and right before Log out / Restart / Shut down. An empty desktop only
replaces a saved session when it's still empty at the next save (so apps closing during a
shutdown don't wipe it).
"""
import configparser, glob, json, os, re, shlex, subprocess, sys, time

HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".local/state/quickshell/daimler-session.json")
LAST = os.path.join(HOME, ".local/state/quickshell/daimler-session-last.json")   # last login's, set aside at login
SKIP = re.compile(r"^(org\.quickshell|quickshell|scrcpy|atlas-log|daimlertest.*|xdg-desktop-portal.*|.*polkit.*|"
                  r"pinentry.*|steam_app_\d+|gamescope|.*\.exe|hyprland-share-picker|zenity|kdialog|"
                  r"org\.kde\.polkit.*|nm-connection-editor|)$", re.I)


def clients():
    try:
        return json.loads(subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True, timeout=5).stdout)
    except Exception:
        return None


def cmdline(pid):
    try:
        return [a for a in open(f"/proc/{pid}/cmdline").read().split("\0") if a]
    except OSError:
        return []


def desktop_entries():
    dirs = [os.path.join(HOME, ".local/share/applications"), "/usr/share/applications", "/usr/local/share/applications",
            os.path.join(HOME, ".local/share/flatpak/exports/share/applications"), "/var/lib/flatpak/exports/share/applications"]
    out = []
    for d in dirs:
        for f in glob.glob(os.path.join(d, "*.desktop")):
            cp = configparser.RawConfigParser(strict=False, interpolation=None)
            try:
                cp.read(f, encoding="utf-8")
                e = cp["Desktop Entry"]
            except Exception:
                continue
            if e.get("Type", "Application") != "Application" or e.get("NoDisplay", "false") == "true" or e.get("Hidden") == "true":
                if not e.get("StartupWMClass"):
                    continue
            exe = e.get("Exec", "")
            if not exe:
                continue
            out.append({"id": os.path.basename(f)[:-8], "name": e.get("Name", ""), "exec": exe,
                        "wm": e.get("StartupWMClass", "").lower(), "bin": os.path.basename((shlex.split(exe) or [""])[0]).lower()})
    return out


def find_entry(cls, init, argv, entries):
    keys = {k.lower() for k in (cls, init) if k}
    exe = os.path.basename(argv[0]).lower() if argv else ""
    for test in (lambda e: e["wm"] and e["wm"] in keys,
                 lambda e: e["id"].lower() in keys,
                 lambda e: any(e["id"].lower().endswith("." + k) or e["id"].lower().split(".")[-1] == k for k in keys),
                 lambda e: e["bin"] in keys,
                 lambda e: exe and e["bin"] == exe):
        for e in entries:
            if test(e):
                return e
    return None


def load():
    try:
        return json.load(open(STATE))
    except (OSError, ValueError):
        return {}


def save():
    cs = clients()
    if cs is None:
        return
    apps = {}
    for c in sorted(cs, key=lambda c: c.get("focusHistoryID", 99)):
        cls = c.get("class") or c.get("initialClass") or ""
        ws = (c.get("workspace") or {}).get("id", 0)
        if SKIP.match(cls) or ws <= 0:
            continue
        a = apps.setdefault(cls.lower(), {"class": cls, "initialClass": c.get("initialClass", ""), "title": c.get("title", ""),
                                          "argv": cmdline(c.get("pid", 0)), "ws": []})
        if ws not in a["ws"]:
            a["ws"].append(ws)
    old = load()
    now = int(time.time())
    if not apps and old.get("apps"):
        if not old.get("emptySince"):      # the first empty save: wait for a second one
            old["emptySince"] = now
            json.dump(old, open(STATE, "w"))
            return
    data = {"t": now, "apps": list(apps.values())}
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".new"
    json.dump(data, open(tmp, "w"), indent=1)
    os.replace(tmp, STATE)


def nice(a, entries):
    e = find_entry(a["class"], a.get("initialClass"), a.get("argv", []), entries)
    return (e["name"] if e else a["class"]), e


def rotate():
    """At login: what was open last time is set aside (new saves then don't overwrite it)."""
    if os.path.exists(STATE):
        os.replace(STATE, LAST)


def load_last():
    try:
        return json.load(open(LAST))
    except (OSError, ValueError):
        return load()


def peek():
    s = load_last()
    entries = desktop_entries()
    print(json.dumps({"t": s.get("t", 0), "apps": [nice(a, entries)[0] for a in s.get("apps", [])]}))


def restore():
    s = load_last()
    entries = desktop_entries()
    running = {(c.get("class") or "").lower() for c in (clients() or [])}
    done = []
    for a in s.get("apps", []):
        if a["class"].lower() in running:
            continue
        name, e = nice(a, entries)
        if e:
            cmd = re.sub(r"\s%[fFuUdDnNickvm]", "", e["exec"]).replace("%%", "%").strip()
        elif a.get("argv"):
            cmd = shlex.join(a["argv"])
        else:
            continue
        ws = (a.get("ws") or [0])[0]
        lua = f'hl.dsp.exec_cmd({json.dumps(cmd)}' + (f', {{ workspace = "{ws} silent" }})' if ws > 0 else ")")
        subprocess.run(["hyprctl", "dispatch", lua], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        done.append(name)
        time.sleep(0.3)
    print(json.dumps({"opened": done}))


LAYOUTS = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "daimler/layouts.json")


def layouts_load():
    try:
        return json.load(open(LAYOUTS))
    except (OSError, ValueError):
        return []


def layouts_keep(ls):
    os.makedirs(os.path.dirname(LAYOUTS), exist_ok=True)
    tmp = LAYOUTS + ".new"
    json.dump(ls, open(tmp, "w"), indent=1)
    os.replace(tmp, LAYOUTS)


def command_for(w, entries):
    e = find_entry(w["class"], w.get("initialClass"), w.get("argv", []), entries)
    if e:
        return (e["name"], re.sub(r"\s%[fFuUdDnNickvm]", "", e["exec"]).replace("%%", "%").strip())
    return (w["class"], shlex.join(w["argv"]) if w.get("argv") else "")


def layouts():
    entries = desktop_entries()
    out = []
    for l in layouts_load():
        names = []
        for w in l.get("windows", []):
            n = command_for(w, entries)[0]
            if n not in names:
                names.append(n)
        out.append({"id": l["id"], "name": l["name"], "apps": names, "windows": len(l.get("windows", [])),
                    "spaces": len({w["ws"] for w in l.get("windows", [])}), "t": l.get("t", 0)})
    print(json.dumps(out))


def layout_save(name, lid=None):
    cs = clients() or []
    wins = []
    for c in sorted(cs, key=lambda c: ((c.get("workspace") or {}).get("id", 0), c.get("at", [0, 0])[0], c.get("at", [0, 0])[1])):
        cls = c.get("class") or c.get("initialClass") or ""
        ws = (c.get("workspace") or {}).get("id", 0)
        if SKIP.match(cls) or ws <= 0:
            continue
        wins.append({"class": cls, "initialClass": c.get("initialClass", ""), "argv": cmdline(c.get("pid", 0)), "ws": ws})
    if not wins:
        print(json.dumps({"ok": False, "error": "No windows are open"}))
        return
    ls = layouts_load()
    old = next((l for l in ls if l["id"] == lid), None) if lid else None
    if old:
        old.update(windows=wins, t=int(time.time()))
    else:
        lid = "l%d" % int(time.time() * 1000)
        ls.append({"id": lid, "name": name.strip()[:40] or "Layout", "windows": wins, "t": int(time.time())})
    layouts_keep(ls)
    print(json.dumps({"ok": True, "id": lid, "windows": len(wins)}))


def layout_open(lid):
    l = next((l for l in layouts_load() if l["id"] == lid), None)
    if not l:
        print(json.dumps({"ok": False, "error": "No such layout"}))
        return
    entries = desktop_entries()
    def app_key(cls, init, argv):   # the app (its .desktop entry), or else the window class
        e = find_entry(cls, init, argv, entries)
        return e["id"] if e else (cls or "").lower()
    have = {}   # (app, workspace) -> how many are open there already
    for c in clients() or []:
        k = (app_key(c.get("class"), c.get("initialClass"), cmdline(c.get("pid", 0))), (c.get("workspace") or {}).get("id", 0))
        have[k] = have.get(k, 0) + 1
    opened = []
    for w in l.get("windows", []):
        k = (app_key(w["class"], w.get("initialClass"), w.get("argv", [])), w["ws"])
        if have.get(k, 0) > 0:          # already there: not a second one
            have[k] -= 1
            continue
        name, cmd = command_for(w, entries)
        if not cmd:
            continue
        lua = f'hl.dsp.exec_cmd({json.dumps(cmd, ensure_ascii=False)}, {{ workspace = "{int(w["ws"])} silent" }})'
        subprocess.run(["hyprctl", "dispatch", lua], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        opened.append(name)
        time.sleep(0.35)                # in order, so tiled windows line up as they were
    first = min((w["ws"] for w in l.get("windows", [])), default=0)
    if first > 0:
        subprocess.run(["hyprctl", "dispatch", f"hl.dsp.focus({{ workspace = {int(first)} }})"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(json.dumps({"ok": True, "opened": opened}))


def layout_edit(lid, name=None, remove=False):
    ls = layouts_load()
    if remove:
        ls = [l for l in ls if l["id"] != lid]
    else:
        for l in ls:
            if l["id"] == lid:
                l["name"] = name.strip()[:40] or l["name"]
    layouts_keep(ls)
    print(json.dumps({"ok": True}))


def reopen(cls, init, ws):
    w = {"class": cls, "initialClass": init, "argv": []}
    if SKIP.match(cls):
        print(json.dumps({"ok": False}))
        return
    name, cmd = command_for(w, desktop_entries())
    if not cmd or cmd == cls and not find_entry(cls, init, [], desktop_entries()):
        print(json.dumps({"ok": False, "error": "Don't know how to open " + cls}))
        return
    ws = int(ws)
    if ws > 0:
        subprocess.run(["hyprctl", "dispatch", f"hl.dsp.focus({{ workspace = {ws} }})"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    lua = f'hl.dsp.exec_cmd({json.dumps(cmd, ensure_ascii=False)}' + (f', {{ workspace = "{ws}" }})' if ws > 0 else ")")
    subprocess.run(["hyprctl", "dispatch", lua], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(json.dumps({"ok": True, "name": name}, ensure_ascii=False))


def screen(mon, move, lid):
    def hypr(lua):
        subprocess.run(["hyprctl", "dispatch", lua], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    def j(what):
        try:
            return json.loads(subprocess.run(["hyprctl", what, "-j"], capture_output=True, text=True, timeout=5).stdout or "[]")
        except Exception:
            return []
    mons = j("monitors")
    if not any(m.get("name") == mon for m in mons):
        print(json.dumps({"ok": False, "error": "That screen isn't connected"}))
        return
    moved = []
    if move == "all":
        laptop = {m["name"] for m in mons if m["name"].startswith(("eDP", "LVDS", "DSI"))} \
            or {m["name"] for m in mons if m["name"] != mon}      # a desktop: from the other screens
        seen = next((m["activeWorkspace"]["id"] for m in mons if m["name"] in laptop and m.get("focused")), 0) \
            or next((m["activeWorkspace"]["id"] for m in mons if m["name"] in laptop), 0)
        for w in sorted(j("workspaces"), key=lambda w: w["id"]):
            if w["id"] > 0 and w.get("monitor") in laptop and (w.get("windows") or w["id"] == seen):
                hypr(f'hl.dsp.workspace.move({{ workspace = {int(w["id"])}, monitor = {json.dumps(mon)} }})')
                moved.append(w["id"])
        if seen in moved:
            hypr(f"hl.dsp.focus({{ workspace = {int(seen)} }})")
    if not moved:
        hypr(f"hl.dsp.focus({{ monitor = {json.dumps(mon)} }})")
    if lid:
        layout_open(lid)
    else:
        print(json.dumps({"ok": True, "moved": moved}))


if __name__ == "__main__":
    a = sys.argv[1:]
    cmd = a[0] if a else ""
    if cmd == "layouts":
        layouts()
    elif cmd == "layout-save" and len(a) in (2, 3):
        layout_save(a[1], a[2] if len(a) == 3 else None)
    elif cmd == "layout-open" and len(a) == 2:
        layout_open(a[1])
    elif cmd == "layout-rename" and len(a) == 3:
        layout_edit(a[1], name=a[2])
    elif cmd == "screen" and len(a) in (3, 4):
        screen(a[1], a[2], a[3] if len(a) == 4 else "")
    elif cmd == "reopen" and len(a) == 4:
        reopen(a[1], a[2], a[3])
    elif cmd == "layout-remove" and len(a) == 2:
        layout_edit(a[1], remove=True)
    else:
        {"save": save, "peek": peek, "restore": restore, "rotate": rotate}.get(cmd, lambda: sys.exit(2))()
