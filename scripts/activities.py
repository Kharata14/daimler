"""Live activities for the island: browser downloads and Steam installs/updates.

Prints one JSON object per line:
  {"op": "set",  "id", "kind", "title", "sub", "progress" (0..1, or -1 = unknown), "icon"}
  {"op": "done", "id", "kind", "title", "sub", "path", "icon"}
  {"op": "drop", "id"}

Idle cost is ~nothing: it sleeps on inotify (inotifywait) for ~/Downloads and only polls (1 s)
while something is actually downloading. Steam's download folder is checked every 10 s.
"""
from __future__ import annotations

import json
import os
import re
import ctypes
import select
import signal
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
DL = os.path.join(HOME, "Downloads")
PARTIAL = (".crdownload", ".part", ".download")
STALL = 120          # s without growth: a paused/abandoned download stops being shown


def out(**kw) -> None:
    print(json.dumps(kw, ensure_ascii=False), flush=True)


def size(n: float) -> str:
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f} {unit}" if unit in ("B", "KB") else f"{n:.1f} {unit}"
        n /= 1024
    return f"{n:.1f} GB"


class Downloads:
    def __init__(self) -> None:
        self.partials: dict[int, dict] = {}
        self.first = True

    def scan(self) -> None:
        now = time.time()
        entries: dict[int, tuple[str, int, float]] = {}
        try:
            for e in os.scandir(DL):
                try:
                    st = e.stat(follow_symlinks=False)
                except OSError:
                    continue
                entries[st.st_ino] = (e.name, st.st_size, st.st_mtime)
        except OSError:
            return
        for ino, (name, sz, mtime) in entries.items():
            if not name.endswith(PARTIAL):
                continue
            p = self.partials.get(ino)
            if p is None:
                # leftovers from before (not written to for a while) aren't downloads in progress
                if self.first and now - mtime > 30:
                    continue
                p = self.partials[ino] = {"size": sz, "t": now, "speed": 0.0, "start": now, "grew": 0.0, "shown": False}
            else:
                dt = now - p["t"]
                if dt > 0.2:
                    inst = max(0.0, (sz - p["size"]) / dt)
                    p["speed"] = inst if p["speed"] == 0 else p["speed"] * 0.6 + inst * 0.4
                    if sz > p["size"]:
                        p["grew"] = now
                    p["size"], p["t"] = sz, now
            p["name"] = name
            if not p["grew"] or now - p["grew"] > STALL:   # only files that are actually growing
                if p["shown"]:
                    out(op="drop", id=f"dl{ino}")
                    p["shown"] = False
                continue
            if now - p["start"] >= 1.5:   # tiny downloads just say "done"
                title = re.sub(r"\.(crdownload|part|download)$", "", name)
                if title.startswith("Unconfirmed "):
                    title = "Downloading…"
                speed = f" · {size(p['speed'])}/s" if p["speed"] > 1024 else ""
                out(op="set", id=f"dl{ino}", kind="download", title=title, sub=size(p["size"]) + speed,
                    progress=-1, icon="download")
                p["shown"] = True
        for ino in list(self.partials):
            if ino not in entries:                      # deleted: cancelled
                if self.partials[ino]["shown"]:
                    out(op="drop", id=f"dl{ino}")
                del self.partials[ino]
            elif not entries[ino][0].endswith(PARTIAL):  # renamed to its real name: finished
                name, sz, _ = entries[ino]
                out(op="done", id=f"dl{ino}", kind="download", title=name, sub="Downloaded · " + size(sz),
                    path=os.path.join(DL, name), icon="download_done")
                del self.partials[ino]
        self.first = False

    @property
    def active(self) -> bool:
        return bool(self.partials)


