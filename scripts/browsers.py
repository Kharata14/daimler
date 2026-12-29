#!/usr/bin/env python3
"""Whose browser window is it? (services/Browsers.qml: one dock icon per browser profile)

    browsers.py list                    JSON {browser: {profiles: [{id, name, letter, color, pic}]}}
    browsers.py wait CLASS PID SINCE    the window of CLASS that's been in front since SINCE (ms): {ok, id, changed, info}

All windows of Chrome, Brave and the like come from one program and look the same to the desktop. But
the browser notes which profile was used last, up to 10 seconds after a window comes to the front. So:
if that note is written while the window is in front, it names the window's profile; if it isn't
written in all that time, it was right already (or the browser missed that it's in front: that's why
an unchanged note counts for less than a changed one, see learn() in services/Browsers.qml).

Only read from the browser's "Local State" file: each profile's name, colour and picture. Nothing
leaves this computer, and history, passwords and e-mail addresses are never looked at.
"""
import colorsys, json, os, re, sys, time

HOME = os.path.expanduser("~")
CONF = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
DIRS = {"google-chrome": "google-chrome", "google-chrome-beta": "google-chrome-beta", "google-chrome-unstable": "google-chrome-unstable",
        "chromium": "chromium", "brave-browser": "BraveSoftware/Brave-Browser", "brave-browser-beta": "BraveSoftware/Brave-Browser-Beta",
        "brave-browser-nightly": "BraveSoftware/Brave-Browser-Nightly", "vivaldi-stable": "vivaldi", "vivaldi-snapshot": "vivaldi-snapshot",
        "microsoft-edge": "microsoft-edge", "microsoft-edge-beta": "microsoft-edge-beta", "microsoft-edge-dev": "microsoft-edge-dev"}
FLATPAK = {"com.google.chrome": ("com.google.Chrome", "google-chrome"), "org.chromium.chromium": ("org.chromium.Chromium", "chromium"),
           "com.brave.browser": ("com.brave.Browser", "BraveSoftware/Brave-Browser"), "com.microsoft.edge": ("com.microsoft.Edge", "microsoft-edge"),
           "com.vivaldi.vivaldi": ("com.vivaldi.Vivaldi", "vivaldi")}
# told apart at a glance, for profiles that have no colour of their own (or the same one)
COLORS = ["#3b82f6", "#f97316", "#22c55e", "#a855f7", "#ec4899", "#14b8a6", "#eab308", "#ef4444"]
SETTLE = 12.0      # s: the browser writes its note within 10


def folder(key):
    if key in FLATPAK:
        app, d = FLATPAK[key]
        return os.path.join(HOME, ".var/app", app, "config", d)
    return os.path.join(CONF, DIRS[key]) if key in DIRS else ""


def own_color(v):
    """The profile's theme colour, if it chose one that's more than a grey."""
    n = v.get("profile_highlight_color")
    if not isinstance(n, int):
        return None
    r, g, b = ((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    if s < 0.25 or not 0.12 < l < 0.92:
        return None
    r, g, b = colorsys.hls_to_rgb(h, min(0.62, max(0.45, l)), max(0.55, s))
    return h, "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


def letters(names):
    first = [(re.search(r"\w", n) or [n[:1] or "?"])[0].upper() for n in names]
    out = []
    for n, f in zip(names, first):
        if first.count(f) > 1:                       # "Person 1", "Person 2"; "Sam", "Sofia"
            num = re.search(r"(\d{1,2})\s*$", n)
            f = num.group(1) if num else n.strip()[:2].capitalize()
        out.append(f)
    return out


def read(d):
    """{profiles, last}, or None"""
    try:
        with open(os.path.join(d, "Local State"), encoding="utf-8") as f:
            p = json.load(f).get("profile") or {}
    except (OSError, ValueError, AttributeError):
        return None
    cache = p.get("info_cache") if isinstance(p.get("info_cache"), dict) else {}
    ids = sorted((k for k, v in cache.items() if isinstance(v, dict) and re.fullmatch(r"[\w .-]{1,80}", k) and k not in (".", "..")
                  and not v.get("is_omitted_from_profile_list")),
                 key=lambda k: (k != "Default", int((re.search(r"\d+$", k) or ["0"])[0]), k))
    names = []
    for k in ids:
        v = cache[k]
        n = v.get("name") or k
        if v.get("is_using_default_name") and v.get("gaia_given_name"):
            n = v["gaia_given_name"]
        names.append(" ".join(str(n).split())[:40] or k)
    hues, out = [], []
    chosen = {}
    for k in ids:                                    # colours of their own first, the others get what's left
        c = own_color(cache[k])
        if c and all(min(abs(c[0] - h), 1 - abs(c[0] - h)) > 0.07 for h in hues):
            hues.append(c[0])
            chosen[k] = c[1]
    free = []
    for c in COLORS:
        h = colorsys.rgb_to_hls(*(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)))[0]
        if all(min(abs(h - x), 1 - abs(h - x)) > 0.05 for x in hues):
            free.append(c)
    free = free or COLORS
    n = 0
    for k, name, letter in zip(ids, names, letters(names)):
        if k not in chosen:
            chosen[k] = free[n % len(free)]
            n += 1
        v, pic = cache[k], ""
        g = v.get("gaia_picture_file_name")
        if g and os.path.basename(str(g)) == g and v.get("use_gaia_picture", True) is not False:
            pic = os.path.join(d, k, g)
            pic = pic if os.path.isfile(pic) else ""
        out.append({"id": k, "name": name, "letter": letter, "color": chosen[k], "pic": pic})
    return {"profiles": out, "last": str(p.get("last_used") or "Default")}


def dir_of(cls, pid):
    """The settings folder of the browser that owns this window ("" if it was started with one of its own)."""
    key = cls
    try:
        m = re.search(r"flatpak-([\w.-]+?)-\d+\.scope", open(f"/proc/{pid}/cgroup").read())
        if m and m.group(1).lower() in FLATPAK:
            key = m.group(1).lower()
        args = open(f"/proc/{pid}/cmdline", errors="replace").read().replace("\0", "\n")
    except OSError:
        return key, folder(key)
    d = folder(key)
    m = re.search(r"--user-data-dir=([^\n]+)", args)
    if m and os.path.realpath(m.group(1).strip()) != os.path.realpath(d):
        return key, ""
    return key, d


def wait(cls, pid, since):
    key, d = dir_of(cls, pid)
    f = os.path.join(d, "Local State")
    if not d or not os.path.isfile(f):
        return {"ok": False, "key": key}
    before = (read(d) or {}).get("last")
    while time.time() < since + SETTLE:
        try:
            if os.stat(f).st_mtime > since + 0.5:
                break
        except OSError:                              # (being replaced right now)
            pass
        time.sleep(0.3)
    r = read(d)
    if not r:
        return {"ok": False, "key": key}
    return {"ok": True, "key": key, "id": r["last"] if any(p["id"] == r["last"] for p in r["profiles"]) else "",
            "changed": r["last"] != before, "info": r}


if __name__ == "__main__":
    a = sys.argv[1:]
    if a == ["list"]:
        out = {}
        for k in [*DIRS, *FLATPAK]:
            r = read(folder(k))
            if r and r["profiles"]:
                out[k] = r
        print(json.dumps(out, ensure_ascii=False))
    elif a[:1] == ["wait"] and len(a) == 4 and a[2].isdigit() and a[3].isdigit():
        print(json.dumps(wait(a[1], a[2], int(a[3]) / 1000), ensure_ascii=False))
    else:
        print(__doc__.strip())
        sys.exit(2)
