#!/usr/bin/env python3
"""Logs for Settings › Logs: see what's happening, or save everything in one file to send to someone.

    logs.py list                 JSON [{id, name, sub, icon, ok}] of the logs this computer has
    logs.py show ID [all|problems]   the last 400 lines of one log (as text)
    logs.py copy ID [all|problems]   copy what show prints
    logs.py open ID              write the log (last 5000 lines) to ~/.cache/daimler/logs/ID.txt and open it
    logs.py save [private|full] [folder]   one .zip in Downloads (or the folder) with every log and a short system summary;
                                 JSON {ok, path, size}. "private" (the default) blanks out your name, the
                                 computer's name, Wi-Fi names, addresses, e-mails and places.

Keys, passwords, tokens and calendar links are always blanked out, in every mode. Chats with Atlas are
never included. Nothing is sent anywhere: the file stays on this computer until you share it.
"""
import datetime, getpass, glob, io, json, os, pwd, re, shutil, socket, subprocess, sys, zipfile

HOME = os.path.expanduser("~")
RUN = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
CACHE = os.path.join(HOME, ".cache/daimler/logs")
SHELL = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENV = dict(os.environ, LC_ALL="C.UTF-8", SYSTEMD_COLORS="0", SYSTEMD_PAGER="")


def run(cmd, timeout=20, env=ENV):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, errors="replace", timeout=timeout, env=env)
        return r.stdout if r.stdout.strip() else r.stderr
    except (OSError, subprocess.SubprocessError):
        return ""


def has(tool):
    return shutil.which(tool) is not None


def tail_file(path, n):
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            size = f.tell()
            f.seek(max(0, size - 400 * n))   # about 400 bytes a line is plenty
            lines = f.read().decode("utf-8", "replace").splitlines()
        return "\n".join(lines[-n:]) + "\n"
    except OSError:
        return ""


def journal(args, n, problems=False):
    if not has("journalctl"):
        return ""
    return run(["journalctl", "--no-pager", "-o", "short-iso", "-n", str(n), *(["-p", "warning"] if problems else []), *args])


def hypr_log():
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    p = os.path.join(RUN, "hypr", sig, "hyprland.log")
    if sig and os.path.exists(p):
        return p
    logs = sorted(glob.glob(os.path.join(RUN, "hypr", "*", "hyprland.log")), key=os.path.getmtime)
    return logs[-1] if logs else ""


def daimler_log(n, problems=False):
    if not has("qs"):
        return ""
    out = run(["qs", "log", "-c", "daimler", "-t", str(n * (4 if problems else 1))], timeout=10)
    return re.sub(r"\x1b\[[0-9;]*m", "", out)


def memory(n, problems=False):
    """How full memory is, what uses the most, and what the system stopped because it ran out."""
    out = []
    try:
        m = {k: int(v.split()[0]) for k, v in (l.split(":", 1) for l in open("/proc/meminfo"))}
        gb = lambda k: f"{m.get(k, 0) / 1048576:.1f} GB"
        out += [f"Memory {gb('MemTotal')}, {gb('MemAvailable')} left. Swap {gb('SwapTotal')}, {gb('SwapFree')} left.",
                "Waiting for memory (pressure):", *("    " + l.strip() for l in open("/proc/pressure/memory"))]
    except (OSError, ValueError):
        pass
    for f in glob.glob("/sys/class/drm/card*/device/mem_info_vram_total"):
        try:
            out.append(f"Set aside for graphics: {int(open(f).read()) / 1073741824:.1f} GB")
        except (OSError, ValueError):
            pass
    apps = {}
    for p in filter(str.isdigit, os.listdir("/proc")):
        try:
            s = open(f"/proc/{p}/status").read()
            kb = lambda k: int((re.search(k + r":\s+(\d+)", s) or [0, 0])[1])
            name = re.search(r"Name:\s+(.*)", s)[1]
            a = apps.setdefault(name, [0, 0, 0])
            a[0] += kb("RssAnon") + kb("RssShmem"); a[1] += kb("VmSwap"); a[2] += 1
        except (OSError, TypeError):
            pass
    out += ["", "Using the most now (in memory + in swap):"]
    out += [f"    {a[0] / 1024:6.0f} MB + {a[1] / 1024:5.0f} MB  {name}" + (f" ({a[2]} processes)" if a[2] > 1 else "")
            for name, a in sorted(apps.items(), key=lambda x: -x[1][0] - x[1][1])[:20]]
    log = run(["journalctl", "--no-pager", "-q", "-o", "short-iso", "--since=-7d", "-t", "systemd-oomd", "-t", "systemd", "-t", "kernel"], timeout=30) if has("journalctl") else ""
    hits = [l for l in log.splitlines() if re.search(r"systemd-oomd killed|oom-kill|Out of memory|^\S+ \S+ systemd-oomd\[\d+\]: Killed|page allocation failure", l)]
    out += ["", "Stopped because memory ran out, the last 7 days:", *(hits[-n:] or ["    nothing"])]
    return "\n".join(out) + "\n"


