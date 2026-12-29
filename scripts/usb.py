#!/usr/bin/env python3
"""USB sticks and memory cards: see them, open them, unplug them safely (services/Usb.qml).

    usb.py watch          a line of JSON at the start and at every change:
                          [{dev, name, size, free, mount, parts, locked}]
    usb.py open DEV       make it readable (if it isn't yet): JSON {ok, path} or {error}
    usb.py eject DEV      finish writing, let go of it, power it off: JSON {ok} or {error, apps: [names]}

Through UDisks (udisksctl), like the file managers do: no password for things you plugged in. An
eject never forces anything: if a file is still open, it says which app has it.
"""
import json, os, re, select, subprocess, sys, time

TEST = os.environ.get("DAIMLER_USB_TEST", "")          # a loop device to treat as a stick (tests)


def run(*c, timeout=120):
    try:
        return subprocess.run(c, capture_output=True, text=True, timeout=timeout, env={**os.environ, "LC_ALL": "C.UTF-8"}, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired) as e:
        return subprocess.CompletedProcess(c, 1, "", str(e))


def parts_of(d):
    """The things on a disk that hold files (the disk itself if it isn't split into parts)"""
    out = []
    for p in d.get("children") or [d]:
        for q in [p, *(p.get("children") or [])]:          # an unlocked one shows up inside its lock
            if q.get("fstype") and q["fstype"] not in ("swap", "LVM2_member", "linux_raid_member"):
                out.append(q)
    return out


def mounts(p):
    return [m for m in (p.get("mountpoints") or [p.get("mountpoint")]) if m]


def disks():
    r = run("lsblk", "-J", "-b", "-o", "NAME,PATH,TYPE,TRAN,RM,HOTPLUG,SIZE,LABEL,FSTYPE,MOUNTPOINTS,MODEL,VENDOR", timeout=10)
    try:
        return json.loads(r.stdout)["blockdevices"]
    except (ValueError, KeyError):
        return []


def sticks():
    out = []
    for d in disks():
        card = d["name"].startswith("mmcblk") and d.get("hotplug")
        if not (TEST and d["name"] == TEST) and not (d.get("type") == "disk" and (d.get("tran") == "usb" or card)):
            continue
        if not d.get("size"):                              # a card reader with nothing in it
            continue
        ps = parts_of(d)
        where = [m for p in ps for m in mounts(p)]
        if any(m in ("/", "/home", "/usr", "/var", "/boot", "/boot/efi", "/efi", "[SWAP]") for m in where):
            continue                                       # the system runs from it
        label = next((p["label"] for p in ps if p.get("label")), "")
        model = " ".join(((d.get("vendor") or "") + " " + (d.get("model") or "")).split())
        free = None
        if where:
            try:
                s = os.statvfs(where[0])
                free = s.f_bavail * s.f_frsize
            except OSError:
                pass
        out.append({"dev": d["path"], "name": label or model or ("Memory card" if card else "USB stick"), "size": int(d["size"]), "free": free,
                    "mount": where[0] if where else "", "parts": len(ps), "locked": bool(ps) and all(p["fstype"] == "crypto_LUKS" for p in ps)})
    return out


def watch():
    ev = subprocess.Popen(["setpriv", "--pdeathsig", "KILL", "udevadm", "monitor", "--udev", "--subsystem-match=block"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    mi = open("/proc/self/mountinfo")
    po = select.poll()
    po.register(ev.stdout, select.POLLIN | select.POLLHUP)
    po.register(mi, select.POLLPRI)
    last = None
    while True:
        now = json.dumps(sticks(), ensure_ascii=False)
        # what's free changes all the time: only a stick coming, going, mounted or not is news
        key = re.sub(r'"free": \w+', "", now)
        if key != last:
            last = key
            print(now, flush=True)
        for fd, what in po.poll():
            if what & select.POLLHUP:
                return
            if fd == ev.stdout.fileno():
                time.sleep(0.4)                            # one stick makes a burst of these
                os.read(fd, 65536)


def find(dev):
    return next((s for s in sticks() if s["dev"] == dev), None)


def tree(dev):
    return next((d for d in disks() if d["path"] == dev), {})


def open_it(dev):
    s = find(dev)
    if not s:
        return {"error": "It's no longer there"}
    if s["mount"]:
        return {"ok": True, "path": s["mount"]}
    if s["locked"]:
        return {"error": "It's encrypted: unlock it in your file manager"}
    why = "Nothing readable on it"
    for p in parts_of(tree(dev)):
        if p["fstype"] == "crypto_LUKS":
            continue
        r = run("udisksctl", "mount", "--no-user-interaction", "-b", p["path"])
        if r.returncode == 0:
            m = [m for q in parts_of(tree(dev)) if q["path"] == p["path"] for m in mounts(q)]
            if m:
                return {"ok": True, "path": m[0]}
        why = "It couldn't be opened"
    return {"error": why}


def users(points):
    """The apps that still have something open there"""
    found = {}
    inside = lambda p: any(p == m or p.startswith(m.rstrip("/") + "/") for m in points)
    for pid in filter(str.isdigit, os.listdir("/proc")):
        try:
            links = [f"/proc/{pid}/cwd", f"/proc/{pid}/exe"] + [f"/proc/{pid}/fd/{f}" for f in os.listdir(f"/proc/{pid}/fd")]
        except OSError:
            continue
        for l in links:
            try:
                if inside(os.readlink(l)):
                    found.setdefault(open(f"/proc/{pid}/comm").read().strip(), pid)
                    break
            except OSError:
                pass
    return sorted(found)


def eject(dev):
    s = find(dev)
    if not s:
        return {"error": "It's no longer there"}
    d = tree(dev)
    ps = parts_of(d)
    points = [m for p in ps for m in mounts(p)]
    for p in ps:
        for _ in mounts(p):
            r = run("udisksctl", "unmount", "--no-user-interaction", "-b", p["path"], timeout=900)   # waits until everything is written
            if r.returncode:
                if "busy" in r.stderr.lower():
                    return {"error": "busy", "apps": users(points)}
                return {"error": "It couldn't be ejected"}
    for p in d.get("children") or [d]:
        if p.get("fstype") == "crypto_LUKS" and p.get("children"):
            run("udisksctl", "lock", "--no-user-interaction", "-b", p["path"])
    if not dev.startswith("/dev/loop"):
        run("udisksctl", "power-off", "--no-user-interaction", "-b", dev)    # (some card readers can't; it's safe all the same)
    return {"ok": True}


if __name__ == "__main__":
    a = sys.argv[1:]
    if a == ["watch"]:
        try:
            watch()
        except (KeyboardInterrupt, BrokenPipeError):
            pass
    elif len(a) == 2 and a[0] in ("open", "eject") and re.fullmatch(r"/dev/[\w-]+", a[1]):
        print(json.dumps((open_it if a[0] == "open" else eject)(a[1]), ensure_ascii=False))
    else:
        print(__doc__.strip())
        sys.exit(2)
