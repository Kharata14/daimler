#!/usr/bin/env python3
"""Says when memory is nearly used up, before the computer gets stuck, and which app has the most.

    memwatch.py watch            a JSON line when it's nearly full, {"ok": true} when it's over, and
                                 {"killed": …} when the system stopped an app because memory ran out
    memwatch.py now              the same look, once (for Settings and tests)
    memwatch.py stop PID START   ask a program without a window to finish (never forced)

It reads /proc/meminfo every 10 s, every 2 s once it gets tight: a few microseconds. Only when it's
really tight does it look at the programs themselves, and only when a lot of memory came back right
after that does it ask the system's log whether something was stopped (systemd-oomd or the kernel).
While a game runs, neither the game nor what started it (Steam) is offered: the next biggest app is.
"""
import glob, json, os, re, signal, subprocess, sys, time

TERMS = re.compile(r"foot|kitty|alacritty|wezterm|konsole|terminal|kgx|ghostty|xterm|tilix|terminator|yakuake", re.I)
SHELLS = {"bash", "zsh", "fish", "sh", "dash", "nu", "tmux: server", "tmux", "zellij", "screen", "login", "su", "sudo"}
# the same games as Game mode (services/GameMode.qml)
GAMES = re.compile(r"steam_app_\d+|minecraft|gamescope|\.exe\b|cs2|dota2|hl2_linux|factorio|terraria|stardew|lutris|heroic|retroarch|osu", re.I)
NOT_GAMES = re.compile(r"^steam\b|steamwebhelper|minecraft-launcher", re.I)
# never offered: the desktop would go with it
KEEP = {"Hyprland", "hyprland", ".Hyprland-wrapp", "qs", "quickshell", "systemd", "Xwayland", "pipewire", "wireplumber", "pipewire-pulse", "dbus-broker", "dbus-daemon",
        "xdg-desktop-por", "polkit", "gnome-keyring-d", "hypridle", "hyprlock", "(sd-pam)", "uwsm", "start-hyprland"}


def meminfo(path="/proc/meminfo"):
    with open(path) as f:
        m = {k: int(v.split()[0]) for k, v in (l.split(":", 1) for l in f)}
    return m["MemTotal"], m.get("MemAvailable", m["MemFree"]), m.get("SwapTotal", 0), m.get("SwapFree", 0)


def stall():
    """how much of the last 10 s programs waited for memory, in %"""
    try:
        with open("/proc/pressure/memory") as f:
            return float(re.search(r"some avg10=([\d.]+)", f.read())[1])
    except (OSError, TypeError):
        return 0.0


def tight(m, waiting):
    total, avail, stotal, sfree = m
    a = avail / total
    swap = sfree / stotal if stotal else 0
    # little left and nothing to move aside, or already waiting for it
    # (with swap kept in memory there can look to be some left while everything already waits for it)
    return a < 0.04 or (a < 0.10 and swap < 0.15) or (a < 0.15 and waiting > 15) or (a < 0.30 and waiting > 40)


def procs():
    out, page = {}, os.sysconf("SC_PAGE_SIZE")
    for p in filter(str.isdigit, os.listdir("/proc")):
        try:
            with open(f"/proc/{p}/stat") as f:
                s = f.read()
            comm, rest = s[s.index("(") + 1:s.rindex(")")], s[s.rindex(")") + 2:].split()
            with open(f"/proc/{p}/statm") as f:
                sm = f.read().split()
            swap = 0
            with open(f"/proc/{p}/status") as f:
                for l in f:
                    if l.startswith("VmSwap:"):
                        swap = int(l.split()[1]) * 1024
                    elif l.startswith("Uid:"):
                        uid = int(l.split()[1])
            out[int(p)] = {"comm": comm, "up": int(rest[1]), "start": rest[19], "uid": uid, "mem": max(0, int(sm[1]) - int(sm[2])) * page + swap}
        except (OSError, ValueError, IndexError):
            pass
    return out


def windows():
    try:
        l = json.loads(subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True, timeout=3).stdout)
    except (OSError, ValueError, subprocess.SubprocessError):
        return {}
    out = {}
    for w in l:
        out.setdefault(w["pid"], []).append(w)
    return out


def game_in(wins):
    """the program of a running game's window, fullscreen ones first"""
    def is_game(w):
        k = f"{w.get('class') or ''} {w.get('initialClass') or ''}"
        return bool(GAMES.search(k)) and not NOT_GAMES.search(k)
    l = [(bool(w.get("fullscreen")), pid) for pid, ws in wins.items() for w in ws if is_game(w)]
    return max(l)[1] if l else None