def pick(text, problems):
    """Only the lines that look like trouble."""
    if not problems:
        return text
    rx = re.compile(r"\b(warn|warning|error|err|fail|failed|failure|critical|crit|fatal|panic|segfault|"
                    r"denied|timeout|timed out|cannot|can't|unable|oops|traceback|exception)\b", re.I)
    return "\n".join(l for l in text.splitlines() if rx.search(l)) + "\n"


def atlas_log(n):
    """Only Atlas's problems, with anything quoted (what you or Atlas said) left out."""
    text = pick(tail_file(os.path.join(HOME, ".local/state/atlas/atlas.log"), n * 4), True)
    text = re.sub(r'"(?:[^"\\]|\\.){16,}"', '"[text]"', text)
    text = re.sub(r"[\u0080-\uffff]{2,}[^\n]*", "[text]", text)        # words in other alphabets: what was said
    return "\n".join(l[:300] for l in text.splitlines()[-n:]) + "\n"


# id, name, what it's about, icon, how to read it (lines, problems) -> text, is it there
SOURCES = [
    ("daimler", "Daimler", "The desktop itself: bar, dock, island, Settings", "desktop_windows",
     lambda n, p: pick(daimler_log(n, p), p), lambda: has("qs")),
    ("hyprland", "Windows & screens", "Hyprland, which draws the windows", "select_window",
     lambda n, p: pick(tail_file(hypr_log(), n * (4 if p else 1)), p), lambda: bool(hypr_log())),
    ("problems", "Problems since you turned it on", "Errors from the whole system, newest last", "error",
     lambda n, p: journal(["-b", "-p", "err"], n), lambda: has("journalctl")),
    ("lastboot", "Problems last time", "Errors from before the last restart: useful after a freeze or crash", "history",
     lambda n, p: journal(["-b", "-1", "-p", "err"], n), lambda: has("journalctl")),
    ("memory", "Memory", "What uses the most, and what was stopped because it ran out", "memory_alt",
     lambda n, p: memory(n, p), lambda: True),
    ("crashes", "Apps that crashed", "The last 7 days", "heart_broken",
     lambda n, p: run(["coredumpctl", "list", "--since", "-7d", "--no-pager"]) or "No crashes in the last 7 days.\n",
     lambda: has("coredumpctl")),
    ("apps", "Your apps", "What apps and background services print while you use them", "apps",
     lambda n, p: journal(["--user", "-b"], n, p), lambda: has("journalctl")),
    ("kernel", "Hardware & drivers", "The kernel: graphics, USB, disks, sleep", "memory",
     lambda n, p: journal(["-k", "-b"], n, p), lambda: has("journalctl")),
    ("network", "Wi-Fi & network", "NetworkManager and Wi-Fi", "wifi",
     lambda n, p: journal(["-b", "-u", "NetworkManager", "-u", "wpa_supplicant", "-u", "iwd"], n, p), lambda: has("journalctl")),
    ("sound", "Sound", "PipeWire and WirePlumber", "volume_up",
     lambda n, p: journal(["--user", "-b", "-u", "pipewire", "-u", "wireplumber", "-u", "pipewire-pulse"], n, p),
     lambda: has("journalctl")),
    ("bluetooth", "Bluetooth", "", "bluetooth",
     lambda n, p: journal(["-b", "-u", "bluetooth"], n, p), lambda: has("journalctl")),
    ("power", "Sleep & battery", "Going to sleep, waking up, power modes", "battery_charging_full",
     lambda n, p: journal(["-b", "-u", "systemd-logind", "-u", "systemd-suspend", "-u", "systemd-hibernate",
                           "-u", "upower", "-u", "power-profiles-daemon", "-u", "tuned-ppd"], n, p), lambda: has("journalctl")),
    ("login", "Login screen", "SDDM, the screen where you type your password", "login",
     lambda n, p: journal(["-b", "-u", "sddm"], n, p), lambda: has("journalctl")),
    ("packages", "Installs & updates", "Apps installed, updated or removed", "deployed_code_update",
     lambda n, p: pick(tail_file("/var/log/pacman.log", n), p), lambda: os.access("/var/log/pacman.log", os.R_OK)),
    ("atlas", "Atlas", "The voice assistant (not your chats)", "graphic_eq",
     lambda n, p: atlas_log(n),
     lambda: os.path.exists(os.path.join(HOME, ".local/state/atlas/atlas.log"))),
]
BY_ID = {s[0]: s for s in SOURCES}


