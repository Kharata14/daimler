#!/usr/bin/env python3
"""When no app can open a file: Daimler offers the right one from the Store (and runs Windows
programs with Wine).

    openwith.py refresh     look at which common file types have no app of their own, and make
                            Daimler the one that opens those (only those): a hidden
                            ~/.local/share/applications/daimler-open.desktop
    openwith.py open FILE   what that file is and what can open it: tells the desktop (the island
                            offers to install it, or to run it with Wine); if an app turned up in
                            the meantime, it just opens the file with it
    openwith.py what FILE   JSON {mime, kind, app: {name, pkg}, wine}

An app counts only if it names that exact type: one that opens zip files doesn't make it a Word
document app (a .docx is a zip underneath). Your own choices (mimeapps.list) always win.
"""
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
APPS = os.path.join(os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share", "applications")
OURS = "daimler-open.desktop"
OFFICE = {"name": "LibreOffice", "pkg": "libreoffice-fresh", "size": "425 MB"}
CATALOG = {
    # documents
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document": ("document", OFFICE),
    "application/msword": ("document", OFFICE),
    "application/vnd.oasis.opendocument.text": ("document", OFFICE),
    "application/rtf": ("document", OFFICE),
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet": ("spreadsheet", OFFICE),
    "application/vnd.ms-excel": ("spreadsheet", OFFICE),
    "application/vnd.oasis.opendocument.spreadsheet": ("spreadsheet", OFFICE),
    "application/vnd.openxmlformats-officedocument.presentationml.presentation": ("presentation", OFFICE),
    "application/vnd.ms-powerpoint": ("presentation", OFFICE),
    "application/vnd.oasis.opendocument.presentation": ("presentation", OFFICE),
    "application/pdf": ("PDF", {"name": "Okular", "pkg": "okular", "size": "20 MB"}),
    "application/epub+zip": ("e-book", {"name": "Foliate", "pkg": "foliate", "size": "12 MB"}),
    "application/x-mobipocket-ebook": ("e-book", {"name": "Foliate", "pkg": "foliate", "size": "12 MB"}),
    # pictures
    "image/vnd.adobe.photoshop": ("Photoshop picture", {"name": "GIMP", "pkg": "gimp", "size": "151 MB"}),
    "image/x-xcf": ("GIMP picture", {"name": "GIMP", "pkg": "gimp", "size": "151 MB"}),
    "application/x-krita": ("Krita picture", {"name": "Krita", "pkg": "krita", "size": "198 MB"}),
    "image/svg+xml": ("drawing", {"name": "Inkscape", "pkg": "inkscape", "size": "190 MB"}),
    # video and music
    "video/x-matroska": ("video", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    "video/mp4": ("video", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    "video/webm": ("video", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    "video/x-msvideo": ("video", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    "video/quicktime": ("video", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    "audio/flac": ("song", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    "audio/mpeg": ("song", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    "audio/ogg": ("song", {"name": "VLC", "pkg": "vlc", "size": "42 MB"}),
    # archives and downloads
    "application/vnd.rar": ("archive", {"name": "Ark", "pkg": "ark", "size": "5 MB"}),
    "application/x-7z-compressed": ("archive", {"name": "Ark", "pkg": "ark", "size": "5 MB"}),
    "application/zip": ("archive", {"name": "Ark", "pkg": "ark", "size": "5 MB"}),
    "application/x-compressed-tar": ("archive", {"name": "Ark", "pkg": "ark", "size": "5 MB"}),
    "application/x-bittorrent": ("torrent", {"name": "qBittorrent", "pkg": "qbittorrent", "size": "15 MB"}),
    # Windows programs: Wine
    "application/x-ms-dos-executable": ("Windows program", "wine"),
    "application/x-msdownload": ("Windows program", "wine"),
    "application/vnd.microsoft.portable-executable": ("Windows program", "wine"),
    "application/x-msi": ("Windows installer", "wine"),
    "application/x-dosexec": ("Windows program", "wine"),
}


def data_dirs():
    dirs = [os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share"]
    dirs += (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    dirs += [HOME + "/.local/share/flatpak/exports/share", "/var/lib/flatpak/exports/share"]
    return [d for d in dict.fromkeys(dirs) if d]


def handlers():
    """{mime: {desktop files}} from every mimeinfo.cache, exact types only, plus your own choices."""
    out = {}
    for d in data_dirs():
        try:
            with open(os.path.join(d, "applications", "mimeinfo.cache"), encoding="utf-8") as f:
                for line in f:
                    if "=" in line and not line.startswith("["):
                        m, apps = line.strip().split("=", 1)
                        out.setdefault(m, set()).update(a for a in apps.split(";") if a and a != OURS)
        except OSError:
            pass
    for p in (os.path.join(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config", "mimeapps.list"),
              os.path.join(APPS, "mimeapps.list"), "/etc/xdg/mimeapps.list"):
        try:
            sect = ""
            with open(p, encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if line.startswith("["):
                        sect = line
                    elif sect in ("[Default Applications]", "[Added Associations]") and "=" in line:
                        m, apps = line.split("=", 1)
                        out.setdefault(m, set()).update(a for a in apps.split(";") if a and a != OURS)
        except OSError:
            pass
    return out


def has_wine():
    return any(os.access(os.path.join(p, "wine"), os.X_OK) for p in os.environ.get("PATH", "/usr/bin").split(":"))


def refresh():
    h = handlers()
    missing = sorted(m for m in CATALOG if not h.get(m))
    path = os.path.join(APPS, OURS)
    if not missing:
        if os.path.exists(path):
            os.unlink(path)
    else:
        os.makedirs(APPS, exist_ok=True)
        me = os.path.abspath(__file__)
        text = ("[Desktop Entry]\nType=Application\nName=Find an app (Daimler)\n"
                "Comment=No app opens this kind of file yet: Daimler offers one\n"
                f"Exec=python3 -I {me} open %f\nNoDisplay=true\nTerminal=false\n"
                f"MimeType={';'.join(missing)};\n")
        try:
            old = open(path).read()
        except OSError:
            old = ""
        if old != text:
            with open(path + ".new", "w") as f:
                f.write(text)
            os.replace(path + ".new", path)
    subprocess.run(["update-desktop-database", "-q", APPS], capture_output=True, timeout=20)
    return {"ok": True, "missing": len(missing)}


def mime_of(p):
    r = subprocess.run(["xdg-mime", "query", "filetype", p], capture_output=True, text=True, timeout=10)
    return r.stdout.strip().split(";")[0]


def what(p):
    m = mime_of(p)
    kind, app = CATALOG.get(m, ("file", None))
    if app is None and p.lower().endswith((".exe", ".msi")):
        kind, app = ("Windows installer" if p.lower().endswith(".msi") else "Windows program"), "wine"
    return {"mime": m, "kind": kind, "app": app if isinstance(app, dict) else None,
            "wine": app == "wine", "hasWine": has_wine(), "msi": m == "application/x-msi" or p.lower().endswith(".msi")}


def open_file(p):
    p = os.path.abspath(p)
    w = what(p)
    if not w["wine"] and handlers().get(w["mime"]):     # an app turned up meanwhile: use it
        refresh()
        subprocess.Popen(["xdg-open", p], start_new_session=True)
        return 0
    subprocess.run(["qs", "-c", "daimler", "ipc", "call", "openwith", "offer", p, json.dumps(w)], timeout=10)
    return 0


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["refresh"]:
        print(json.dumps(refresh()))
    elif a[:1] == ["open"] and len(a) == 2:
        sys.exit(open_file(a[1]))
    elif a[:1] == ["what"] and len(a) == 2:
        print(json.dumps(what(a[1])))
    else:
        print(__doc__.strip())
        sys.exit(2)
