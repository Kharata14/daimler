#!/usr/bin/env python3
"""Quick Look backend: what a file is, and a preview to show for it.
    quicklook.py <path>   -> JSON {kind, name, path, size, modified, mime, pages[], thumb, text, entries[]}
kind: image | pdf | video | audio | text | folder | other. Previews are cached in ~/.cache/daimler/quicklook.
"""
import hashlib
import json
import mimetypes
import os
import subprocess
import sys
import time

CACHE = os.path.expanduser("~/.cache/daimler/quicklook")
IMG = (".png", ".jpg", ".jpeg", ".gif", ".webp", ".avif", ".heic", ".heif", ".jxl", ".bmp", ".svg", ".tif", ".tiff", ".ico", ".psd", ".kra", ".xcf")
VID = (".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".wmv", ".flv")
AUD = (".mp3", ".flac", ".ogg", ".wav", ".m4a", ".opus", ".aac")
TXT = (".txt", ".md", ".json", ".py", ".js", ".ts", ".qml", ".cs", ".c", ".cpp", ".h", ".hpp", ".sh", ".fish", ".lua", ".toml", ".yaml", ".yml",
       ".xml", ".html", ".css", ".csv", ".log", ".ini", ".conf", ".cfg", ".rs", ".go", ".java", ".kt", ".sql", ".desktop", ".srt", ".env")


def human(n):
    for u in ("B", "KB", "MB", "GB"):
        if n < 1000 or u == "GB":
            return f"{n:.0f} {u}" if u == "B" else f"{n:.1f} {u}"
        n /= 1000


def cache_key(p, st):
    return hashlib.sha1(f"{p}:{st.st_mtime}:{st.st_size}".encode()).hexdigest()[:16]


def main(p):
    p = os.path.abspath(os.path.expanduser(p))
    if not os.path.exists(p):
        print(json.dumps({"kind": "missing", "name": os.path.basename(p), "path": p}))
        return
    st = os.stat(p)
    low = p.lower()
    out = {"name": os.path.basename(p.rstrip("/")) or p, "path": p, "modified": time.strftime("%-d %b %Y, %H:%M", time.localtime(st.st_mtime)),
           "mime": mimetypes.guess_type(p)[0] or ""}
    os.makedirs(CACHE, exist_ok=True)
    key = cache_key(p, st)
    if os.path.isdir(p):
        names = sorted(os.listdir(p), key=str.lower)
        shown = [n for n in names if not n.startswith(".")]
        out.update(kind="folder", size=f"{len(shown)} items",
                   entries=[{"name": n, "dir": os.path.isdir(os.path.join(p, n))} for n in shown[:60]])
    elif low.endswith(IMG):
        out.update(kind="image", size=human(st.st_size))
    elif low.endswith(".pdf"):
        pages = []
        base = os.path.join(CACHE, key)
        if not os.path.exists(base + "-1.png"):
            subprocess.run(["pdftoppm", "-png", "-r", "70", "-f", "1", "-l", "6", p, base], capture_output=True, timeout=30)
        for i in range(1, 7):
            for f in (f"{base}-{i}.png", f"{base}-{i:02d}.png"):
                if os.path.exists(f):
                    pages.append(f)
        info = subprocess.run(["pdfinfo", p], capture_output=True, text=True).stdout
        n = next((l.split()[-1] for l in info.splitlines() if l.startswith("Pages:")), "")
        out.update(kind="pdf", size=human(st.st_size) + (f" · {n} pages" if n else ""), pages=pages)
    elif low.endswith(VID):
        thumb = os.path.join(CACHE, key + ".jpg")
        if not os.path.exists(thumb):
            subprocess.run(["ffmpegthumbnailer", "-i", p, "-o", thumb, "-s", "1024", "-t", "15%"], capture_output=True, timeout=30)
        out.update(kind="video", size=human(st.st_size), thumb=thumb if os.path.exists(thumb) else "")
    elif low.endswith(AUD):
        out.update(kind="audio", size=human(st.st_size))
    else:
        text = None
        if st.st_size < 2_000_000:
            try:
                with open(p, "rb") as f:
                    raw = f.read(60_000)
                if b"\0" not in raw[:4096]:
                    text = raw.decode("utf-8", errors="replace")
            except OSError:
                pass
        if text is not None and (low.endswith(TXT) or out["mime"].startswith("text/") or "." not in os.path.basename(p)):
            lines = text.splitlines()
            out.update(kind="text", size=human(st.st_size) + f" · {len(lines)}{'+' if st.st_size > 60_000 else ''} lines", text="\n".join(lines[:600]))
        else:
            out.update(kind="other", size=human(st.st_size))
    print(json.dumps(out))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "")
