#!/usr/bin/env python3
"""Daimler Store backend: apps from the official repos, the AUR (community), Flathub and AppImages.
Prints JSON (one object, or JSON lines for `run`).

    store.py installed                  your apps (what's in the app library) and where they came from
    store.py updates                    updates waiting (system, AUR, Flatpak)
    store.py search <words>             find apps in all three
    store.py inspect <file>             what a downloaded installer is and how to install it
    store.py downloads                  installer files in ~/Downloads
    store.py run install <src> <name>   src: repo | aur | flatpak | file | appimage
    store.py run remove <src> <name>    src: pacman | flatpak | appimage
    store.py run update                 everything

Changes to the system ask for your password through the desktop's own prompt (pkexec).
"""
import configparser
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request

HOME = os.path.expanduser("~")
APPIMAGES = os.path.join(HOME, "Applications")
USER_APPS = os.path.join(HOME, ".local/share/applications")
APP_DIRS = [USER_APPS, "/usr/share/applications", os.path.join(HOME, ".local/share/flatpak/exports/share/applications"),
            "/var/lib/flatpak/exports/share/applications"]
QS = shutil.which("qs") or "qs"
# never offered for removal from here: the desktop and the system itself
PROTECTED = re.compile(r"^(linux.*|systemd.*|glibc|pacman|sudo|polkit|hyprland|quickshell.*|pipewire.*|wireplumber|networkmanager|"
                       r"mesa|nvidia.*|xdg-desktop-portal.*|sddm|plasma.*|kitty|dolphin|python|bash|fish|zsh|coreutils|grub|limine.*|cachyos.*)$")
INSTALLER_EXT = (".pkg.tar.zst", ".pkg.tar.xz", ".appimage", ".deb", ".rpm", ".flatpakref", ".flatpak")


C_ENV = dict(os.environ, LC_ALL="C")   # plain English, dot decimals: easy to read back


def sh(*cmd, timeout=30, env=None) -> tuple[int, str]:
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=env or C_ENV)
        return p.returncode, p.stdout
    except (OSError, subprocess.SubprocessError):
        return 1, ""


def entry(path: str) -> dict | None:
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        cp.read(path, encoding="utf-8")
        e = cp["Desktop Entry"]
    except (configparser.Error, KeyError, UnicodeDecodeError):
        return None
    if e.get("Type") != "Application" or e.get("NoDisplay", "").lower() == "true" or e.get("Hidden", "").lower() == "true":
        return None
    return {"name": e.get("Name", ""), "icon": e.get("Icon", ""), "desc": e.get("Comment", "") or e.get("GenericName", ""),
            "appimage": e.get("X-Daimler-AppImage") or e.get("X-Glass-AppImage", ""), "exec": e.get("Exec", "")}


# ------------------------------------------------------------------ installed
def installed() -> list:
    files, seen = {}, set()
    for d in APP_DIRS:
        for f in sorted(glob.glob(d + "/*.desktop")):
            did = os.path.basename(f)
            if did in seen:
                continue
            seen.add(did)
            e = entry(f)
            if e and e["name"]:
                files[f] = dict(e, id=did)
    out = []
    sys_files = [f for f in files if f.startswith("/usr/")]
    owners = {}
    if sys_files:
        _, txt = sh("pacman", "-Qo", *sys_files)
        for line in txt.splitlines():
            m = re.match(r"(.+) is owned by (\S+) (\S+)$", line)
            if m:
                owners[m.group(1)] = (m.group(2), m.group(3))
    _, foreign = sh("pacman", "-Qqm")
    aur = set(foreign.split())
    sizes = {}
    pkgs = sorted({p for p, _ in owners.values()})
    if pkgs:
        _, info = sh("pacman", "-Qi", *pkgs)
        name = None
        for line in info.splitlines():
            if line.startswith("Name"):
                name = line.split(":", 1)[1].strip()
            elif line.startswith("Installed Size") and name:
                sizes[name] = line.split(":", 1)[1].strip().replace("MiB", "MB").replace("GiB", "GB").replace("KiB", "KB")
    by_pkg = {}
    for f, e in files.items():
        if f in owners:
            pkg, ver = owners[f]
            if pkg in by_pkg:                  # one package, several launchers (e.g. KDE Connect): list once
                continue
            by_pkg[pkg] = True
            out.append(dict(e, source="aur" if pkg in aur else "repo", package=pkg, version=ver, size=sizes.get(pkg, ""),
                            removable=not PROTECTED.match(pkg)))
        elif "/flatpak/" in f:
            app = e["id"][:-8]
            out.append(dict(e, source="flatpak", package=app, version="", size="", removable=True))
        elif e["appimage"]:
            out.append(dict(e, source="appimage", package=e["appimage"], version="", size=_size(e["appimage"]), removable=True))
        else:
            out.append(dict(e, source="other", package="", version="", size="", removable=False))
    out.sort(key=lambda a: a["name"].lower())
    return out


