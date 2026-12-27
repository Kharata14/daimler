#!/usr/bin/env python3
"""System facts and small system changes for Daimler Settings. Prints JSON.

    sysinfo.py about                      OS, kernel, CPU, GPU, memory, disk, uptime
    sysinfo.py defaults                   default app per kind + the apps that can do it
    sysinfo.py setdefault <kind> <id>     make <id>.desktop the default for that kind
    sysinfo.py autostart                  apps that start when you log in
    sysinfo.py setautostart <id> on|off   (off = a user override with Hidden=true; on = remove it)
    sysinfo.py storage                    disks + the biggest folders in your home
"""
import configparser
import glob
import json
import os
import platform
import re
import shutil
import subprocess
import sys

HOME = os.path.expanduser("~")
APP_DIRS = [os.path.join(HOME, ".local/share/applications"), "/usr/share/applications",
            os.path.join(HOME, ".local/share/flatpak/exports/share/applications"), "/var/lib/flatpak/exports/share/applications"]
KINDS = {   # kind: (label, icon, mime types it covers)
    "browser": ("Web browser", "language", ["x-scheme-handler/https", "x-scheme-handler/http", "text/html"]),
    "files": ("Files", "folder", ["inode/directory"]),
    "mail": ("Email", "mail", ["x-scheme-handler/mailto"]),
    "image": ("Photos", "image", ["image/png", "image/jpeg", "image/webp", "image/gif"]),
    "video": ("Videos", "movie", ["video/mp4", "video/x-matroska", "video/webm"]),
    "music": ("Music", "music_note", ["audio/mpeg", "audio/flac", "audio/ogg"]),
    "pdf": ("PDF documents", "picture_as_pdf", ["application/pdf"]),
    "text": ("Text files", "description", ["text/plain"]),
    "terminal": ("Terminal", "terminal", []),
}


def sh(*cmd, timeout=6) -> str:
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def entries() -> dict:
    out = {}
    for d in APP_DIRS:
        for f in sorted(glob.glob(d + "/*.desktop")):
            did = os.path.basename(f)
            if did in out:
                continue
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(f, encoding="utf-8")
                e = cp["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            out[did] = {"id": did, "name": e.get("Name", did), "icon": e.get("Icon", ""),
                        "mime": [m for m in e.get("MimeType", "").split(";") if m],
                        "cats": e.get("Categories", ""), "hidden": e.get("NoDisplay", "").lower() == "true",
                        "term": e.get("Terminal", "").lower() == "true"}
    return out


def about() -> dict:
    osr = {}
    try:
        for line in open("/etc/os-release"):
            k, _, v = line.strip().partition("=")
            osr[k] = v.strip('"')
    except OSError:
        pass
    cpu = ""
    try:
        cpu = next(l.split(":", 1)[1].strip() for l in open("/proc/cpuinfo") if l.startswith("model name"))
    except (OSError, StopIteration):
        pass
    gpus = [l.split(": ", 1)[-1] for l in sh("lspci").splitlines() if "VGA" in l or "3D controller" in l]
    mem = 0
    try:
        mem = int(next(l.split()[1] for l in open("/proc/meminfo") if l.startswith("MemTotal"))) * 1024
    except (OSError, StopIteration):
        pass
    du = shutil.disk_usage("/")
    up = float(open("/proc/uptime").read().split()[0]) if os.path.exists("/proc/uptime") else 0
    # the version install.sh recorded (and the commit, from a git checkout)
    try:
        with open(os.path.join(os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state", "daimler", "installed.json")) as f:
            ins = json.load(f)
    except (OSError, ValueError):
        ins = {}
    try:
        with open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "VERSION")) as f:
            ver = f.read().strip()
    except OSError:
        ver = ins.get("version", "")
    daimler = ver + (" · " + ins["commit"] if ins.get("commit") else "")
    return {"os": osr.get("PRETTY_NAME", "Linux"), "kernel": platform.release(), "host": platform.node(),
            "model": open("/sys/devices/virtual/dmi/id/product_name").read().strip() if os.path.exists("/sys/devices/virtual/dmi/id/product_name") else "",
            "cpu": cpu, "gpus": [(re.findall(r"\[([^\]]+)\]", g) or [g])[-1] for g in gpus],
            "memory": mem, "disk": [du.used, du.total], "uptime": up, "daimler": daimler,
            "hyprland": sh("hyprctl", "version", "-j") and json.loads(sh("hyprctl", "version", "-j")).get("tag", "")}


def defaults() -> list:
    ents = entries()
    out = []
    for kind, (label, icon, mimes) in KINDS.items():
        if kind == "terminal":
            cur = os.environ.get("TERMINAL", "")
            opts = [e for e in ents.values() if "TerminalEmulator" in e["cats"] and not e["hidden"]]
            curid = next((e["id"] for e in opts if cur and cur in e["id"].lower()), "")
        else:
            curid = sh("xdg-mime", "query", "default", mimes[0])
            # terminal programs (micro, vim…) only make sense for text files
            opts = [e for e in ents.values() if not e["hidden"] and any(m in e["mime"] for m in mimes)
                    and (kind == "text" or not e["term"])]
        opts.sort(key=lambda e: e["name"].lower())
        out.append({"kind": kind, "label": label, "icon": icon, "current": curid,
                    "options": [{"id": e["id"], "name": e["name"], "icon": e["icon"]} for e in opts]})
    return out