# ------------------------------------------------------------------ blanking out
def secrets():
    """Values that are never left in, whatever the mode."""
    out = []
    for p in (os.path.join(HOME, ".config/atlas/key"),):
        try:
            v = open(p).read().strip()
            if len(v) >= 8:
                out.append(v)
        except OSError:
            pass
    return out


ALWAYS = [
    (re.compile(r"AIza[0-9A-Za-z_\-]{30,}"), "[key]"),
    (re.compile(r"\b(sk|pk|rk|ghp|gho|ghs|glpat|xox[abp])[-_][0-9A-Za-z_\-]{16,}"), "[key]"),
    (re.compile(r"(?i)\b(bearer)\s+[0-9A-Za-z._\-]{12,}"), r"\1 [key]"),
    (re.compile(r"(?i)\b(api[_-]?key|access[_-]?token|token|secret|passw(or)?d|psk|pass)\b(\s*[=:]\s*)(\"[^\"]*\"|'[^']*'|\S+)"), r"\1\3[hidden]"),
    (re.compile(r"(?i)\b(webcal|https?)://\S*(\.ics|/ical/|/calendar/)\S*"), "[calendar link]"),
    (re.compile(r"(?i)(https?://[^\s/:@]+):[^\s/@]+@"), r"\1:[hidden]@"),
]


