#!/usr/bin/env python3
"""File copies and moves for the island, from Dolphin and other KDE apps.

KDE apps report their file jobs (copy, move, extract, trash...) to whoever owns the D-Bus name
org.kde.JobViewServer. Daimler takes that name while it runs and prints each job the way
activities.py does, one JSON object per line:
  {"op": "set",  "id", "kind": "copy", "title", "sub", "progress" (0..1, or -1), "icon"}
  {"op": "done", "id", "kind": "copy", "title", "sub", "icon"}
  {"op": "drop", "id"}
Jobs that end within 1.5 s are never shown. If something else (Plasma) already has the name,
this does nothing. (KIO first asks org.kde.kuiserver, so that name is taken too.) Cancel: `jobs.py` reads "cancel <id>" lines on stdin.
"""
import json
import os
import sys
import time
from urllib.parse import unquote, urlparse

import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

XML = """<node>
 <interface name="org.kde.kuiserver">
  <method name="requiresJobTracker">
   <arg type="b" direction="out"/>
  </method>
 </interface>
 <interface name="org.kde.JobViewServerV2">
  <method name="requestView">
   <arg name="desktopEntry" type="s" direction="in"/>
   <arg name="capabilities" type="i" direction="in"/>
   <arg name="hints" type="a{sv}" direction="in"/>
   <arg name="jobView" type="o" direction="out"/>
  </method>
 </interface>
 <interface name="org.kde.JobViewV3">
  <method name="terminate">
   <arg name="errorCode" type="u" direction="in"/>
   <arg name="errorMessage" type="s" direction="in"/>
   <arg name="hints" type="a{sv}" direction="in"/>
  </method>
  <method name="update">
   <arg name="data" type="a{sv}" direction="in"/>
  </method>
  <signal name="suspendRequested"/>
  <signal name="resumeRequested"/>
  <signal name="cancelRequested"/>
 </interface>
</node>"""
NODE = Gio.DBusNodeInfo.new_for_xml(XML)
SHOW_AFTER = float(os.environ.get("DAIMLER_JOBS_SHOW_AFTER", "1.5"))   # (tests use 0)
ICONS = (("trash", "delete"), ("delet", "delete"), ("mov", "drive_file_move"), ("extract", "unarchive"),
         ("compress", "folder_zip"), ("download", "downloading"), ("upload", "upload"), ("cop", "file_copy"))

bus = None
jobs = {}      # path -> {"id", "t", "data", "shown", "reg"}
count = 0


def out(**kw):
    print(json.dumps(kw, ensure_ascii=False), flush=True)


def size(n):
    n = float(n)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024 or unit == "TB":
            return f"{n:.0f} {unit}" if unit in ("B", "KB") else f"{n:.1f} {unit}"
        n /= 1024


def name_of(v):
    if not v:
        return ""
    p = unquote(urlparse(v).path) if "://" in v else v
    return os.path.basename(p.rstrip("/")) or p


def describe(j, finished=False):
    d = j["data"]
    verb = str(d.get("title") or "Working on files")     # "Copying", "Moving", "Moving to Trash"...
    # the first source / destination (later updates name the file being copied right now)
    j.setdefault("src", str(d.get("descriptionValue1") or "")) or j.update(src=str(d.get("descriptionValue1") or ""))
    j.setdefault("dst", str(d.get("descriptionValue2") or d.get("destUrl") or "")) or j.update(dst=str(d.get("descriptionValue2") or d.get("destUrl") or ""))
    src, dst = name_of(j["src"]), name_of(j["dst"])
    if dst and dst == src:                                 # copied into a folder: name the folder
        dst = name_of(os.path.dirname((unquote(urlparse(j["dst"]).path) if "://" in j["dst"] else j["dst"]).rstrip("/")))
    files = int(d.get("totalFiles") or 0)
    what = f"{files} files" if files > 1 else (src or "")
    icon = next((i for k, i in ICONS if k in verb.lower()), "file_copy")
    if finished:
        past = {"Copying": "Copied", "Moving": "Moved", "Moving to Trash": "Moved to the Trash", "Deleting": "Deleted"}.get(verb, "Done:")
        return f"{past} {what}".strip(), (f"to {dst}" if dst and "Trash" not in verb else ""), icon
    total, done = int(d.get("totalBytes") or 0), int(d.get("processedBytes") or 0)
    bits = []
    if dst and "Trash" not in verb:
        bits.append("to " + dst)
    if total:
        bits.append(f"{size(done)} of {size(total)}")
    if d.get("speed"):
        bits.append(size(d["speed"]) + "/s")
    if d.get("suspended"):
        bits.append("paused")
    return f"{verb} {what}".strip(), " · ".join(bits), icon


