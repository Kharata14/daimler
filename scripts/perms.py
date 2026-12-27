#!/usr/bin/env python3
"""What each Flatpak app may use, and switching it off or on (your own overrides, no password).

    perms.py list                      JSON [{id, name, asks: [...], on: [...], changed}] for every app
    perms.py set <app> <what> on|off   what: network | files | mic | camera
    perms.py reset <app>               back to what the app asked for

Only what an app asks for (in its own metadata) is listed. Switching off writes a Flatpak override
for you only (~/.local/share/flatpak/overrides), the same as `flatpak override --user`, and takes
effect the next time the app starts.
"""
import configparser
import json
import os
import re
import subprocess
import sys

KINDS = ("network", "files", "mic", "camera")
FILES = re.compile(r"^(host|host-os|host-etc|home|xdg-(download|documents|music|pictures|videos|desktop|public-share|templates)|~|/)")
APP = re.compile(r"^[A-Za-z0-9_.-]{3,255}$")
USER_OVR = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "flatpak", "overrides")


def run(*cmd, timeout=20):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return subprocess.CompletedProcess(cmd, 1, "", "")


def context(text):
    """[Context] of a Flatpak keyfile as {key: [values]} ("!x" kept as is)."""
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    cp.optionxform = str
    try:
        cp.read_string(text)
    except configparser.Error:
        return {}
    if not cp.has_section("Context"):
        return {}
    return {k: [v for v in cp.get("Context", k).split(";") if v] for k in cp.options("Context")}


def merge(base, ovr):
    """The app's own permissions with an override on top ("!x" takes x away)."""
    out = {k: list(v) for k, v in base.items()}
    for k, vals in ovr.items():
        cur = out.setdefault(k, [])
        for v in vals:
            if v.startswith("!"):
                cur[:] = [x for x in cur if x.split(":")[0] != v[1:].split(":")[0]]
            elif v.split(":")[0] not in [x.split(":")[0] for x in cur]:
                cur.append(v)
    return out


def kinds(ctx):
    """Which of network / files / mic / camera this context gives."""
    have = set()
    if "network" in ctx.get("shared", []):
        have.add("network")
    if any(FILES.match(f) for f in ctx.get("filesystems", [])):
        have.add("files")
    if "pulseaudio" in ctx.get("sockets", []):
        have.add("mic")
    if "all" in ctx.get("devices", []):
        have.add("camera")
    return have


def apps():
    out = run("flatpak", "list", "--app", "--columns=application,name").stdout
    return [l.split("\t") for l in out.splitlines() if "\t" in l and APP.match(l.split("\t")[0])]


def own(app):
    return context(run("flatpak", "info", "-M", app).stdout)


def user_override(app):
    try:
        with open(os.path.join(USER_OVR, app)) as f:
            return context(f.read())
    except OSError:
        return {}


def describe(app, name):
    base = own(app)
    ovr = user_override(app)
    asks = kinds(base)
    on = kinds(merge(base, ovr))
    return {"id": app, "name": name or app, "asks": [k for k in KINDS if k in asks],
            "on": [k for k in KINDS if k in on and k in asks], "changed": bool(ovr)}


def flags(app, what, on):
    base = own(app)
    if what == "network":
        return ["--share=network" if on else "--unshare=network"]
    if what == "mic":
        return ["--socket=pulseaudio" if on else "--nosocket=pulseaudio"]
    if what == "camera":
        return ["--device=all" if on else "--nodevice=all"]
    if what == "files":
        fs = [f for f in base.get("filesystems", []) if FILES.match(f)]
        return [("--filesystem=" if on else "--nofilesystem=") + f.split(":")[0] for f in fs]
    return []


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[:1] == ["list"]:
            print(json.dumps([describe(i, n) for i, n in apps()]))
        elif a[:1] == ["set"] and len(a) == 4 and APP.match(a[1]) and a[2] in KINDS and a[3] in ("on", "off"):
            f = flags(a[1], a[2], a[3] == "on")
            r = run("flatpak", "override", "--user", *f, a[1]) if f else None
            print(json.dumps({"ok": bool(r) and r.returncode == 0, "app": describe(a[1], "")}))
        elif a[:1] == ["reset"] and len(a) == 2 and APP.match(a[1]):
            r = run("flatpak", "override", "--user", "--reset", a[1])
            print(json.dumps({"ok": r.returncode == 0}))
        else:
            print(__doc__.strip())
            sys.exit(2)
    except Exception as e:   # noqa: BLE001
        print(json.dumps({"ok": False, "error": str(e)}))