class Steam:
    def __init__(self) -> None:
        self.libs = self._libraries()
        self.active_ids: dict[str, dict] = {}

    @staticmethod
    def _libraries() -> list[str]:
        roots = [os.path.join(HOME, ".local/share/Steam"), os.path.join(HOME, ".steam/steam")]
        libs: list[str] = []
        for r in roots:
            vdf = os.path.join(r, "steamapps", "libraryfolders.vdf")
            try:
                with open(vdf, encoding="utf-8", errors="replace") as f:
                    for path in re.findall(r'"path"\s+"([^"]+)"', f.read()):
                        sa = os.path.join(path, "steamapps")
                        if os.path.isdir(sa) and os.path.realpath(sa) not in map(os.path.realpath, libs):
                            libs.append(sa)
            except OSError:
                pass
        return libs

    @staticmethod
    def _manifest(lib: str, appid: str) -> dict:
        try:
            with open(os.path.join(lib, f"appmanifest_{appid}.acf"), encoding="utf-8", errors="replace") as f:
                return dict(re.findall(r'"(\w+)"\s+"([^"]*)"', f.read()))
        except OSError:
            return {}

    def scan(self) -> None:
        now = time.time()
        seen: set[str] = set()
        for lib in self.libs:
            try:
                ids = [d for d in os.listdir(os.path.join(lib, "downloading")) if d.isdigit()]
            except OSError:
                continue
            for appid in ids:
                m = self._manifest(lib, appid)
                total, done = int(m.get("BytesToDownload", 0) or 0), int(m.get("BytesDownloaded", 0) or 0)
                a = self.active_ids.setdefault(appid, {"done": done, "moved": now, "shown": False, "lib": lib,
                                                       "name": m.get("name", f"App {appid}")})
                if done != a["done"]:
                    a["done"], a["moved"] = done, now
                seen.add(appid)
                if now - a["moved"] > STALL or total == 0:    # queued / paused: not news
                    if a["shown"]:
                        out(op="drop", id=f"steam{appid}")
                        a["shown"] = False
                    continue
                pct = done / total
                out(op="set", id=f"steam{appid}", kind="steam", title=a["name"],
                    sub=f"Steam · {size(done)} of {size(total)}", progress=round(pct, 4), icon="sports_esports")
                a["shown"] = True
        for appid in list(self.active_ids):
            if appid in seen:
                continue
            a = self.active_ids.pop(appid)
            m = self._manifest(a["lib"], appid)
            if a["shown"] and m.get("StateFlags") == "4":
                out(op="done", id=f"steam{appid}", kind="steam", title=a["name"], sub="Ready to play",
                    path="", icon="sports_esports")
            elif a["shown"]:
                out(op="drop", id=f"steam{appid}")

    @property
    def active(self) -> bool:
        return any(a["shown"] for a in self.active_ids.values())


def main() -> None:
    downloads, steam = Downloads(), Steam()
    watch = None
    if os.path.isdir(DL) and shutil.which("inotifywait"):
        def die_with_us() -> None:   # PR_SET_PDEATHSIG: inotifywait goes when we do
            ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, signal.SIGTERM)
        watch = subprocess.Popen(["inotifywait", "-m", "-q", "-e", "create,moved_to,moved_from,delete,close_write",
                                  "--format", "%e", DL], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
                                 preexec_fn=die_with_us)
    downloads.scan()
    steam.scan()
    last_steam = time.time()
    parent = os.getppid()
    try:
        loop(downloads, steam, watch, parent, last_steam)
    finally:
        if watch:
            watch.kill()


def loop(downloads: Downloads, steam: Steam, watch, parent: int, last_steam: float) -> None:
    while True:
        busy = downloads.active
        timeout = 1.0 if busy or steam.active else 10.0
        if watch and watch.stdout:
            r, _, _ = select.select([watch.stdout], [], [], timeout)
            if r:
                line = watch.stdout.readline()
                if not line:            # inotifywait died: fall back to polling
                    watch = None
        else:
            time.sleep(timeout if busy else 3.0)
        if os.getppid() != parent:      # the shell is gone
            break
        downloads.scan()
        if time.time() - last_steam >= (1.5 if steam.active else 10):
            steam.scan()
            last_steam = time.time()


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
