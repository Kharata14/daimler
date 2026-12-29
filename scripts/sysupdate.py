#!/usr/bin/env python3
"""Around system updates (Arch and its relatives), for the island, the Store and Settings › Health.

    sysupdate.py status [--now]   JSON {news, files, restart}
    sysupdate.py read LINK        this news has been read: don't mention it again
    sysupdate.py diff FILE        what a new settings file changes, line by line (JSON)
    sysupdate.py keep|take FILE   (asks for the password) keep yours, or take the new one. The one
                                  that isn't used is moved to /var/backups/daimler, never deleted

news     Arch sometimes asks for a step by hand before an update. Only news newer than your last full
         update, that asks for something, and that is about a package you have.
files    the *.pacnew files pacman leaves beside a settings file you changed.
restart  only when something really stops working until then: the running kernel's drivers are gone
         from the disk, or the NVIDIA driver no longer fits its libraries.
Nothing in the news is ever run or followed by itself.
"""
import difflib, glob, html, json, os, re, shutil, subprocess, sys, time, urllib.request
import xml.etree.ElementTree as ET
from email.utils import parsedate_to_datetime

FEED = "https://archlinux.org/feeds/news/"
STATE = os.path.expanduser("~/.local/state/daimler")
CACHE = os.path.join(STATE, "archnews.xml")
READ = os.path.join(STATE, "archnews-read.json")
LOG = os.environ.get("DAIMLER_PACMAN_LOG") or "/var/log/pacman.log"
ETC = os.environ.get("DAIMLER_ETC") or "/etc"
ASKS = re.compile(r"manual(ly)? intervention|manual(ly)? (step|action|migrat)|breaking change|before (you )?(updat|upgrad)|must be (run|done|removed|uninstalled)|malicious|compromised|need(s)? to be (re)?(installed|enrolled|migrated|renamed)", re.I)
WORDS = {"which", "file", "time", "make", "patch", "base", "all", "and", "for", "to", "the", "update", "users", "next", "linux", "release", "less", "at", "sh", "man", "by", "will", "be", "a"}
# taking the package's version of these would lock you out or stop the computer from starting
NEVER = re.compile(r"/etc/(passwd|shadow|group|gshadow|subuid|subgid|sudoers|fstab|crypttab|hostname|hosts|machine-id|mkinitcpio\.conf|default/grub|locale\.gen)$|/etc/(pam\.d|sudoers\.d|mkinitcpio\.d|cryptsetup.*)/")


def load(p, default):
    try:
        with open(p) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save(p, text):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p + ".new", "w") as f:
        f.write(text)
    os.replace(p + ".new", p)


# ------------------------------------------------------------------ news
def last_upgrade():
    """when the last full update that went through finished"""
    at, full = 0, False
    try:
        with open(LOG, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 3_000_000))
            for raw in f:
                if b"starting full system upgrade" in raw:
                    full = True
                elif full and b"transaction completed" in raw:
                    m = re.match(rb"\[(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d{4})\]", raw)
                    if m:
                        at = time.mktime(time.strptime(m[1].decode()[:19], "%Y-%m-%dT%H:%M:%S"))
                    full = False
    except OSError:
        pass
    return at


def feed(now=False):
    try:
        fresh = time.time() - os.path.getmtime(CACHE) < 5 * 3600
    except OSError:
        fresh = False
    if now or not fresh:
        try:
            rq = urllib.request.Request(FEED, headers={"User-Agent": "Mozilla/5.0 (feed reader)"})
            with urllib.request.urlopen(rq, timeout=12) as r:
                raw = r.read(2_000_000).decode("utf-8", "replace")
            if "<!DOCTYPE" not in raw and "<!ENTITY" not in raw:
                ET.fromstring(raw)
                save(CACHE, raw)
        except (OSError, ValueError, ET.ParseError):
            pass                                  # offline: what was read last time
    try:
        with open(CACHE) as f:
            return ET.fromstring(f.read()).iter("item")
    except (OSError, ET.ParseError):
        return []


def news(now=False):
    if not shutil.which("pacman"):
        return []
    have = set(subprocess.run(["pacman", "-Qq"], capture_output=True, text=True).stdout.split())
    since, seen, out = last_upgrade(), set(load(READ, [])), []
    since = max(since, time.time() - 90 * 86400)
    for it in feed(now):
        title = (it.findtext("title") or "").strip()
        link = (it.findtext("link") or "").strip()
        body = it.findtext("description") or ""
        try:
            at = parsedate_to_datetime(it.findtext("pubDate") or "").timestamp()
        except (TypeError, ValueError):
            continue
        text = html.unescape(re.sub(r"<[^>]+>", " ", html.unescape(body)))
        if at <= since or link in seen or not link.startswith("https://archlinux.org/") or not ASKS.search(title + " " + text):
            continue
        aur = re.search(r"\bAUR\b", title) and re.search(r"malicious|compromised", title, re.I)
        named = [w for w in re.findall(r"[a-z0-9][a-z0-9@._+-]*[a-z0-9]", title.lower()) if w in have and w not in WORDS]
        if not named and not aur:
            continue
        out.append({"title": title, "link": link, "t": int(at), "package": named[0] if named else ""})
    return out


# ------------------------------------------------------------------ settings files left behind
def valid(new):
    """a .pacnew inside /etc that is a plain file, reached without links"""
    p = os.path.abspath(new)
    return p == new and p.startswith(ETC + "/") and p.endswith(".pacnew") and os.path.isfile(p) and not os.path.islink(p) \
        and os.path.realpath(p) == os.path.join(os.path.realpath(ETC), os.path.relpath(p, ETC))


