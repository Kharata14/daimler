#!/usr/bin/env python3
"""New versions of Daimler: it tells you, you decide. Nothing is installed by itself.

    update.py check [--now]   {"current", "latest", "newer", "notes", "url", "checked"}  (asks GitHub at most once a day)
    update.py update          get the newest release and install it (progress on stdout, last line JSON)

"check" reads GitHub's public page for the latest release; nothing about you or this computer is sent.
"update" uses the folder you installed from (a git checkout) or, if there isn't one, downloads the
release into ~/.local/share/daimler/source. Your settings stay; if the new version doesn't start,
the one you had comes back by itself (daimler-watchdog).
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

REPO = "Kharata14/daimler"
HOME = os.path.expanduser("~")
SHELL = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state", "daimler")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "daimler", "update.json")
DAY = 20 * 3600


def out(x):
    print(json.dumps(x, ensure_ascii=False), flush=True)


def say(s):
    print(s, flush=True)


def current():
    try:
        with open(os.path.join(SHELL, "VERSION")) as f:
            return f.read().strip()
    except OSError:
        return "0"


def ver(v):
    return tuple(int(x) for x in re.findall(r"\d+", v)[:3]) or (0,)


def installed():
    try:
        with open(os.path.join(STATE, "installed.json")) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def check(now=False, fresh=DAY):
    try:
        with open(CACHE) as f:
            c = json.load(f)
        if not now and time.time() - c.get("checked", 0) / 1000 < fresh:
            c["current"] = current()
            c["newer"] = ver(c.get("latest", "0")) > ver(c["current"])
            return c
    except (OSError, ValueError):
        pass
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/releases/latest",
                                 headers={"User-Agent": "Daimler-update-check", "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=15) as r:
        rel = json.load(r)
    tag = rel.get("tag_name", "")
    notes = re.sub(r"\r", "", rel.get("body") or "").strip()
    c = {"latest": tag.lstrip("v"), "tag": tag, "notes": notes[:1500], "url": rel.get("html_url", f"https://github.com/{REPO}/releases"),
         "checked": int(time.time() * 1000)}
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    with open(CACHE, "w") as f:
        json.dump(c, f)
    c["current"] = current()
    c["newer"] = ver(c["latest"]) > ver(c["current"])
    return c


def git(src, *a):
    return subprocess.run(["git", "-C", src, *a], capture_output=True, text=True, timeout=300)


def update():
    try:
        c = check(fresh=3600)       # what Settings just showed you (asks again if that's over an hour old)
    except Exception as e:
        return out({"ok": False, "error": "Couldn't reach GitHub (" + type(e).__name__ + ")"})
    if not c["newer"]:
        return out({"ok": True, "same": True, "version": c["current"]})
    tag = c["tag"]
    src = installed().get("source", "")
    if src and os.path.isdir(os.path.join(src, ".git")):
        if git(src, "status", "--porcelain", "--untracked-files=no").stdout.strip():
            return out({"ok": False, "error": f"You changed files in {src}: keep them with git, or update there by hand"})
        say(f"Getting Daimler {c['latest']}…")
        r = git(src, "fetch", "--quiet", "--tags", "origin")
        if r.returncode:
            return out({"ok": False, "error": "Couldn't download the update (no internet?)"})
        on_branch = git(src, "symbolic-ref", "-q", "HEAD").returncode == 0
        r = git(src, "merge", "--ff-only", "--quiet", tag) if on_branch else git(src, "checkout", "--quiet", tag)
        if r.returncode:
            return out({"ok": False, "error": f"Couldn't move {src} to {tag}: update there by hand (git pull)"})
    else:
        src = os.path.join(HOME, ".local/share/daimler/source")
        say(f"Downloading Daimler {c['latest']}…")
        if os.path.isdir(os.path.join(src, ".git")):
            r = git(src, "fetch", "--quiet", "--depth", "1", "origin", "tag", tag)
            r = r if r.returncode else git(src, "checkout", "--quiet", "--force", tag)
        else:
            os.makedirs(os.path.dirname(src), exist_ok=True)
            r = subprocess.run(["git", "clone", "--quiet", "--depth", "1", "--branch", tag, f"https://github.com/{REPO}.git", src],
                               capture_output=True, text=True, timeout=600)
        if r.returncode:
            return out({"ok": False, "error": "Couldn't download the update (no internet?)"})
    say("Installing…")
    r = subprocess.run(["bash", os.path.join(src, "install.sh")], capture_output=True, text=True, timeout=1800,
                       env=dict(os.environ, DAIMLER_UPDATE="1"))
    if r.returncode:
        m = re.search(r"Install these first:\s*(.+)", r.stdout)
        return out({"ok": False, "error": ("It needs new packages first: " + m.group(1).strip()) if m else
                    "The installer stopped: run ./install.sh in " + src + " to see why"})
    out({"ok": True, "version": c["latest"]})


def main():
    a = sys.argv[1:]
    if a[:1] == ["check"]:
        try:
            out(check(now="--now" in a))
        except Exception as e:
            out({"current": current(), "newer": False, "error": type(e).__name__})
    elif a[:1] == ["update"]:
        update()
    else:
        print(__doc__.strip())
        sys.exit(1)


if __name__ == "__main__":
    main()
