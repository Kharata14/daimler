#!/usr/bin/env python3
"""Free disk space, for Settings › Storage › Clean up.

    cleanup.py scan             JSON list of what can be freed: [{id, title, sub, bytes, root, perm}]
    cleanup.py clean <id>       free it (root ones ask for the password through pkexec)
    cleanup.py downloads        JSON {bytes, count, files}: old installers and archives in Downloads
    cleanup.py offer            the same, but only once a week and only when it's worth it (else nothing)

Nothing a program needs is touched: package files keep the 2 newest versions of everything
installed (so an update can still be undone), logs keep the newest 200 MB, and old downloads go
to the Trash (restorable), not gone.
"""
import glob, json, os, re, shutil, subprocess, sys, time

HOME = os.path.expanduser("~")
DL = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip() or HOME + "/Downloads"
OLD_DAYS = 14
INSTALLER = re.compile(r"\.(deb|rpm|pkg\.tar\.(zst|xz|gz)|tar\.(gz|xz|bz2|zst)|tgz|zip|7z|rar|iso|img|appimage|exe|msi|dmg|mrpack|apk|jar)$", re.I)
PARTIAL = re.compile(r"\.(part|crdownload|download|tmp)$", re.I)
DEV_CACHES = ["~/.cache/pip", "~/.cache/uv", "~/.npm/_cacache", "~/.cache/go-build", "~/.cache/yarn", "~/.cache/pnpm"]
AUR = ["~/.cache/paru/clone", "~/.cache/yay"]


def sh(*c, timeout=60):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def size(p):
    p = os.path.expanduser(p)
    if os.path.isfile(p):
        return os.path.getsize(p)
    t = 0
    for d, _, fs in os.walk(p, onerror=lambda e: None):
        for f in fs:
            try:
                t += os.lstat(os.path.join(d, f)).st_size
            except OSError:
                pass
    return t


def unit(s):
    m = re.search(r"saved:\s*([\d.]+)\s*([KMGT]i?B|B)", s)
    if not m:
        return 0
    return int(float(m.group(1)) * {"B": 1, "KiB": 1 << 10, "MiB": 1 << 20, "GiB": 1 << 30, "TiB": 1 << 40}.get(m.group(2), 1))


def old_downloads():
    now, out = time.time(), []
    for f in glob.glob(os.path.join(DL, "*")):
        try:
            st = os.stat(f)
        except OSError:
            continue
        if not os.path.isfile(f):
            continue
        age = (now - st.st_mtime) / 86400
        if (INSTALLER.search(f) and age > OLD_DAYS) or (PARTIAL.search(f) and age > 1):
            out.append({"path": f, "name": os.path.basename(f), "bytes": st.st_size})
    out.sort(key=lambda x: -x["bytes"])
    return out


def scan():
    items = []
    pk = unit(sh("paccache", "-dk2")) + unit(sh("paccache", "-duk0"))
    items.append({"id": "pkg", "icon": "inventory_2", "title": "Old app versions",
                  "sub": "Downloaded package files. The 2 newest versions of each app stay, so an update can still be undone",
                  "bytes": pk, "root": True})
    aur = sum(size(p) for p in AUR)
    items.append({"id": "aur", "icon": "construction", "title": "App build leftovers",
                  "sub": "Files left from building apps from the AUR (paru, yay). Downloaded again if an app needs rebuilding",
                  "bytes": aur, "root": False})
    jr = 0
    m = re.search(r"([\d.]+)([KMGT])", sh("journalctl", "--disk-usage"))
    if m:
        jr = int(float(m.group(1)) * {"K": 1 << 10, "M": 1 << 20, "G": 1 << 30, "T": 1 << 40}[m.group(2)])
    items.append({"id": "logs", "icon": "receipt_long", "title": "System logs",
                  "sub": "Old records of what the system did. The newest 200 MB stay", "bytes": max(0, jr - (200 << 20)), "root": True})
    dev = sum(size(p) for p in DEV_CACHES)
    items.append({"id": "dev", "icon": "code", "title": "Developer download caches",
                  "sub": "pip, uv, npm and Go keep copies of what they downloaded. Fetched again when needed", "bytes": dev, "root": False})
    items.append({"id": "thumbs", "icon": "image", "title": "Picture previews",
                  "sub": "Small previews of your files. Made again when you open a folder", "bytes": size("~/.cache/thumbnails"), "root": False})
    od = old_downloads()
    items.append({"id": "downloads", "icon": "download", "title": "Old installers and archives in Downloads",
                  "sub": (", ".join(x["name"] for x in od[:3]) + (f" and {len(od) - 3} more" if len(od) > 3 else "") + " · moved to the Trash")
                         if od else f"Installers, zips and unfinished downloads older than {OLD_DAYS} days go here",
                  "bytes": sum(x["bytes"] for x in od), "root": False, "count": len(od)})
    tr = size("~/.local/share/Trash/files")
    items.append({"id": "trash", "icon": "delete", "title": "Trash",
                  "sub": "Emptying it deletes these files for good", "bytes": tr, "root": False, "perm": True})
    return items


def rm_contents(p):
    p = os.path.expanduser(p)
    if not os.path.isdir(p):
        return
    for e in os.listdir(p):
        q = os.path.join(p, e)
        if os.path.isdir(q) and not os.path.islink(q):
            shutil.rmtree(q, ignore_errors=True)
        else:
            try:
                os.unlink(q)
            except OSError:
                pass


def clean(what):
    if what == "pkg":
        return subprocess.run(["pkexec", "sh", "-c", "paccache -rk2; paccache -ruk0"]).returncode
    if what == "logs":
        return subprocess.run(["pkexec", "journalctl", "--vacuum-size=200M"]).returncode
    if what == "aur":
        for p in AUR:
            rm_contents(p)
    elif what == "dev":
        for p in DEV_CACHES:
            rm_contents(p)
    elif what == "thumbs":
        rm_contents("~/.cache/thumbnails")
    elif what == "downloads":
        for x in old_downloads():
            subprocess.run(["gio", "trash", x["path"]])
    elif what == "trash":
        subprocess.run(["gio", "trash", "--empty"])
    else:
        return 2
    return 0


if __name__ == "__main__":
    a = sys.argv[1:] or ["scan"]
    if a[0] == "scan":
        print(json.dumps(scan()))
    elif a[0] == "downloads":
        od = old_downloads()
        print(json.dumps({"bytes": sum(x["bytes"] for x in od), "count": len(od), "files": od[:20]}))
    elif a[0] == "offer":
        st = os.path.expanduser("~/.local/state/quickshell/daimler-tidy")
        try:
            last = os.path.getmtime(st)
        except OSError:
            last = 0
        if time.time() - last > 7 * 86400:
            od = old_downloads()
            n = sum(x["bytes"] for x in od)
            open(st, "w").close()
            if n > 200 << 20:
                print(json.dumps({"bytes": n, "count": len(od)}))
    elif a[0] == "clean" and len(a) == 2:
        sys.exit(clean(a[1]))