def _size(path: str) -> str:
    try:
        n = os.path.getsize(path)
    except OSError:
        return ""
    return f"{n / 1e9:.1f} GB" if n > 1e9 else f"{n / 1e6:.0f} MB"


# ------------------------------------------------------------------ icons for apps you don't have yet
CATALOG = "/usr/share/swcatalog/icons"
FLATHUB_ICONS = "/var/lib/flatpak/appstream/flathub/x86_64/active/icons/128x128"


def catalog_icon(source: str, name: str) -> str:
    """An app's real icon from the repo / Flathub catalogues (absolute path), or ''."""
    if source == "flatpak":
        p = os.path.join(FLATHUB_ICONS, name + ".png")
        return p if os.path.exists(p) else ""
    base = re.sub(r"-(bin|git|appimage)$", "", name)
    for cand in (name, base):
        hits = glob.glob(f"{CATALOG}/archlinux-arch-*/128x128/{glob.escape(cand)}_*")
        if hits:   # prefer the one named after the package itself (libreoffice-fresh_libreoffice-startcenter)
            hits.sort(key=lambda h: (not os.path.basename(h).split("_", 1)[1].startswith(cand.split("-")[0] + "."), "startcenter" not in h, len(h)))
            return hits[0]
    return ""


# ------------------------------------------------------------------ updates
def updates() -> list:
    out = []
    _, txt = sh("checkupdates", timeout=60)
    for line in txt.splitlines():
        p = line.split()
        if len(p) >= 4:
            out.append({"name": p[0], "from": p[1], "to": p[3], "source": "repo"})
    _, txt = sh("paru", "-Qua", "--color", "never", timeout=60)
    for line in txt.splitlines():
        p = line.split()
        if len(p) >= 4 and "[ignored]" not in line:
            out.append({"name": p[0], "from": p[1], "to": p[3], "source": "aur"})
    _, txt = sh("flatpak", "remote-ls", "--updates", "--app", "--columns=application,version", timeout=60)
    for line in txt.splitlines():
        p = line.split("\t")
        if p and p[0]:
            out.append({"name": p[0], "from": "", "to": p[1] if len(p) > 1 else "", "source": "flatpak"})
    return out


# ------------------------------------------------------------------ search
def search(q: str) -> list:
    q = q.strip()
    if len(q) < 2:
        return []
    ql = q.lower()
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(3) as ex:
        f_repo = ex.submit(sh, "pacman", "-Ss", "--color", "never", "--", q)
        f_aur = ex.submit(_aur, q)
        f_fl = ex.submit(sh, "flatpak", "search", "--columns=name,application,version,remotes,description", "--", q, timeout=20)
        f_have = ex.submit(sh, "pacman", "-Qq")
        f_fhave = ex.submit(sh, "flatpak", "list", "--app", "--columns=application")
    res, seen = [], set()
    _, txt = f_repo.result()
    lines = txt.splitlines()
    for i in range(0, len(lines) - 1, 2):
        m = re.match(r"(\S+)/(\S+) (\S+)(.*)", lines[i])
        if not m:
            continue
        name = m.group(2)
        if name in seen:
            continue
        seen.add(name)
        if re.search(r"-(debug|docs?|headers|devel)$|^(lib|python-|perl-|haskell-|ruby-|r-|lua|go-|rust-|ttf-|otf-|qt[56]-|kf[56]-)", name):
            continue                                       # libraries and parts, not apps
        res.append({"source": "repo", "name": name, "title": name, "version": m.group(3), "desc": lines[i + 1].strip(),
                    "installed": "[installed" in m.group(4), "rank": 3})
    aur = f_aur.result()
    if aur:
        have = set(f_have.result()[1].split())
        aur.sort(key=lambda a: -(a.get("Popularity") or 0))
        for a in aur[:25]:
            if re.search(r"-(debug|docs?)$|^(lib|python-|perl-)", a["Name"]):
                continue
            res.append({"source": "aur", "name": a["Name"], "title": a["Name"], "version": a.get("Version", ""),
                        "desc": a.get("Description") or "", "installed": a["Name"] in have, "votes": a.get("NumVotes", 0),
                        "rank": 1 + min(1.5, (a.get("Popularity") or 0) / 4)})
    _, txt = f_fl.result()
    fhave = set(f_fhave.result()[1].split())
    for line in txt.splitlines():
        p = line.split("\t")
        if len(p) < 5 or re.search(r"\.(Gtk3theme|Platform|Sdk|BaseApp|Extension|KStyle|PlatformTheme)\b|\.Locale$|\.Debug$", p[1]):
            continue
        res.append({"source": "flatpak", "name": p[1], "title": p[0], "version": p[2], "desc": p[4], "installed": p[1] in fhave, "rank": 2.5})
    for r in res:   # names that match what you typed go first
        n = (r["title"] + " " + r["name"]).lower()
        r["score"] = r["rank"] + (4 if r["title"].lower() == ql or r["name"].lower() == ql else 2 if n.startswith(ql) else 1 if ql in n else 0)
        r["icon"] = catalog_icon(r["source"], r["name"]) or (r["name"].split(".")[-1].lower() if r["source"] == "flatpak" else r["name"])
    res.sort(key=lambda r: -r["score"])
    return res[:40]


