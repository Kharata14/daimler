#!/usr/bin/env python3
"""Cover private things in a screenshot (modules/Redact.qml).

    redact.py find PICTURE              JSON {w, h, boxes: [{x, y, w, h, what}]}: e-mails, phone numbers, card numbers,
                                        keys and passwords it can read in it
    redact.py cover PICTURE OUT         the boxes as JSON [[x, y, w, h], …] on stdin; writes a copy with them painted over

Read on this computer (tesseract). The boxes are solid, not blurred: a blur can be undone. The copy has
none of the original's hidden information (when, where, which program).
"""
import csv, io, json, os, re, subprocess, sys
from PIL import Image, ImageDraw, ImageOps

WHAT = [
    ("E-mail", re.compile(r"[\w.+-]+ ?@ ?[\w-]+(?:\.[\w-]+)+")),
    ("Key", re.compile(r"\b(?:sk|pk|rk)[-_][\w-]{12,}|\bgh[pousr]_\w{16,}|\bgithub_pat_\w{16,}|\bglpat-[\w-]{16,}|\bxox[abprs]-[\w-]{10,}|\bAKIA[0-9A-Z]{12,}|"
                       r"\bAIza[\w-]{25,}|\beyJ[\w-]{10,}(?:\.[\w-]*){0,2}|-----BEGIN [A-Z ]+-----")),
    ("Password", re.compile(r"(?i)(?:pass(?:word|wd|phrase|code)?|pwd|secret|token|api[ _-]?key|access[ _-]?key|client[ _-]?secret)\w*[\"']?\s*[:=]\s*[\"']?(?P<v>[^\s\"',;]{4,})")),
    ("Bank account", re.compile(r"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){3,7}(?: ?[A-Z0-9]{1,3})?\b")),
    ("Card number", re.compile(r"\b(?:\d[ -]?){12,18}\d\b")),
    ("Phone number", re.compile(r"(?<![\w.:/-])(?:\+\d|\(\d|\d)[\d ().-]{7,18}\d(?![\w:/-])")),
    ("Key", re.compile(r"(?<![\w/.-])(?=(?:[A-Za-z+=_-]*\d){3})(?=[\w+=-]*[A-Za-z])[A-Za-z0-9+=_-]{28,}(?![\w/-])")),
    ("Address on the network", re.compile(r"\b(?:\d{1,3}\.){3}\d{1,3}\b|\b(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}\b")),
]
DATE = re.compile(r"^\(?(?:(?:19|20)\d\d[-./ ]\d{1,2}[-./ ]\d{1,2}|\d{1,2}[-./ ]\d{1,2}[-./ ](?:19|20)?\d\d)\b")


def luhn(s):
    n = [int(c) for c in s if c.isdigit()][::-1]
    t = sum(n[0::2]) + sum(sum(divmod(2 * x, 10)) for x in n[1::2])
    return t > 0 and t % 10 == 0


def fits(what, s):
    digits = sum(c.isdigit() for c in s)
    if what == "Card number":
        return 13 <= digits <= 19 and luhn(s)
    if what == "Phone number":
        return 9 <= digits <= 15 and not DATE.match(s) and (s[0] in "+(" or s[0] == "0" or re.search(r"[ ()-]", s)) and not re.search(r"\.\d+\.", s)
    if what == "Address on the network":
        return ":" in s or all(int(x) < 256 for x in s.split("."))
    return True


def lines(img, scale):
    """The words tesseract reads, line by line: [[(text, x, y, w, h)]]"""
    buf = io.BytesIO()
    img.save(buf, "PNG", compress_level=1)
    r = subprocess.run(["tesseract", "stdin", "stdout", "-l", "eng", "--psm", "11", "--dpi", "192", "tsv"], input=buf.getvalue(),
                       capture_output=True, timeout=90, env={**os.environ, "OMP_THREAD_LIMIT": "4"})
    out = {}
    for w in csv.DictReader(io.StringIO(r.stdout.decode("utf-8", "replace")), delimiter="\t", quoting=csv.QUOTE_NONE):
        if (w.get("text") or "").strip() and w.get("level") == "5":
            out.setdefault((w["block_num"], w["par_num"], w["line_num"]), []).append(
                (w["text"].strip(), *(int(w[k]) / scale for k in ("left", "top", "width", "height"))))
    return list(out.values())


def find(path):
    img = ImageOps.exif_transpose(Image.open(path)).convert("L")
    W, H = img.size
    scale = 2 if max(W, H) <= 4000 else 1               # small letters read much better twice as big
    big = img.resize((W * scale, H * scale), Image.LANCZOS) if scale > 1 else img
    boxes = []
    for words in lines(big, scale):
        text, at = "", []
        for w in words:
            if text:
                text += " "
            at.append((len(text), len(text) + len(w[0]), w))
            text += w[0]
        taken = []
        for what, rx in WHAT:
            for m in rx.finditer(text):
                a, b = m.span("v") if "v" in rx.groupindex else m.span()
                if any(a < y and x < b for x, y in taken) or not fits(what, text[a:b].strip()):
                    continue
                taken.append((a, b))
                xs = []
                for s, e, (t, x, y, w, h) in at:
                    if s < b and a < e:
                        # only its part of a longer word ("password=…"); a little more on each side
                        l, r = max(0, a - s) / len(t), min(e, b) - s
                        xs.append((x + w * l, y, x + w * r / len(t), y + h))
                x0, y0, x1, y1 = min(q[0] for q in xs), min(q[1] for q in xs), max(q[2] for q in xs), max(q[3] for q in xs)
                p = max(3, (y1 - y0) * 0.25)
                x0, y0, x1, y1 = max(0, x0 - p), max(0, y0 - p), min(W, x1 + p), min(H, y1 + p)
                boxes.append({"x": round(x0), "y": round(y0), "w": round(x1 - x0), "h": round(y1 - y0), "what": what})
    return {"w": W, "h": H, "boxes": boxes}


def cover(path, out, boxes):
    img = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    d = ImageDraw.Draw(img)
    for x, y, w, h in boxes:
        d.rectangle([int(x), int(y), int(x + w + 0.999), int(y + h + 0.999)], fill=(24, 24, 28))
    clean = Image.new("RGB", img.size)
    clean.paste(img)
    with open(os.open(out, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "wb") as f:
        clean.save(f, "PNG")


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[:1] == ["find"] and len(a) == 2:
            print(json.dumps(find(a[1])))
        elif a[:1] == ["cover"] and len(a) == 3:
            cover(a[1], a[2], json.load(sys.stdin))
            print(json.dumps({"ok": True}))
        else:
            print(__doc__.strip())
            sys.exit(2)
    except (OSError, ValueError, subprocess.TimeoutExpired) as e:
        print(json.dumps({"error": "Couldn't read the picture" if a[:1] == ["find"] else "Couldn't save the picture", "why": type(e).__name__}))
