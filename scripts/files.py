"""Files for the app library.

  files.py recent            the newest files you opened (from recently-used.xbel), as JSON
  files.py search <query>    files in your home whose name matches, as JSON

Search walks your home with fd (always current, ~30 ms; plocate's index skips /home here).
Hidden folders, caches, build output and game libraries are left out.
"""
from __future__ import annotations

import json
import mimetypes
import os
import re
import subprocess
import sys
import urllib.parse
import xml.etree.ElementTree as ET

HOME = os.path.expanduser("~")
LIMIT = 8
SKIP = re.compile(r"/(\.[^/]+|node_modules|__pycache__|target|build|dist|venv|\.venv|site-packages|"
                  r"steamapps|Steam|compatdata|pfx|wine|Trash|go/pkg|\.cargo|\.rustup)(/|$)")

ICONS = {"image": "image-x-generic", "video": "video-x-generic", "audio": "audio-x-generic",
         "text": "text-x-generic", "font": "font-x-generic"}
SPECIAL = {"application/pdf": "application-pdf", "application/zip": "package-x-generic",
           "application/x-tar": "package-x-generic", "application/gzip": "package-x-generic",
           "application/x-7z-compressed": "package-x-generic", "application/vnd.rar": "package-x-generic",
           "application/x-msdownload": "application-x-executable",
           "application/vnd.openxmlformats-officedocument.wordprocessingml.document": "x-office-document",
           "application/msword": "x-office-document",
           "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet": "x-office-spreadsheet",
           "application/vnd.ms-excel": "x-office-spreadsheet",
           "application/vnd.openxmlformats-officedocument.presentationml.presentation": "x-office-presentation",
           "application/json": "text-x-generic", "application/x-sh": "text-x-script"}


PARTIAL = (".part", ".crdownload", ".download", ".tmp")


def describe(path: str, mime: str | None = None) -> dict:
    is_dir = os.path.isdir(path)
    if is_dir:
        icon, mime = "folder", "inode/directory"
    else:
        mime = mime or mimetypes.guess_type(path)[0] or ""
        icon = SPECIAL.get(mime) or (mime.replace("/", "-") if mime else "text-x-generic")
        generic = ICONS.get(mime.split("/")[0], "text-x-generic")
    d = os.path.dirname(path)
    return {"path": path, "name": os.path.basename(path) or path,
            "dir": "~" + d[len(HOME):] if d.startswith(HOME) else d,
            "icon": icon, "fallback": "folder" if is_dir else generic,
            "image": mime.startswith("image/") and not mime.endswith("svg+xml"), "isDir": is_dir}


def recent() -> list[dict]:
    try:
        root = ET.parse(os.path.join(HOME, ".local/share/recently-used.xbel")).getroot()
    except (OSError, ET.ParseError):
        return []
    ns = "{http://www.freedesktop.org/standards/shared-mime-info}"
    items = []
    for b in root.iter("bookmark"):
        href = b.get("href", "")
        if not href.startswith("file://"):
            continue
        path = urllib.parse.unquote(href[7:])
        mt = b.find(f".//{ns}mime-type")
        items.append((b.get("visited") or b.get("modified") or "", path, mt.get("type") if mt is not None else None))
    items.sort(reverse=True)
    out, seen = [], set()
    for _, path, mime in items:
        if path in seen or path.endswith(PARTIAL) or not os.path.exists(path):
            continue
        seen.add(path)
        out.append(describe(path, mime))
        if len(out) >= LIMIT:
            break
    return out


def _run(argv: list[str], timeout: float) -> list[str]:
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
        return [line for line in r.stdout.splitlines() if line]
    except (OSError, subprocess.TimeoutExpired):
        return []


def search(q: str) -> list[dict]:
    q = q.strip()
    if len(q) < 2:
        return []
    # plocate can't be used: updatedb prunes /home here (btrfs subvolume = bind mount).
    # fd walks home directly (hidden folders and .gitignored build output skipped) in ~30 ms.
    found = [f.rstrip("/") for f in _run(["fd", "-i", "-F", "--max-depth", "7", "--max-results", "400", "--", q, HOME], 2)]
    ql = q.lower()
    scored, seen = [], set()
    for path in found:
        if (path in seen or path.endswith(PARTIAL) or not path.startswith(HOME + "/")
                or SKIP.search(path[len(HOME):])):
            continue
        seen.add(path)
        name = os.path.basename(path).lower()
        stem = name.rsplit(".", 1)[0]
        score = 3 if stem == ql else 2 if name.startswith(ql) else 1
        try:
            mtime = os.stat(path).st_mtime
        except OSError:
            continue
        scored.append((score, mtime, path))
    scored.sort(reverse=True)
    out = [describe(p) for _, _, p in scored[:LIMIT]]
    # then files with the words inside them (scripts/textindex.py: documents and screenshots)
    if len(q) >= 3 and len(out) < LIMIT:
        try:
            r = subprocess.run([sys.executable, "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "textindex.py"),
                                "search", q], capture_output=True, text=True, timeout=2)
            names = {o["path"] for o in out}
            for h in json.loads(r.stdout or "[]"):
                if h["path"] in names or len(out) >= LIMIT:
                    continue
                d = describe(h["path"])
                snip = h["snippet"].strip("…").strip()
                d["dir"] = "“" + (snip[:32].rstrip() + "…" if len(snip) > 33 else snip) + "” · " + d["dir"]
                out.append(d)
        except (OSError, subprocess.SubprocessError, ValueError, KeyError):
            pass
    return out


def main() -> None:
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "recent":
        print(json.dumps(recent()))
    elif cmd == "search":
        print(json.dumps(search(" ".join(sys.argv[2:]))))
    else:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
