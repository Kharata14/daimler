#!/usr/bin/env python3
"""Search inside files: the words in your documents and screenshots, for the app library.

    textindex.py index      bring the index up to date (a few hundred files a run; slow parts
                            like reading screenshots are spread over runs)
    textindex.py search Q   JSON [{path, snippet}] best first
    textindex.py status     JSON {files, size}
    textindex.py forget     delete the index

What's read: PDFs, Word/LibreOffice documents, slides and sheets, plain text and Markdown in
Documents, Downloads and Desktop, and the text in pictures in Pictures › Screenshots (tesseract).
The index stays on this laptop (~/.cache/daimler/textindex.db); nothing is sent anywhere.
"""
import json
import os
import re
import sqlite3
import subprocess
import sys
import zipfile

HOME = os.path.expanduser("~")
DB = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "daimler", "textindex.db")
DOCS = (".pdf", ".docx", ".odt", ".pptx", ".odp", ".xlsx", ".ods", ".txt", ".md", ".csv", ".html", ".htm")
PICS = (".png", ".jpg", ".jpeg", ".webp")
MAX_SIZE = 40 * 1024 * 1024
MAX_TEXT = 200_000
PER_RUN_DOCS, PER_RUN_OCR = 300, 30
ZIPXML = {".docx": r"word/(document|header\d*|footer\d*)\.xml", ".pptx": r"ppt/slides/slide\d+\.xml",
          ".xlsx": r"xl/sharedStrings\.xml", ".odt": r"content\.xml", ".odp": r"content\.xml", ".ods": r"content\.xml"}


def xdg(name, fallback):
    try:
        p = subprocess.run(["xdg-user-dir", name], capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        p = ""
    return p or os.path.join(HOME, fallback)


def roots():
    # a folder that isn't set up points at your home: that one isn't read whole
    docs = [d for d in (xdg("DOCUMENTS", "Documents"), xdg("DOWNLOAD", "Downloads"), xdg("DESKTOP", "Desktop")) if d != HOME]
    shots = os.path.join(xdg("PICTURES", "Pictures"), "Screenshots")    # where Daimler saves them
    return [d for d in dict.fromkeys(docs) if os.path.isdir(d)], shots if os.path.isdir(shots) else ""


def db():
    os.makedirs(os.path.dirname(DB), exist_ok=True)
    c = sqlite3.connect(DB)
    c.execute("CREATE TABLE IF NOT EXISTS files (path TEXT PRIMARY KEY, mtime REAL, size INTEGER)")
    c.execute("CREATE VIRTUAL TABLE IF NOT EXISTS docs USING fts5(path UNINDEXED, body, tokenize='unicode61 remove_diacritics 2')")
    return c


def text_of(path):
    ext = os.path.splitext(path)[1].lower()
    try:
        if ext == ".pdf":
            r = subprocess.run(["pdftotext", "-q", "-l", "40", "-enc", "UTF-8", path, "-"], capture_output=True, timeout=60)
            return r.stdout.decode("utf-8", "replace")
        if ext in ZIPXML:
            out = []
            with zipfile.ZipFile(path) as z:
                for n in z.namelist():
                    if re.fullmatch(ZIPXML[ext], n) and z.getinfo(n).file_size < 30 * 1024 * 1024:
                        out.append(re.sub(r"<[^>]+>", " ", z.read(n).decode("utf-8", "replace")))
            return " ".join(out)
        if ext in PICS:
            langs = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True, timeout=10).stdout.split()[1:]
            langs = "+".join(l for l in langs if l != "osd") or "eng"
            r = subprocess.run(["tesseract", path, "stdout", "-l", langs], capture_output=True, timeout=60)
            return r.stdout.decode("utf-8", "replace")
        with open(path, "rb") as f:
            t = f.read(MAX_TEXT * 2).decode("utf-8", "replace")
        return re.sub(r"<[^>]+>", " ", t) if ext in (".html", ".htm") else t
    except (OSError, subprocess.SubprocessError, zipfile.BadZipFile, ValueError):
        return ""


def wanted():
    docs, shots = roots()
    out = {}
    for d in docs:
        for dirpath, dirs, files in os.walk(d):
            dirs[:] = [x for x in dirs if not x.startswith(".") and x not in ("node_modules", "__pycache__")]
            if dirpath.count(os.sep) - d.count(os.sep) > 5:
                dirs[:] = []
            for f in files:
                if f.lower().endswith(DOCS):
                    out[os.path.join(dirpath, f)] = "doc"
    if shots:
        for f in os.listdir(shots):
            if f.lower().endswith(PICS):
                out[os.path.join(shots, f)] = "ocr"
    return out


def index():
    c = db()
    have = {p: (m, s) for p, m, s in c.execute("SELECT path, mtime, size FROM files")}
    want = wanted()
    for p in set(have) - set(want):          # gone: forget it
        c.execute("DELETE FROM files WHERE path=?", (p,))
        c.execute("DELETE FROM docs WHERE path=?", (p,))
    todo = []
    for p, kind in want.items():
        try:
            st = os.stat(p)
        except OSError:
            continue
        if st.st_size > MAX_SIZE or have.get(p) == (st.st_mtime, st.st_size):
            continue
        todo.append((st.st_mtime, p, kind, st))
    todo.sort(reverse=True)                  # newest first
    n_doc = n_ocr = 0
    for _, p, kind, st in todo:
        if kind == "ocr":
            if n_ocr >= PER_RUN_OCR:
                continue
            n_ocr += 1
        else:
            if n_doc >= PER_RUN_DOCS:
                continue
            n_doc += 1
        body = re.sub(r"\s+", " ", text_of(p))[:MAX_TEXT].strip()
        c.execute("DELETE FROM docs WHERE path=?", (p,))
        if body:
            c.execute("INSERT INTO docs (path, body) VALUES (?, ?)", (p, body))
        c.execute("INSERT OR REPLACE INTO files VALUES (?, ?, ?)", (p, st.st_mtime, st.st_size))
        c.commit()
    c.commit()
    left = len(todo) - n_doc - n_ocr
    return {"ok": True, "read": n_doc + n_ocr, "left": left}


def search(q):
    if not os.path.exists(DB):
        return []
    words = re.findall(r"\w+", q, re.UNICODE)
    if not words or sum(len(w) for w in words) < 3:
        return []
    match = " ".join('"%s"*' % w.replace('"', "") for w in words)
    c = sqlite3.connect(DB)
    try:
        rows = c.execute("SELECT path, snippet(docs, 1, '', '', '…', 10) FROM docs WHERE docs MATCH ? ORDER BY rank LIMIT 12",
                         (match,)).fetchall()
    except sqlite3.Error:
        return []
    return [{"path": p, "snippet": s.strip()} for p, s in rows if os.path.exists(p)]


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["index"]:
        print(json.dumps(index()))
    elif a[:1] == ["search"] and len(a) > 1:
        print(json.dumps(search(" ".join(a[1:]))))
    elif a[:1] == ["status"]:
        n = 0
        if os.path.exists(DB):
            n = sqlite3.connect(DB).execute("SELECT count(*) FROM files").fetchone()[0]
        print(json.dumps({"files": n, "size": os.path.getsize(DB) if os.path.exists(DB) else 0}))
    elif a[:1] == ["forget"]:
        for f in (DB, DB + "-journal"):
            if os.path.exists(f):
                os.unlink(f)
        print(json.dumps({"ok": True}))
    else:
        print(__doc__.strip())
        sys.exit(2)
