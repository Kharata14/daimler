#!/usr/bin/env python3
"""Live link to your phone (KDE Connect over D-Bus), for the island. No polling: it listens.
Prints JSON lines:
  {"t": "status", "name", "id", "reachable", "battery", "charging", "net", "signal"}
  {"t": "note", "id", "app", "title", "text", "icon", "reply", "dismissable", "old"}   a phone notification (old: already there at start)
  {"t": "gone", "id"}                                                                   removed on the phone
  {"t": "shot", "path", "name", "time"}       with --shots: a new screenshot on the phone, already copied to ~/Pictures/Phone
"""
import json
import os
import shutil
import sys
import threading
import time

from gi.repository import Gio, GLib

BUS = Gio.bus_get_sync(Gio.BusType.SESSION)
SVC = "org.kde.kdeconnect"
ROOT = "/modules/kdeconnect/devices/"
dev = None
state = {}


def out(d):
    print(json.dumps(d, ensure_ascii=False), flush=True)


def call(path, iface, method, args=None, sig=None):
    try:
        r = BUS.call_sync(SVC, path, iface, method, args, sig, Gio.DBusCallFlags.NONE, 4000, None)
        return r.unpack() if r else None
    except GLib.Error:
        return None


def prop(path, iface, name, default=None):
    r = call(path, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (iface, name)))
    return r[0] if r else default


def find_device():
    r = call(ROOT[:-1], "org.kde.kdeconnect.daemon", "devices", GLib.Variant("(bb)", (False, True)))
    if r is None:  # older daemon path
        r = call("/modules/kdeconnect", "org.kde.kdeconnect.daemon", "devices", GLib.Variant("(bb)", (False, True)))
    return r[0][0] if r and r[0] else None


def status():
    if not dev:
        return
    p = ROOT + dev
    s = {"t": "status", "id": dev, "name": prop(p, "org.kde.kdeconnect.device", "name", "Phone"),
         "reachable": bool(prop(p, "org.kde.kdeconnect.device", "isReachable", False)),
         "battery": -1, "charging": False, "net": "", "signal": -1}
    if s["reachable"]:
        s["battery"] = prop(p + "/battery", "org.kde.kdeconnect.device.battery", "charge", -1)
        s["charging"] = bool(prop(p + "/battery", "org.kde.kdeconnect.device.battery", "isCharging", False))
        s["net"] = prop(p + "/connectivity_report", "org.kde.kdeconnect.device.connectivity_report", "cellularNetworkType", "")
        s["signal"] = prop(p + "/connectivity_report", "org.kde.kdeconnect.device.connectivity_report", "cellularNetworkStrength", -1)
    if s != state.get("s"):
        state["s"] = s
        out(s)


def note(nid, old=False):
    p = f"{ROOT}{dev}/notifications/{nid}"
    r = call(p, "org.freedesktop.DBus.Properties", "GetAll", GLib.Variant("(s)", ("org.kde.kdeconnect.device.notifications.notification",)))
    if not r:
        return
    a = r[0]
    out({"t": "note", "id": nid, "app": a.get("appName", ""), "title": a.get("title", ""), "text": a.get("text", ""),
         "icon": a.get("iconPath", "") if a.get("hasIcon") else "", "reply": a.get("replyId", ""),
         "dismissable": a.get("dismissable", True), "old": old})


def on_signal(_c, _s, path, iface, sig, params, _u):
    global dev
    if dev is None:
        dev = find_device()
        if dev:
            start_notes()
    if not dev or dev not in path:
        return
    if iface.endswith(".notifications") and sig in ("notificationPosted", "notificationUpdated"):
        note(params.unpack()[0])
    elif iface.endswith(".notifications") and sig == "notificationRemoved":
        out({"t": "gone", "id": params.unpack()[0]})
    else:
        status()


def start_notes():
    status()
    r = call(f"{ROOT}{dev}/notifications", "org.kde.kdeconnect.device.notifications", "activeNotifications")
    for nid in (r[0] if r else []):
        note(nid, old=True)


LOCKED = os.path.join((os.environ.get("XDG_RUNTIME_DIR") or "/run/user/%d" % os.getuid()), "daimler-locked")


def shot_loop():
    """New phone screenshots: one cheap folder check every 12 s while the phone is near (the folder's
    date only changes when something is added), then copy the new picture."""
    seen = {}
    first = True
    retry_at, fails = 0.0, 0   # the phone won't share its files: back off instead of trying (and KDE Connect
                               # announcing "Failed to mount filesystem") every few seconds
    while True:
        time.sleep(4 if first else 12)
        s = state.get("s") or {}
        if not dev or not s.get("reachable"):
            first = True
            continue
        if os.path.exists(LOCKED):   # nobody at the laptop: leave the phone alone (checks resume on unlock)
            continue
        if time.time() < retry_at:
            continue
        sftp = f"{ROOT}{dev}/sftp"
        try:
            c = Gio.bus_get_sync(Gio.BusType.SESSION)
            def sf(method, timeout=4000):
                return c.call_sync(SVC, sftp, "org.kde.kdeconnect.device.sftp", method, None, None,
                                   Gio.DBusCallFlags.NONE, timeout, None).unpack()[0]
            if not sf("isMounted") and not sf("mountAndWait", 15000):
                raise RuntimeError("not mounted")
            mp = sf("mountPoint")
        except (GLib.Error, RuntimeError):
            fails += 1
            retry_at = time.time() + min(7200, 600 * 2 ** (fails - 1))   # 10 min, 20, 40, 80, then every 2 h
            continue
        fails, retry_at = 0, 0.0
        for sub in ("DCIM/Screenshots", "Pictures/Screenshots"):
            d = os.path.join(mp, "storage/emulated/0", sub)
            try:
                mt = os.stat(d).st_mtime
            except OSError:
                continue
            if seen.get(d) == mt:
                continue
            try:
                newest = max((e for e in os.scandir(d) if e.is_file() and e.name.lower().endswith((".jpg", ".jpeg", ".png", ".webp"))),
                             key=lambda e: e.stat().st_mtime, default=None)
            except OSError:
                continue
            old = seen.get(d)
            seen[d] = mt
            if first or old is None or newest is None or newest.stat().st_mtime <= old - 1:
                continue
            dest = os.path.join(os.path.expanduser("~/Pictures"), "Phone")
            os.makedirs(dest, exist_ok=True)
            dst = os.path.join(dest, newest.name)
            try:
                time.sleep(1.5)   # let the phone finish writing it
                if not os.path.exists(dst):
                    shutil.copy2(newest.path, dst)
                out({"t": "shot", "path": dst, "name": newest.name, "time": int(newest.stat().st_mtime * 1000)})
            except OSError:
                pass
        first = False


BUS.signal_subscribe(SVC, None, None, None, None, Gio.DBusSignalFlags.NONE, on_signal, None)
dev = find_device()
if dev:
    start_notes()
else:
    out({"t": "status"})
GLib.timeout_add_seconds(300, lambda: (status(), True)[1])   # battery changes are pushed; this is just a safety net
if "--shots" in sys.argv:
    threading.Thread(target=shot_loop, daemon=True).start()
# stop with Daimler
GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_HUP | GLib.IO_ERR, lambda *a: GLib.MainLoop.quit(loop) or False)
loop = GLib.MainLoop()
try:
    loop.run()
except KeyboardInterrupt:
    pass