def _aur(q: str) -> list:
    try:
        url = "https://aur.archlinux.org/rpc/v5/search/" + urllib.parse.quote(q) + "?by=name-desc"
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "daimler-store"}), timeout=6) as r:
            return json.load(r).get("results", [])
    except Exception:
        return []


# ------------------------------------------------------------------ downloaded files
def inspect(path: str) -> dict:
    p = os.path.abspath(path)
    low = p.lower()
    base = os.path.basename(p)
    if not os.path.isfile(p):
        return {"ok": False, "kind": "missing", "title": base, "msg": "The file isn't there any more."}
    if low.endswith((".pkg.tar.zst", ".pkg.tar.xz")):
        rc, info = sh("bsdtar", "-xOf", p, ".PKGINFO")
        f = dict(re.findall(r"^(\w+) = (.*)$", info, re.M))
        return {"ok": True, "kind": "pkg", "path": p, "title": f.get("pkgname", base), "version": f.get("pkgver", ""),
                "desc": f.get("pkgdesc", ""), "how": "file", "msg": "An Arch Linux package: it installs directly."}
    if low.endswith(".appimage"):
        return {"ok": True, "kind": "appimage", "path": p, "title": re.sub(r"[-_.]?(x86_64|amd64|linux).*$", "", base[:-9], flags=re.I) or base,
                "desc": "", "how": "appimage", "msg": "A portable app: it's kept in ~/Applications and added to your app library."}
    if low.endswith((".flatpakref", ".flatpak")):
        return {"ok": True, "kind": "flatpak", "path": p, "title": base.rsplit(".", 1)[0], "desc": "", "how": "flatpakfile",
                "msg": "A Flatpak app: it installs directly."}
    if low.endswith((".deb", ".rpm")):
        name = ""
        if low.endswith(".deb"):
            with tempfile.TemporaryDirectory() as t:
                sh("bsdtar", "-xf", p, "-C", t)
                ctl = glob.glob(t + "/control.tar.*")
                if ctl:
                    _, c = sh("bsdtar", "-xOf", ctl[0], "./control")
                    m = re.search(r"^Package: (\S+)", c, re.M)
                    name = m.group(1) if m else ""
        noise = {"desktop", "ubuntu", "debian", "linux", "amd64", "x86", "64", "x86_64", "setup", "installer", "deb", "rpm", "fedora", "el8", "el9", "latest"}
        words = [w for w in re.split(r"[-_. ()]+", base.rsplit(".", 1)[0].lower()) if w and w not in noise and not re.match(r"^v?\d", w)]
        guesses = [g for g in dict.fromkeys([name.lower()] + words[:2]) if len(g) >= 3]
        guesses += [g[:-1] for g in guesses if len(g) > 6]   # "multiloginx" -> also "multilogin"
        found, seen = [], set()
        for g in guesses:
            for r in search(g):
                core = re.sub(r"-(bin|git|appimage|desktop)$", "", r["name"].lower().split(".")[-1])
                if r["name"] not in seen and (core == g or (len(core) >= 5 and (g.startswith(core) or core.startswith(g)))):
                    seen.add(r["name"])
                    found.append(r)
        found = found[:4]
        guess = words[0] if words else name or base
        kind = "Debian/Ubuntu" if low.endswith(".deb") else "Fedora"
        return {"ok": bool(found), "kind": "foreign", "path": p, "title": guess, "desc": "", "how": "alternatives", "alternatives": found,
                "msg": f"This is a {kind} package, made for a different Linux. " +
                       ("Here is the same app for your system:" if found else "No version for your system was found; check the app's website for a Linux AppImage or Flatpak.")}
    return {"ok": False, "kind": "unknown", "path": p, "title": base, "msg": "This isn't an app installer."}


