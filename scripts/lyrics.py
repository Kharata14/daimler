#!/usr/bin/env python3
"""Time-synced lyrics for the island, from lrclib.net (free, no account).
    lyrics.py <artist> <title> <seconds>  ->  [[ms, "line"], ...]  ([] if none / not synced)
Cached in ~/.cache/daimler/lyrics (misses too, for a day)."""
import hashlib
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

CACHE = os.path.expanduser("~/.cache/daimler/lyrics")


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Daimler desktop (lyrics on the island)"})
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.load(r)


def parse(lrc):
    out = []
    for line in (lrc or "").splitlines():
        m = re.match(r"\[(\d+):(\d+(?:\.\d+)?)\](.*)", line)
        if m:
            out.append([int((int(m.group(1)) * 60 + float(m.group(2))) * 1000), m.group(3).strip()])
    return out


def main():
    artist, title = sys.argv[1], sys.argv[2]
    dur = float(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3] else 0
    clean = re.sub(r"\s*[\(\[](feat|ft|with|remaster|live|official|lyrics|audio|video)[^\)\]]*[\)\]]", "", title, flags=re.I).strip()
    key = hashlib.sha1(f"{artist}|{clean}".lower().encode()).hexdigest()
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, key + ".json")
    try:
        d = json.load(open(path))
        if d or time.time() - os.path.getmtime(path) < 86400:
            print(json.dumps(d)); return
    except (OSError, ValueError):
        pass
    lines = []
    try:
        q = {"artist_name": artist, "track_name": clean}
        if dur > 0:
            q["duration"] = int(dur)
        try:
            lines = parse(get("https://lrclib.net/api/get?" + urllib.parse.urlencode(q)).get("syncedLyrics"))
        except Exception:
            pass
        if not lines:
            for r in get("https://lrclib.net/api/search?" + urllib.parse.urlencode({"track_name": clean, "artist_name": artist}))[:5]:
                if r.get("syncedLyrics") and (not dur or abs((r.get("duration") or 0) - dur) < 8):
                    lines = parse(r["syncedLyrics"]); break
    except Exception:
        print("[]"); return   # offline: don't cache the miss
    json.dump(lines, open(path, "w"))
    print(json.dumps(lines))


if __name__ == "__main__":
    main()