def wifi_names():
    names = set()
    if has("nmcli"):
        for line in run(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"], timeout=5).splitlines():
            name, _, typ = line.rpartition(":")
            if "wireless" in typ or "wifi" in typ:
                names.add(name.replace("\\:", ":"))
        for line in run(["nmcli", "-t", "-f", "SSID", "device", "wifi", "list", "--rescan", "no"], timeout=5).splitlines():
            names.add(line.replace("\\:", ":"))
    return {n.strip() for n in names if len(n.strip()) >= 3}


def places():
    """Town names from Daimler's weather cache, and the time zone."""
    out = set()
    for f in glob.glob(os.path.join(HOME, ".cache/daimler/weather*.json")):
        try:
            data = json.load(open(f))
        except (OSError, ValueError):
            continue
        def walk(o):
            if isinstance(o, dict):
                for k, v in o.items():
                    if k in ("areaName", "region", "city", "town", "place", "location") and isinstance(v, (str, list)):
                        for x in (v if isinstance(v, list) else [v]):
                            s = x.get("value") if isinstance(x, dict) else x
                            if isinstance(s, str) and len(s) >= 3:
                                out.add(s)
                    walk(v)
            elif isinstance(o, list):
                for v in o:
                    walk(v)
        walk(data)
    try:
        tz = os.path.realpath("/etc/localtime").split("zoneinfo/", 1)[1]
        out.add(tz)
        out.update(p for p in tz.split("/")[1:] if len(p) >= 3)
    except (OSError, IndexError):
        pass
    return out


COMMON = {"daimler", "quickshell", "hyprland", "atlas", "root", "user", "admin", "linux", "arch", "cachyos", "home",
          "desktop", "laptop", "pc", "computer", "localhost"}


class Blank:
    def __init__(self, private):
        words = [(s, "[key]") for s in secrets()]
        self.rules = list(ALWAYS)
        if private:
            me = getpass.getuser()
            real = (pwd.getpwuid(os.getuid()).pw_gecos or "").split(",")[0].strip()
            host = socket.gethostname()
            words += [(HOME, "~"), (f"/home/{me}", "~")]
            words += [(w, "[wifi]") for w in wifi_names()]
            words += [(w, "[place]") for w in places()]
            for w, tag in ((real, "[name]"), (host, "[computer]"), (me, "[user]")):
                if not w or len(w) < 2:
                    continue
                e = re.escape(w)
                # where a name of the computer or the user shows up: the journal's host column, user@host,
                # "for user x", uid=1000(x), x.local …
                self.rules_ctx = getattr(self, "rules_ctx", []) + [
                    (re.compile(r"^(\d{4}-\d\d-\d\dT[\d:+\-]+ )%s " % e, re.M), r"\1%s " % tag),
                    (re.compile(r"^(\w{3} \d\d \d\d:\d\d:\d\d )%s " % e, re.M), r"\1%s " % tag),
                    (re.compile(r"(?i)\b(user|username|login|for|owner|by|uid=\d+\(|gid=\d+\(|USER=|LOGNAME=|HOSTNAME=|host(?:name)?[=:]?)(\s*['\"<(]?\s*)%s\b" % e), r"\1\2%s" % tag),
                    (re.compile(r"(?i)(host ?name[^\n]{0,40}?['\"<])%s(['\">])" % e), r"\1%s\2" % tag),
                    (re.compile(r"\b%s@" % e), tag + "@"), (re.compile(r"@%s\b" % e), "@" + tag),
                    (re.compile(r"\b%s(\.local|\.lan|\.home)\b" % e, re.I), tag + r"\1"),
                ]
                # a name that is also a word Daimler uses (the desktop is called Daimler) only goes in those places
                if w.lower() not in COMMON:
                    words.append((w, tag))
            self.rules += [
                (re.compile(r"(?i)\b[0-9a-f]{2}([:-])(?:[0-9a-f]{2}\1){4}[0-9a-f]{2}\b"), "[mac]"),
                (re.compile(r"[\w.+-]+@[\w-]+(\.[\w-]+)+"), "[email]"),
                (re.compile(r"\b(?!127\.|0\.0\.0\.0|255\.)(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}\b"), "[ip]"),
                (re.compile(r"(?i)\b(?:[0-9a-f]{1,4}:){4,7}[0-9a-f]{1,4}\b|\b(?:[0-9a-f]{1,4}:){1,6}:[0-9a-f]{1,4}\b"), "[ip]"),
                (re.compile(r"(?i)\b(serial(?: ?number)?|uuid|machine[-_ ]?id)(\s*[=:]\s*)\S+"), r"\1\2[hidden]"),
                (re.compile(r"(?<!\d)7656119\d{10}(?!\d)|\[U:1:\d+\]|\bSTEAM_[0-5]:[01]:\d+"), "[steam account]"),
            ]
        # longest first, so "Sam's Phone" goes before "Sam"; whole words for short ones
        self.words = []
        for w, tag in sorted(set(words), key=lambda x: -len(x[0])):
            pat = "".join(r"['\u2018\u2019`]" if c in "'\u2018\u2019`" else r"\s+" if c.isspace() else re.escape(c) for c in w)
            if re.fullmatch(r"\w+", w):
                pat = r"(?<!\w)" + pat + r"(?!\w)"
            self.words.append((re.compile(pat, re.I if len(w) >= 4 else 0), tag))

    def __call__(self, text):
        for rx, tag in getattr(self, "rules_ctx", []):
            text = rx.sub(tag, text)
        for rx, tag in self.words:
            text = rx.sub(tag, text)
        for rx, tag in self.rules:
            text = rx.sub(tag, text)
        return text


# ------------------------------------------------------------------ the summary
def summary(utc=False):
    def first(cmd):
        return (run(cmd, timeout=5).strip().splitlines() or [""])[0]
    osr = {}
    try:
        for l in open("/etc/os-release"):
            k, _, v = l.strip().partition("=")
            osr[k] = v.strip('"')
    except OSError:
        pass
    try:
        version = open(os.path.join(SHELL, "VERSION")).read().strip()
    except OSError:
        version = "?"
    mem = ""
    try:
        kb = int(re.search(r"MemTotal:\s+(\d+)", open("/proc/meminfo").read()).group(1))
        mem = f"{kb / 1048576:.1f} GB"
    except (OSError, AttributeError):
        pass
    cpu = ""
    try:
        cpu = re.search(r"model name\s*:\s*(.*)", open("/proc/cpuinfo").read()).group(1)
    except (OSError, AttributeError):
        pass
    gpu = "\n".join("    " + l.split(": ", 1)[-1] for l in run(["lspci"], timeout=5).splitlines()
                    if re.search(r"VGA|3D|Display", l)) if has("lspci") else ""
    disk = shutil.disk_usage(HOME)
    lines = [
        "Saved " + (datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC") if utc
                    else datetime.datetime.now().strftime("%Y-%m-%d %H:%M")),
        f"Daimler      {version}",
        f"Hyprland     {first(['hyprctl', 'version']).replace('Hyprland ', '')[:60]}",
        f"Quickshell   {first(['qs', '--version'])}",
        f"System       {osr.get('PRETTY_NAME', '?')} · kernel {os.uname().release}",
        f"Processor    {cpu}",
        f"Memory       {mem}",
        f"Disk         {disk.free / 1e9:.0f} GB free of {disk.total / 1e9:.0f} GB",
        f"Graphics\n{gpu}",
        f"Up for       {first(['uptime', '-p'])}",
        "",
        "Screens",
        *("    " + l.strip() for l in run(["hyprctl", "monitors"], timeout=5).splitlines()
          if re.match(r"\s*(Monitor |\d+x\d+@|scale:|vrr:)", l)),
        "",
        "Battery",
        *("    " + l.strip() for l in run(["upower", "-i", "/org/freedesktop/UPower/devices/DisplayDevice"], timeout=5).splitlines()
          if re.match(r"\s*(state|percentage|energy-full|capacity)", l)),
        "",
        "Hyprland's config problems",
        "    " + (run(["hyprctl", "configerrors"], timeout=5).strip() or "none"),
    ]
    return "\n".join(lines) + "\n"


def downloads():
    d = run(["xdg-user-dir", "DOWNLOAD"], timeout=3).strip() if has("xdg-user-dir") else ""
    d = d if d and d != HOME else os.path.join(HOME, "Downloads")
    os.makedirs(d, exist_ok=True)
    return d


def in_utc(text):
    """times that say how far from UTC they are (pacman's are local) -> UTC, without that"""
    def one(m):
        try:
            t = datetime.datetime.strptime(m[1] + m[2].replace(":", ""), "%Y-%m-%dT%H:%M:%S%z")
            return t.astimezone(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S")
        except ValueError:
            return m[1]
    text = re.sub(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)([+-]\d\d:?\d\d)\b", one, text)
    return re.sub(r"(\d\d:\d\d(?::\d\d)?)[+-]\d\d:?\d\d\b", r"\1", text)


def save(private, folder=""):
    blank = Blank(private)
    stamp = datetime.datetime.now().strftime("%Y-%m-%d-%H%M")
    path = os.path.join(folder or downloads(), f"daimler-logs-{stamp}.zip")
    if private:
        ENV["TZ"] = "UTC"      # run() uses ENV: times without your time zone
    readme = ("Logs from the Daimler desktop, saved from Settings › Logs.\n"
              "Start with summary.txt, then problems.txt and daimler.txt.\n"
              + ("Personal details (names, Wi-Fi names, addresses, places) are blanked out; times are in UTC.\n" if private else "")
              + "Keys, passwords and calendar links are always blanked out.\n")
    with zipfile.ZipFile(path + ".part", "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("README.txt", readme)
        z.writestr("summary.txt", blank(summary(private)))
        for sid, name, sub, icon, read, ok in SOURCES:
            if not ok():
                continue
            text = read(20000 if sid != "daimler" else 8000, False)
            if private:
                text = in_utc(text)
            z.writestr(f"{sid}.txt", blank(f"# {name}: {sub}\n\n" + (text or "(empty)\n")))
        # coredump details for the newest crashes (a few lines each, the stack trace)
        if has("coredumpctl"):
            info = run(["coredumpctl", "info", "--since", "-7d", "--no-pager"], timeout=30)
            if info.strip():
                z.writestr("crash-details.txt", blank(info[-400000:]))
    os.replace(path + ".part", path)
    return {"ok": True, "path": path, "name": os.path.basename(path), "size": os.path.getsize(path), "private": private}


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["list"]:
        print(json.dumps([{"id": s[0], "name": s[1], "sub": s[2], "icon": s[3], "ok": bool(s[5]()),
                          "filter": s[0] not in ("problems", "lastboot", "crashes", "memory")} for s in SOURCES]))
    elif a[:1] == ["show"] and len(a) >= 2 and a[1] in BY_ID:
        s = BY_ID[a[1]]
        text = s[4](400, len(a) > 2 and a[2] == "problems")
        lines = [l for l in text.splitlines() if l.strip()]
        print("\n".join(Blank(False)(l) for l in lines[-400:]) if lines else "Nothing here yet.")
    elif a[:1] == ["copy"] and len(a) >= 2 and a[1] in BY_ID:
        text = BY_ID[a[1]][4](400, len(a) > 2 and a[2] == "problems")
        lines = [l for l in text.splitlines() if l.strip()][-400:]
        r = subprocess.run(["wl-copy"], input=Blank(False)("\n".join(lines) + "\n"), text=True) if has("wl-copy") else None
        print(json.dumps({"ok": bool(r and r.returncode == 0), "lines": len(lines)}))
    elif a[:1] == ["open"] and len(a) == 2 and a[1] in BY_ID:
        s = BY_ID[a[1]]
        os.makedirs(CACHE, exist_ok=True)
        p = os.path.join(CACHE, a[1] + ".txt")
        with open(p, "w") as f:
            f.write(Blank(False)(f"# {s[1]}: {s[2]}\n\n" + (s[4](5000, False) or "(empty)\n")))
        subprocess.Popen(["xdg-open", p], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        print(json.dumps({"ok": True, "path": p}))
    elif a[:1] == ["save"]:
        try:
            print(json.dumps(save(a[1:2] != ["full"], a[2] if len(a) > 2 and os.path.isdir(a[2]) else "")))
        except Exception as e:
            print(json.dumps({"ok": False, "error": str(e)[:200]}))
    else:
        sys.exit(2)