def downloads() -> list:
    out = []
    for f in sorted(glob.glob(os.path.join(HOME, "Downloads", "*")), key=os.path.getmtime, reverse=True):
        if f.lower().endswith(INSTALLER_EXT) and os.path.isfile(f):
            out.append({"path": f, "file": os.path.basename(f), "size": _size(f)})
    return out


# ------------------------------------------------------------------ doing it
def emit(**kw):
    print(json.dumps(kw), flush=True)


def island(op: str, *args: str):
    subprocess.Popen([QS, "-c", "daimler", "ipc", "call", "activity", op, *args],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


LAST = []   # the last lines of the last command, to explain a failure in plain words


def why(lines: list) -> str:
    t = "\n".join(lines)
    m = re.search(r"unable to satisfy dependency '([^']+)' required by (\S+)", t)
    if m:
        return f"The package servers are out of step right now ({m.group(2)} needs {m.group(1)}). It usually sorts itself out within a day"
    if "conflicting files" in t or "exists in filesystem" in t:
        return "Two packages want the same file. Updating from a terminal (sudo pacman -Syu) shows which"
    if re.search(r"failed (retrieving file|to synchronize)|could not resolve host|Operation too slow", t, re.I):
        return "Couldn't download the updates: no internet, or the package server is down. Try again later"
    if re.search(r"signature|unknown trust|keyring", t, re.I):
        return "A package's signature couldn't be checked: update archlinux-keyring first, then try again"
    if re.search(r"unable to lock database", t):
        return "Another update is already running. Try again when it's finished"
    return ""


def stream(cmd: list, env=None) -> int:
    LAST.clear()
    emit(op="log", text="$ " + " ".join(cmd))
    try:
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env, stdin=subprocess.DEVNULL)
    except OSError as e:
        emit(op="log", text=str(e))
        return 1
    for line in p.stdout:
        line = line.rstrip()
        if line:
            LAST.append(line)
            del LAST[:-40]
            emit(op="log", text=line[-300:])
    return p.wait()


def install_appimage(path: str) -> int:
    os.makedirs(APPIMAGES, exist_ok=True)
    dest = os.path.join(APPIMAGES, os.path.basename(path))
    if os.path.abspath(path) != dest:
        shutil.copy2(path, dest)
    os.chmod(dest, 0o755)
    name, icon = inspect(dest)["title"], "application-x-executable"
    with tempfile.TemporaryDirectory() as t:       # its own name and icon, from inside the AppImage
        subprocess.run([dest, "--appimage-extract", "*.desktop"], cwd=t, capture_output=True, timeout=30)
        subprocess.run([dest, "--appimage-extract", ".DirIcon"], cwd=t, capture_output=True, timeout=30)
        d = glob.glob(t + "/squashfs-root/*.desktop")
        if d:
            e = entry(d[0]) or {}
            name = " ".join((e.get("name") or name).split())
        di = os.path.join(t, "squashfs-root", ".DirIcon")
        if os.path.isfile(di) and not os.path.islink(di):
            icons = os.path.join(HOME, ".local/share/icons")
            os.makedirs(icons, exist_ok=True)
            icon = os.path.join(icons, "appimage-" + re.sub(r"\W+", "-", name.lower()) + ".png")
            shutil.copy2(di, icon)
    did = "appimage-" + re.sub(r"\W+", "-", name.lower()).strip("-") + ".desktop"
    os.makedirs(USER_APPS, exist_ok=True)
    with open(os.path.join(USER_APPS, did), "w") as f:
        f.write(f"[Desktop Entry]\nType=Application\nName={name}\nExec=\"{dest}\" %U\nIcon={icon}\n"
                f"Categories=Utility;\nX-Daimler-AppImage={dest}\n")
    emit(op="log", text=f"Added {name} to your app library")
    return 0