def text(p):
    with open(p, "rb") as f:
        b = f.read(400_000)
    if b"\0" in b:
        raise ValueError
    return b.decode("utf-8", "replace").splitlines()


def why_not(old, new):
    """a reason the package's version can't simply replace yours ("" when it can)"""
    if NEVER.search("/etc" + old[len(ETC):]):
        return "The computer needs what's in yours"
    try:
        a, b = text(old), text(new)
    except (OSError, ValueError):
        return ""
    live = lambda ls: [l.strip() for l in ls if l.strip() and l.strip()[0] not in "#;"]
    if live(a) and not live(b):
        return "The new one is empty until it's filled in"
    if old.endswith("/pacman.conf"):
        lost = [l for l in live(a) if l.startswith("[") and l not in live(b)]
        if lost:
            return "You'd lose package sources: " + ", ".join(l.strip("[]") for l in lost[:3]) + ("…" if len(lost) > 3 else "")
    return ""


def files():
    out = []
    for d, _, names in os.walk(ETC, onerror=lambda e: None):
        for n in names:
            new = os.path.join(d, n)
            if not n.endswith(".pacnew") or not valid(new):
                continue
            old = new[:-7]
            e = {"file": new, "name": old, "mine": None, "theirs": None, "why": why_not(old, new), "t": int(os.path.getmtime(new))}
            try:
                delta = [l for l in difflib.ndiff(text(old), text(new)) if l[:1] in "+-"] if os.path.getsize(new) < 60_000 else None
                if delta is not None:
                    e["mine"], e["theirs"] = sum(l[0] == "-" for l in delta), sum(l[0] == "+" for l in delta)
            except (OSError, ValueError):
                pass
            e["same"] = e["mine"] == 0 and e["theirs"] == 0
            out.append(e)
    return sorted(out, key=lambda e: e["name"])


def diff(new):
    if not valid(new):
        return {"error": "It's no longer there"}
    try:
        a, b = text(new[:-7]), text(new)
    except FileNotFoundError:
        return {"error": "The one it belongs to is gone"}
    except PermissionError:
        return {"error": "Only the administrator can read this one"}
    except (OSError, ValueError):
        return {"error": "It isn't a text file"}
    lines = [{"k": l[0], "text": l[1:][:300]} for l in list(difflib.unified_diff(a, b, n=1, lineterm=""))[2:]]
    return {"lines": lines[:400], "more": max(0, len(lines) - 400)}


SWAP = r'''set -eu; umask 022
n="$2"; o="${n%.pacnew}"
case "$n" in /etc/*.pacnew) ;; *) exit 9 ;; esac
case "$n" in *"/../"*|*"/./"*|*"//"*) exit 9 ;; esac
[ -f "$n" ] && [ ! -L "$n" ] && [ "$(realpath -e -- "$n")" = "$n" ] || exit 9
b="/var/backups/daimler/$(date +%Y%m%d-%H%M%S)"; install -d -m 700 /var/backups/daimler "$b" "$b$(dirname -- "$o")"
if [ "$1" = keep ]; then mv -T -- "$n" "$b$n"
elif [ "$1" = take ]; then { [ ! -e "$o" ] && [ ! -L "$o" ]; } || cp -a -T -- "$o" "$b$o"; mv -T -- "$n" "$o"
else exit 9; fi
printf '%s\n' "$b"'''


def swap(what, new):
    if not valid(new) or ETC != "/etc":
        return {"error": "It's no longer there"}
    if what == "take" and why_not(new[:-7], new):
        return {"error": why_not(new[:-7], new)}
    r = subprocess.run(["pkexec", "sh", "-c", SWAP, "_", what, new], capture_output=True, text=True)
    if r.returncode in (126, 127):
        return {"error": "Cancelled"}
    return {"ok": True, "backup": r.stdout.strip()} if r.returncode == 0 else {"error": "It couldn't be changed"}


# ------------------------------------------------------------------ restart
def restart(modules="/usr/lib/modules", release=None, loaded=None, libs="/usr/lib/libnvidia-ml.so.*.*"):
    d = os.path.join(modules, release or os.uname().release)
    if os.path.isdir(modules) and os.listdir(modules) and not (os.path.exists(d + "/modules.dep") and os.path.isdir(d + "/kernel")):
        return {"why": "kernel", "text": "USB sticks and other new devices may not work until then"}
    if loaded is None:
        try:
            with open("/sys/module/nvidia/version") as f:
                loaded = f.read().strip()
        except OSError:
            loaded = ""
    have = [p.split(".so.")[1] for p in glob.glob(libs)]
    if loaded and have and loaded not in have:
        return {"why": "nvidia", "text": "Games and video may not start until then"}
    return None


if __name__ == "__main__":
    a = sys.argv[1:] or ["status"]
    if a[0] == "status":
        r = {"news": news("--now" in a) if "--no-news" not in a else [], "files": files() if shutil.which("pacman") else [], "restart": restart()}
    elif a[0] == "read" and len(a) > 1:
        save(READ, json.dumps((load(READ, []) + [a[1]])[-60:])); r = {"ok": True}
    elif a[0] == "diff" and len(a) > 1:
        r = diff(a[1])
    elif a[0] in ("keep", "take") and len(a) > 1:
        r = swap(a[0], a[1])
    else:
        sys.exit(__doc__)
    print(json.dumps(r))