def biggest(ps, wins, me, game=None):
    """memory added up per app: a window's program with everything it started, or the command in a terminal"""
    groups, spare, q = {}, set(), game
    while q in ps and q > 1 and q not in spare:               # the game and what started it
        spare.add(q); q = ps[q]["up"]
    for pid, p in ps.items():
        chain, q = [], pid
        while q in ps and q > 1 and len(chain) < 40:
            chain.append(q); q = ps[q]["up"]
        top = next((c for c in chain if c in wins), None)
        if top is not None and TERMS.search(wins[top][0].get("class") or ""):
            below = chain[:chain.index(top)]                  # from the program up to just under the terminal
            below = [c for c in below if ps[c]["comm"] not in SHELLS]
            if not below:
                continue
            key, win = below[-1], False
        elif top is not None:
            key, win = top, True
        else:
            own = [c for c in chain if ps[c]["comm"] not in KEEP and ps[c]["comm"] not in SHELLS]
            if ps[pid]["comm"] in KEEP or not own or any(ps[c]["comm"] in ("qs", "quickshell") for c in chain):   # (Daimler's own helpers)
                continue
            key, win = own[-1], False
        if ps[key]["uid"] != me or key in spare:
            continue
        g = groups.setdefault(key, {"pid": key, "start": ps[key]["start"], "name": ps[key]["comm"], "window": win, "mem": 0})
        g["mem"] += p["mem"]
    best = max(groups.values(), key=lambda g: g["mem"], default=None)
    if best and best["window"]:
        w = wins[best["pid"]]
        best["cls"] = w[0].get("initialClass") or w[0].get("class") or best["name"]
        best["windows"] = [x["address"] for x in w]
    return best


def look():
    m, wins = meminfo(), windows()
    game = game_in(wins)
    b = biggest(procs(), wins, os.getuid(), game)
    r = {"left": m[1] * 1024, "total": m[0] * 1024, "app": b if b and b["mem"] > (0.05 if game else 0.1) * m[0] * 1024 else None}
    if game:
        r["game"] = wins[game][0].get("title") or wins[game][0].get("class") or "The game"
    return r


def steam_name(appid):
    """what Steam calls a game, from its library"""
    home = os.path.expanduser("~")
    for root in (home + "/.local/share/Steam", home + "/.steam/steam", home + "/.var/app/com.valvesoftware.Steam/.local/share/Steam"):
        libs = {root}
        try:
            with open(root + "/steamapps/libraryfolders.vdf", errors="replace") as f:
                libs.update(re.findall(r'"path"\s+"([^"]+)"', f.read()))
        except OSError:
            continue
        for lib in libs:
            try:
                with open(f"{lib}/steamapps/appmanifest_{appid}.acf", errors="replace") as f:
                    return re.search(r'"name"\s+"([^"]+)"', f.read())[1]
            except (OSError, TypeError):
                pass
    return ""


def parse_kill(line):
    """one line of the log -> {app, name, game}, or None"""
    m = re.search(r"(\S+\.(?:scope|service)): systemd-oomd killed", line)
    if m:
        unit = re.sub(r"\\x([0-9a-f]{2})", lambda x: chr(int(x[1], 16)), m[1])
        g = re.match(r"app-steam-app(\d+)", unit)
        if g:
            return {"app": "steam", "name": steam_name(g[1]) or "The game", "game": True}
        name = re.sub(r"\.(scope|service)$", "", unit)
        name = re.sub(r"^app-(?:flatpak-|(?:gnome|hyprland|Hyprland|uwsm)-)?", "", name)
        name = re.sub(r"[-@][0-9a-f]+$", "", name)
        return {"app": name, "name": name.split(".")[-1], "game": False}
    m = re.search(r"Out of memory: Killed process \d+ \((.+?)\)", line)
    if m:
        return {"app": m[1], "name": m[1], "game": bool(GAMES.search(m[1]) and not NOT_GAMES.search(m[1]))}
    return None


def killed(since):
    """what the system stopped for memory after this moment (newest last)"""
    try:
        out = subprocess.run(["journalctl", "--no-pager", "-q", "-o", "short-unix", f"--since=@{int(since)}", "-t", "systemd", "-t", "kernel"],
                             capture_output=True, text=True, errors="replace", timeout=8).stdout
    except (OSError, subprocess.SubprocessError):
        return []
    found = []
    for l in out.splitlines():
        k = parse_kill(l)
        if k and float(l.split(None, 1)[0]) >= since:
            found.append(k)
    return found


def watch():
    said, low, when = 0.0, None, 0.0                          # low: the least that was left while it was tight, and when
    while True:
        m, w = meminfo(), stall()
        a, now = m[1] / m[0], time.time()
        if a < 0.30 and (a < 0.15 or w > 15):
            low, when = min(a, low if low is not None else 1), now
        elif low is not None and a > low + 0.05:              # a lot came back at once: closed, or stopped?
            time.sleep(1.5)
            for k in killed(when - 5)[-1:]:
                print(json.dumps({"killed": k}), flush=True)
            low = None
        elif low is not None and now - when > 60:
            low = None
        if tight(m, w):
            if time.time() - said > 180:
                said = time.time()
                print(json.dumps(look()), flush=True)
        elif said and m[1] / m[0] > 0.2:
            said = 0.0
            print('{"ok": true}', flush=True)
        time.sleep(2 if a < 0.30 or low is not None else 10)


def stop(pid, start):
    p = procs().get(pid)
    if not p or p["start"] != start or p["uid"] != os.getuid() or p["comm"] in KEEP:
        return {"error": "It's already gone"}             # (the number may belong to another program by now)
    os.kill(pid, signal.SIGTERM)
    return {"ok": True}


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["watch"]:
        watch()
    elif a[:1] == ["now"]:
        print(json.dumps(look()))
    elif a[:1] == ["stop"] and len(a) == 3 and a[1].isdigit():
        print(json.dumps(stop(int(a[1]), a[2])))
    else:
        sys.exit(__doc__)
