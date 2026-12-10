#!/usr/bin/env python3
"""Reopen your apps after a restart, on the workspaces they were on.

    session.py save        remember the open apps (~/.local/state/quickshell/daimler-session.json)
    session.py rotate      at login: set the last session aside (peek / restore use it)
    session.py peek        JSON {t, apps: [names]} of what would be reopened
    session.py restore     open them again (each on its first workspace, without switching to it)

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


if __name__ == "__main__":
    a = sys.argv[1:]
    {"save": save, "peek": peek, "restore": restore, "rotate": rotate}.get(a[0] if a else "", lambda: sys.exit(2))()