def setdefault(kind: str, did: str) -> dict:
    if kind not in KINDS or not did.endswith(".desktop"):
        return {"ok": False}
    if kind == "terminal":   # Daimler and Hyprland read $TERMINAL from the environment config
        conf = os.path.join(HOME, ".config/environment.d/50-terminal.conf")
        os.makedirs(os.path.dirname(conf), exist_ok=True)
        with open(conf, "w") as f:
            f.write(f"TERMINAL={did[:-8].split('.')[-1].lower()}\n")
        return {"ok": True, "note": "applies after logging in again"}
    for m in KINDS[kind][2]:
        sh("xdg-mime", "default", did, m)
    return {"ok": True}


def autostart() -> list:
    found = {}
    for d in ["/etc/xdg/autostart", os.path.join(HOME, ".config/autostart")]:   # user files override system ones
        for f in sorted(glob.glob(d + "/*.desktop")):
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(f, encoding="utf-8")
                e = cp["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            did = os.path.basename(f)
            only = e.get("OnlyShowIn", "")
            prev = found.get(did, {})
            found[did] = {"id": did, "name": e.get("Name", prev.get("name", did)), "icon": e.get("Icon", prev.get("icon", "")),
                          "comment": e.get("Comment", prev.get("comment", "")),
                          "on": e.get("Hidden", "").lower() != "true" and e.get("X-GNOME-Autostart-enabled", "true").lower() != "false",
                          "user": d.startswith(HOME), "system": prev.get("system", not d.startswith(HOME)),
                          "only": only}
    # desktop-environment specific helpers (KDE/GNOME only) don't run here anyway: leave them out
    return sorted((a for a in found.values() if not a["only"] or "Hyprland" in a["only"]), key=lambda a: a["name"].lower())


def setautostart(did: str, on: bool) -> dict:
    user = os.path.join(HOME, ".config/autostart", os.path.basename(did))
    system = os.path.join("/etc/xdg/autostart", os.path.basename(did))
    if on:
        if os.path.exists(system) and os.path.exists(user):
            os.remove(user)                          # back to the system's own entry
        elif os.path.exists(user):
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            cp.optionxform = str
            cp.read(user, encoding="utf-8")
            cp["Desktop Entry"]["Hidden"] = "false"
            with open(user, "w") as f:
                cp.write(f, space_around_delimiters=False)
    else:
        os.makedirs(os.path.dirname(user), exist_ok=True)
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        cp.optionxform = str
        cp.read(user if os.path.exists(user) else system, encoding="utf-8")
        if "Desktop Entry" not in cp:
            return {"ok": False}
        cp["Desktop Entry"]["Hidden"] = "true"
        with open(user, "w") as f:
            cp.write(f, space_around_delimiters=False)
    return {"ok": True}


def storage() -> dict:
    disks, seen = [], set()
    for line in sh("df", "-B1", "--output=source,target,used,size", "-x", "tmpfs", "-x", "devtmpfs", "-x", "efivarfs").splitlines()[1:]:
        src, tgt, used, size = line.split()[:4]
        if src in seen or not src.startswith("/dev/") or tgt.startswith(("/boot", "/var", "/srv", "/root")):
            continue
        seen.add(src)
        disks.append({"mount": tgt, "used": int(used), "size": int(size)})
    big = []
    for line in sh("du", "-x", "-b", "-d1", HOME, timeout=25).splitlines():
        try:
            n, p = line.split("\t", 1)
        except ValueError:
            continue
        if p != HOME:
            big.append({"path": p, "name": os.path.basename(p), "size": int(n)})
    big.sort(key=lambda b: -b["size"])
    cache = sum(os.path.getsize(f) for f in glob.glob("/var/cache/pacman/pkg/*") if os.path.isfile(f))
    return {"disks": disks, "folders": big[:10], "pkgcache": cache}


def backups() -> list:
    """Daimler desktop snapshots (desktop-snapshot), newest first."""
    import glob, re
    out = []
    for f in sorted(glob.glob(os.path.expanduser("~/Backups/daimler/daimler_*.tar.gz")), reverse=True):
        b = os.path.basename(f)
        m = re.match(r"glass_(\d{4})-(\d\d)-(\d\d)_(\d\d)(\d\d)_?(.*)\.tar\.gz$", b)
        if not m:
            continue
        y, mo, d, hh, mm, note = m.groups()
        out.append({"file": b, "date": f"{int(d)} {['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][int(mo) - 1]} {y}, {hh}:{mm}",
                    "note": note.replace("-", " ").strip() or "Saved", "size": f"{os.path.getsize(f) / 1e6:.1f} MB"})
    return out


def main():
    a = sys.argv[1:] or [""]
    cmd = a[0]
    if cmd == "about":
        r = about()
    elif cmd == "defaults":
        r = defaults()
    elif cmd == "setdefault" and len(a) == 3:
        r = setdefault(a[1], a[2])
    elif cmd == "autostart":
        r = autostart()
    elif cmd == "setautostart" and len(a) == 3:
        r = setautostart(a[1], a[2] == "on")
    elif cmd == "storage":
        r = storage()
    elif cmd == "backups":
        r = backups()
    else:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    print(json.dumps(r))


if __name__ == "__main__":
    main()
