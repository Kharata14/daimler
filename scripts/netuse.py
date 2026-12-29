#!/usr/bin/env python3
"""Which app is using the internet (Settings › Internet use, and the note while you're on your phone's).

    netuse.py watch [SECONDS]    a JSON line every SECONDS (2): {dev, down, up, used, apps: [{name, cls, down, up, used}], other}
                                 speeds in bytes a second, "used" in bytes since it started

What each app moved comes from the kernel's own counters for its connections (ss), the total from the
network card. What can't be told apart without administrator rights is "other": system updates, and
video in browsers, which often travels in a way (QUIC) that has no counters. Only names and sizes:
which sites is neither looked at nor kept.
"""
import json, os, re, subprocess, sys, time

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import memwatch   # noqa: E402


def route():
    """the network card the internet goes through"""
    best = None
    try:
        with open("/proc/net/route") as f:
            for l in list(f)[1:]:
                p = l.split()
                if p[1] == "00000000" and p[7] == "00000000" and (best is None or int(p[6]) < best[1]):
                    best = (p[0], int(p[6]))
    except (OSError, IndexError, ValueError):
        pass
    return best[0] if best else ""


def card(dev):
    try:
        r = [int(open(f"/sys/class/net/{dev}/statistics/{k}_bytes").read()) for k in ("rx", "tx")]
        return r[0], r[1]
    except (OSError, ValueError):
        return None


def addresses(dev):
    try:
        j = json.loads(subprocess.run(["ip", "-j", "addr", "show", "dev", dev], capture_output=True, text=True, timeout=3).stdout)
        return {a["local"] for d in j for a in d.get("addr_info", [])}
    except (OSError, ValueError, subprocess.SubprocessError):
        return set()


def host(a):
    return a.rsplit(":", 1)[0].strip("[]").split("%")[0].removeprefix("::ffff:")


def sockets(text, mine):
    """{(from, to): (pid, received, sent)} of the connections through this card"""
    out, head = {}, None
    for l in text.splitlines():
        if l[:1] not in " \t":
            p = l.split()
            head = None
            if len(p) >= 4:
                a, b = p[2], p[3]
                m = re.search(r"pid=(\d+)", l)
                if host(a) in mine:
                    head = (a, b, int(m[1]) if m else 0)
        elif head:
            r, s = re.search(r"\bbytes_received:(\d+)", l), re.search(r"\bbytes_sent:(\d+)", l)
            out[head[:2]] = (head[2], int(r[1]) if r else 0, int(s[1]) if s else 0)
    return out


def owner(pid, ps, wins):
    """(name, window class or "") of the app a program belongs to"""
    chain, q = [], pid
    while q in ps and q > 1 and len(chain) < 40:
        chain.append(q); q = ps[q]["up"]
    if not chain:
        return None
    top = next((c for c in chain if c in wins), None)
    if top is not None and not memwatch.TERMS.search(wins[top][0].get("class") or ""):
        w = wins[top][0]
        return ps[top]["comm"], w.get("initialClass") or w.get("class") or ""
    if top is not None:
        below = [c for c in chain[:chain.index(top)] if ps[c]["comm"] not in memwatch.SHELLS]
        return (ps[below[-1]]["comm"], "") if below else (ps[pid]["comm"], "")
    if any(ps[c]["comm"] in ("qs", "quickshell") for c in chain):
        return "Daimler", ""
    own = [c for c in chain if ps[c]["comm"] not in memwatch.KEEP and ps[c]["comm"] not in memwatch.SHELLS]
    return (ps[own[-1]]["comm"], "") if own else (ps[pid]["comm"], "")


class Meter:
    def __init__(self):
        self.reset("")

    def reset(self, dev):
        self.dev, self.card, self.socks, self.used, self.total, self.at, self.names = dev, None, None, {}, 0, 0, {}

    def step(self, now, dev, counters, socks, name):
        if dev != self.dev or (self.card and counters and counters[0] < self.card[0]):
            self.reset(dev)
        if not dev or counters is None:
            return {"dev": "", "down": 0, "up": 0, "used": 0, "apps": [], "other": {"down": 0, "up": 0, "used": 0}}
        first, dt = self.card is None, max(0.2, now - self.at)
        apps = {}
        if not first:
            for k, (pid, r, s) in socks.items():
                o = self.socks.get(k, (pid, 0, 0))
                if r < o[1] or s < o[2]:                  # the same address pair used again: a new connection
                    o = (pid, 0, 0)
                r, s = r - o[1], s - o[2]
                who = name(pid) if pid and (r or s) else None
                if who:
                    a = apps.setdefault(who, [0, 0]); a[0] += r; a[1] += s
        down, up = (0, 0) if first else (max(0, counters[0] - self.card[0]), max(0, counters[1] - self.card[1]))
        for who, (r, s) in apps.items():
            self.used[who] = self.used.get(who, 0) + r + s
        self.total += down + up
        self.card, self.socks, self.at = counters, socks, now
        kd, ku = sum(a[0] for a in apps.values()), sum(a[1] for a in apps.values())
        rows = [{"name": n, "cls": c, "down": round(apps.get((n, c), [0, 0])[0] / dt), "up": round(apps.get((n, c), [0, 0])[1] / dt), "used": u} for (n, c), u in self.used.items()]
        rows.sort(key=lambda a: (-(a["down"] + a["up"]), -a["used"]))
        return {"dev": dev, "down": round(down / dt), "up": round(up / dt), "used": self.total, "apps": rows[:12],
                "other": {"down": round(max(0, down - kd) / dt), "up": round(max(0, up - ku) / dt), "used": max(0, self.total - sum(self.used.values()))}}


def watch(every):
    m, mine, looked, names = Meter(), set(), 0.0, {}
    while True:
        now, dev = time.monotonic(), route()
        if dev != m.dev or now - looked > 60:
            mine, looked, names = addresses(dev) if dev else set(), now, {}
        try:
            t = subprocess.run(["ss", "-tinpH", "state", "established"], capture_output=True, text=True, timeout=5).stdout if dev else ""
        except (OSError, subprocess.SubprocessError):
            t = ""
        world = []

        def name(pid):
            if pid not in names:
                if not world:
                    world.extend((memwatch.procs(), memwatch.windows()))
                names[pid] = owner(pid, *world)
            return names[pid]
        print(json.dumps(m.step(time.monotonic(), dev, card(dev) if dev else None, sockets(t, mine), name)), flush=True)
        time.sleep(every)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] != ["watch"]:
        sys.exit(__doc__)
    watch(max(1.0, min(60.0, float(a[1]))) if len(a) > 1 else 2.0)
