#!/usr/bin/env python3
"""Clipboard history for the island's shelf (cliphist).
    clip.py list [n]   -> [{"id", "kind": text|image, "text", "path"}]   (pictures decoded to ~/.cache/daimler/clip)
    clip.py copy <id>  put it back on the clipboard
"""
import json
import os
import re
import subprocess
import sys

CACHE = os.path.expanduser("~/.cache/daimler/clip")


def run(*c, inp=None):
    return subprocess.run(c, input=inp, capture_output=True, timeout=6)


def entries(n):
    out = []
    raw = run("cliphist", "list").stdout.decode(errors="replace").splitlines()
    os.makedirs(CACHE, exist_ok=True)
    keep = set()
    for line in raw[: n * 2]:
        if "\t" not in line:
            continue
        cid, prev = line.split("\t", 1)
        m = re.match(r"\[\[ binary data .*?(png|jpe?g|webp|gif|bmp)", prev)
        if m:
            path = os.path.join(CACHE, f"{cid}.{m.group(1).replace('jpeg', 'jpg')}")
            if not os.path.exists(path):
                data = run("cliphist", "decode", cid).stdout
                if not data:
                    continue
                open(path, "wb").write(data)
            keep.add(os.path.basename(path))
            out.append({"id": cid, "kind": "image", "text": "", "path": path})
        elif prev.startswith("[[ binary"):
            continue
        else:
            full = run("cliphist", "decode", cid).stdout.decode(errors="replace")
            if not full.strip():
                continue
            out.append({"id": cid, "kind": "text", "text": full[:2000], "path": ""})
        if len(out) >= n:
            break
    for f in os.listdir(CACHE):   # pictures no longer in the history
        if f not in keep:
            try:
                os.remove(os.path.join(CACHE, f))
            except OSError:
                pass
    return out


if __name__ == "__main__":
    a = sys.argv[1:] or ["list"]
    if a[0] == "list":
        print(json.dumps(entries(int(a[1]) if len(a) > 1 else 24), ensure_ascii=False))
    elif a[0] == "copy" and len(a) > 1:
        data = run("cliphist", "decode", a[1]).stdout
        subprocess.run(["wl-copy"], input=data)