def progress(j):
    d = j["data"]
    if "percent" in d:
        return max(0.0, min(1.0, int(d["percent"]) / 100))
    total = int(d.get("totalBytes") or 0)
    return min(1.0, int(d.get("processedBytes") or 0) / total) if total else -1


def show(j):
    if time.monotonic() - j["t"] < SHOW_AFTER:
        return
    j["shown"] = True
    title, sub, icon = describe(j)
    out(op="set", id=j["id"], kind="copy", title=title, sub=sub, progress=progress(j), icon=icon)


def on_call(conn, sender, path, iface, method, params, inv):
    global count
    if iface == "org.kde.kuiserver":         # "do you want a progress window as well?" no: the island shows it
        inv.return_value(GLib.Variant("(b)", (False,)))
        return
    if iface == "org.kde.JobViewServerV2" and method == "requestView":
        count += 1
        p = f"/org/kde/daimler/job/{count}"
        reg = conn.register_object(p, NODE.lookup_interface("org.kde.JobViewV3"), on_call, None, None)
        jobs[p] = {"id": f"kjob{count}", "t": time.monotonic(), "data": dict(params.unpack()[2] or {}), "shown": False, "reg": reg}
        GLib.timeout_add(int(SHOW_AFTER * 1000) + 50, lambda: (p in jobs and show(jobs[p])) and False)
        inv.return_value(GLib.Variant("(o)", (p,)))
        return
    j = jobs.get(path)
    if j is None:
        inv.return_value(None)
        return
    if method == "update":
        j["data"].update(params.unpack()[0] or {})
        show(j)
    elif method == "terminate":
        code = params.unpack()[0]
        if j["shown"]:
            if code == 0:
                title, sub, icon = describe(j, True)
                out(op="done", id=j["id"], kind="copy", title=title, sub=sub, icon=icon)
            else:
                out(op="drop", id=j["id"])
        conn.unregister_object(j["reg"])
        jobs.pop(path, None)
    inv.return_value(None)


def on_stdin(src, cond):
    line = sys.stdin.readline()
    if not line:
        loop.quit()
        return False
    parts = line.split()
    if len(parts) == 2 and parts[0] == "cancel":
        for p, j in jobs.items():
            if j["id"] == parts[1]:
                bus.emit_signal(None, p, "org.kde.JobViewV3", "cancelRequested", None)
    return True


def on_bus(conn, name):
    global bus
    bus = conn
    for iface in ("org.kde.JobViewServerV2", "org.kde.kuiserver"):
        conn.register_object("/JobViewServer", NODE.lookup_interface(iface), on_call, None, None)


loop = GLib.MainLoop()
# KIO asks org.kde.kuiserver whether the V2 interface is there, then sends the jobs to org.kde.JobViewServer
Gio.bus_own_name(Gio.BusType.SESSION, "org.kde.JobViewServer", Gio.BusNameOwnerFlags.DO_NOT_QUEUE,
                 on_bus, None, lambda *_: loop.quit())
Gio.bus_own_name(Gio.BusType.SESSION, "org.kde.kuiserver", Gio.BusNameOwnerFlags.DO_NOT_QUEUE, None, None, None)
GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_IN | GLib.IO_HUP, on_stdin)
loop.run()
