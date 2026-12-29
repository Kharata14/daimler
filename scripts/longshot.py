#!/usr/bin/env python3
"""Long screenshots: pick an area, scroll down through it, and the frames are joined into one tall picture.

    longshot.py run [--region "X,Y WxH"]   pick the area (slurp) unless given, then capture until
                                           the stop file appears (longshot.py stop) or 2 minutes pass.
                                           Prints JSON lines: {"state":"capturing","height":N} while it
                                           runs, then {"state":"done","path":...} or {"state":"error",...}
    longshot.py stop                       finish
    longshot.py stitch OUT FRAME...        join saved frames (for tests)

Fixed parts that don't move while you scroll (a page's header, a chat's input bar) are kept once:
rows that stay the same between two frames are left out of the joining. The picture is saved in
Pictures › Screenshots and copied, so the island shows it like any screenshot.
"""
import datetime
import io
import json
import os
import subprocess
import sys
import time

import numpy as np
from PIL import Image

RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
STOP = os.path.join(RUN, "daimler-longshot.stop")
LIMIT_S = 120
MAX_H = 40000


def say(**k):
    print(json.dumps(k), flush=True)


def grab(region):
    p = subprocess.run(["grim", "-g", region, "-t", "ppm", "-"], capture_output=True, timeout=5)
    if p.returncode or not p.stdout:
        return None
    return np.asarray(Image.open(io.BytesIO(p.stdout)).convert("RGB"))


def sig(f):
    """Each row reduced to 96 column averages (grey): enough to match rows, quick to compare."""
    g = f.astype(np.float32).mean(axis=2)
    w = g.shape[1] - g.shape[1] % 96 or g.shape[1]
    return g[:, :w].reshape(g.shape[0], 96, -1).mean(axis=2) if w >= 96 else g


class Stitcher:
    def __init__(self, first):
        self.first, self.prev, self.ps = first, first, sig(first)
        self.top = self.bot = None          # fixed rows at the top / bottom, from the first real scroll
        self.pieces = []                    # new rows, in order
        self.height = first.shape[0]

    def add(self, f):
        if f.shape != self.prev.shape:
            return False
        s = sig(f)
        row = np.abs(s - self.ps).mean(axis=1)
        if row.max() < 1.0:                 # nothing moved
            return False
        H = f.shape[0]
        same = row < 1.5
        t = 0
        while t < H // 3 and same[t]:
            t += 1
        b = 0
        while b < H // 3 and same[H - 1 - b]:
            b += 1
        mid = H - t - b
        if mid < 60:
            return False
        if self.top is None:
            self.top, self.bot = t, b
        t, b = max(t, self.top), max(b, self.bot)
        mid = H - t - b
        P, C = self.ps[t:H - b], s[t:H - b]
        best, bd = None, 1e9
        for d in range(1, mid - 30):        # C's row r is P's row r + d: the page moved up by d
            e = np.abs(P[d:] - C[:mid - d]).mean()
            if e < bd:
                bd, best = e, d
        if best is None or bd > 6.0:        # no match: scrolled too far between two frames or not a scroll
            say(state="warn", text="Scroll a little slower")
            return False
        e = H - self.bot                    # pieces always end at the same line (above the fixed bottom)
        self.pieces.append(f[e - best:e])
        self.height += best
        self.prev, self.ps = f, s
        return True

    def image(self):
        f0 = self.first
        H = f0.shape[0]
        b = self.bot or 0
        parts = [f0[:H - b]] + self.pieces + [self.prev[H - b:]]
        return Image.fromarray(np.concatenate(parts, axis=0))


def save(img):
    pics = subprocess.run(["xdg-user-dir", "PICTURES"], capture_output=True, text=True).stdout.strip() \
        or os.path.expanduser("~/Pictures")
    d = os.path.join(pics, "Screenshots")
    os.makedirs(d, exist_ok=True)
    path = os.path.join(d, datetime.datetime.now().strftime("Long screenshot %Y-%m-%d %H-%M-%S.png"))
    img.save(path, optimize=False, compress_level=4)
    open(os.path.join(RUN, "daimler-shot"), "a").close()
    os.utime(os.path.join(RUN, "daimler-shot"))
    with open(path, "rb") as fh:
        subprocess.run(["wl-copy", "--type", "image/png"], stdin=fh, timeout=10)
    return path


def run(region):
    if not region:
        p = subprocess.run(["slurp", "-d"], capture_output=True, text=True)
        region = p.stdout.strip()
        if p.returncode or not region:
            say(state="cancelled")
            return 0
    try:
        os.unlink(STOP)
    except FileNotFoundError:
        pass
    time.sleep(0.2)                         # slurp's outline gone
    first = grab(region)
    if first is None:
        say(state="error", text="Couldn't capture the screen")
        return 1
    st = Stitcher(first)
    say(state="capturing", height=st.height)
    start = time.time()
    while not os.path.exists(STOP) and time.time() - start < LIMIT_S and st.height < MAX_H:
        time.sleep(0.18)
        f = grab(region)
        if f is not None and st.add(f):
            say(state="capturing", height=st.height)
    try:
        os.unlink(STOP)
    except FileNotFoundError:
        pass
    say(state="done", path=save(st.image()), height=st.height)
    return 0


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["run"]:
        sys.exit(run(a[2] if a[1:2] == ["--region"] and len(a) > 2 else ""))
    elif a[:1] == ["stop"]:
        open(STOP, "w").close()
    elif a[:1] == ["stitch"] and len(a) >= 3:
        fr = [np.asarray(Image.open(x).convert("RGB")) for x in a[2:]]
        st = Stitcher(fr[0])
        for f in fr[1:]:
            st.add(f)
        st.image().save(a[1])
        print(st.height)
    else:
        print(__doc__.strip())
        sys.exit(2)