def run(args: list) -> None:
    what = args[0] if args else ""
    paru = ["paru", "--noconfirm", "--skipreview", "--sudo", "pkexec", "--color", "never"]
    label, rc = "", 1
    if len(args) == 3 and args[2].startswith("-"):      # a name, never an option for pacman or flatpak
        emit(op="done", ok=False, msg="That isn't an app's name")
        return
    if what == "install" and len(args) == 3:
        src, name = args[1], args[2]
        label = "Installing " + os.path.basename(name)
        island("progress", "store", label, "-1")
        if src == "repo":
            rc = stream(["pkexec", "pacman", "-S", "--needed", "--noconfirm", name])
        elif src == "aur":
            rc = stream(paru + ["-S", "--needed", name])
        elif src == "flatpak":
            rc = stream(["flatpak", "install", "-y", "--noninteractive", "flathub", name])
        elif src == "file":
            rc = stream(["pkexec", "pacman", "-U", "--noconfirm", name])
        elif src == "flatpakfile":
            rc = stream(["flatpak", "install", "-y", "--noninteractive", name])
        elif src == "appimage":
            rc = install_appimage(name)
    elif what == "remove" and len(args) == 3:
        src, name = args[1], args[2]
        label = "Removing " + os.path.basename(name)
        island("progress", "store", label, "-1")
        if src in ("repo", "aur", "pacman"):
            if PROTECTED.match(name):
                emit(op="log", text=f"{name} is part of the system or the desktop, so the Store won't remove it.")
                rc = 1
            else:
                rc = stream(["pkexec", "pacman", "-Rns", "--noconfirm", name])
        elif src == "flatpak":
            rc = stream(["flatpak", "uninstall", "-y", "--noninteractive", name])
        elif src == "appimage" and name.startswith(APPIMAGES + "/"):
            for f in glob.glob(USER_APPS + "/appimage-*.desktop"):
                if (entry(f) or {}).get("appimage") == name:
                    os.remove(f)
            os.remove(name)
            rc = 0
    elif what == "update":
        label = "Updating everything"
        island("progress", "store", label, "-1")
        # A dry run first, on checkupdates' own copy of the package lists (no password needed): if one
        # package is out of step with the servers, update everything else and leave it for next time.
        # pacman still checks that everything else fits together.
        held = ""
        sh("checkupdates", timeout=120)
        db = f"{os.environ.get('CHECKUPDATES_DB') or os.path.join(tempfile.gettempdir(), f'checkup-db-{os.getuid()}')}"
        if os.path.isdir(os.path.join(db, "sync")):
            try:   # the problem is split over stdout and stderr
                dry = subprocess.run(["pacman", "-Sup", "--noconfirm", "--dbpath", db, "--logfile", "/dev/null"], text=True, timeout=120,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=dict(os.environ, LC_ALL="C")).stdout
            except (OSError, subprocess.SubprocessError):
                dry = ""
            m = re.search(r"unable to satisfy dependency '[^']+' required by (\S+)", dry)
            if m:
                held = m.group(1)
                emit(op="log", text=f"Updating everything except {held}, which waits for the package servers to catch up")
        rc = stream(["pkexec", "pacman", "-Syu", "--noconfirm"] + (["--ignore", held] if held else []))
        reason = why(LAST) if rc else ""
        if rc == 0 and sh("paru", "-Qua")[1].strip():
            rc = stream(paru + ["-Sua"])
            reason = why(LAST) if rc else ""
        stream(["flatpak", "update", "-y", "--noninteractive"])
        if rc == 0 and held:
            label = f"Updated everything except {held}"
            emit(op="log", text=f"{held} waits for the package servers to catch up; it updates next time")
        elif rc not in (0, 126, 127):
            emit(op="log", text=reason or "The system update stopped: the details above say why")
    ok = rc == 0
    island("finish", "store", (label.replace("Installing", "Installed").replace("Removing", "Removed").replace("Updating everything", "Everything is up to date")
                               if ok else label + " didn't work"), "Store")
    emit(op="done", ok=ok, msg="Done" if ok else ("Cancelled" if rc in (126, 127) else "Something went wrong (see details)"))


def main():
    a = sys.argv[1:] or [""]
    if a[0] == "installed":
        print(json.dumps(installed()))
    elif a[0] == "updates":
        print(json.dumps(updates()))
    elif a[0] == "search":
        print(json.dumps(search(" ".join(a[1:]))))
    elif a[0] == "inspect" and len(a) == 2:
        print(json.dumps(inspect(a[1])))
    elif a[0] == "icons":
        print(json.dumps({n: catalog_icon("repo", n) for n in a[1:]}))
    elif a[0] == "downloads":
        print(json.dumps(downloads()))
    elif a[0] == "run":
        run(a[1:])
    else:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
