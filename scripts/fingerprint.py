#!/usr/bin/env python3
"""Fingerprint login: unlock the screen and approve password prompts with a finger.

    fingerprint.py status         JSON {reader, installed, fingers, prompts}
    fingerprint.py install        install fprintd (the fingerprint service); asks for your password
    fingerprint.py enroll         add your right index finger: prints JSON lines
                                  {"stage": "touch"|"again"|"retry"|"done"|"error", "text": ...}
    fingerprint.py remove         forget your fingerprints
    fingerprint.py prompts on|off  password prompts (pkexec, the Store, …) also take a finger;
                                  asks for your password once (it edits /etc/pam.d/polkit-1)

The lock screen asks fprintd itself (pam/fingerprint in Daimler), next to the password box, so
nothing in the system changes for that. A reader is spotted by its USB name before fprintd is
installed, and by fprintd after.
"""
import getpass
import json
import os
import re
import shutil
import subprocess
import sys

NAMES = re.compile(r"finger|goodix|synaptics.*(fs|prometheus|metallica)|elan.*(fp|finger)|egis|fpc|validity|authentec|upek|focaltech.*fp", re.I)
POLKIT = "/etc/pam.d/polkit-1"
MARK = "# Daimler: fingerprint"


def run(*cmd, timeout=15):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return subprocess.CompletedProcess(cmd, 1, "", "")


def status():
    installed = bool(shutil.which("fprintd-list"))
    reader, fingers = False, []
    if installed:
        out = run("fprintd-list", getpass.getuser()).stdout
        reader = "found" in out.lower() and "no devices" not in out.lower()
        fingers = re.findall(r"^\s*-\s*#\d+:\s*(\S+)", out, re.M)
    if not reader:
        reader = bool(NAMES.search(run("lsusb").stdout))
    try:
        prompts = MARK in open(POLKIT).read()
    except OSError:
        prompts = False
    return {"reader": reader, "installed": installed, "fingers": fingers, "prompts": prompts}


def pk(*cmd):
    p = subprocess.run(["pkexec", *cmd], capture_output=True, text=True)
    if p.returncode in (126, 127):
        return {"ok": False, "error": "cancelled"}
    if p.returncode:
        return {"ok": False, "error": (p.stderr.strip().splitlines() or ["It didn't work"])[-1][:200]}
    return {"ok": True}


def say(stage, text=""):
    print(json.dumps({"stage": stage, "text": text}), flush=True)


def enroll():
    run("fprintd-delete", getpass.getuser(), "-f", "right-index-finger")
    p = subprocess.Popen(["fprintd-enroll", "-f", "right-index-finger"], stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT, text=True)
    n = 0
    for line in p.stdout:
        l = line.strip().lower()
        if "enroll-stage-passed" in l:
            n += 1
            say("again", f"Lift and touch again ({n})")
        elif "enroll-completed" in l:
            say("done", "Fingerprint added")
        elif "enroll-retry" in l or "enroll-swipe-too-short" in l or "enroll-finger-not-centered" in l or "remove-and-retry" in l:
            say("retry", "Didn't catch that: touch again, the whole fingertip")
        elif "enroll-data-full" in l or "enroll-failed" in l or "enroll-disconnected" in l or "enroll-unknown-error" in l:
            say("error", "It didn't work: try again")
        elif "enrolling" in l and "finger" in l:
            say("touch", "Touch the fingerprint reader")
        elif "no devices" in l or "failed to claim" in l:
            say("error", "The fingerprint reader isn't answering")
    return p.wait()


PROMPTS_ON = r'''set -e
f=/etc/pam.d/polkit-1
[ -f "$f" ] || cp /usr/lib/pam.d/polkit-1 "$f"
grep -q "Daimler: fingerprint" "$f" && exit 0
awk 'BEGIN{d=0} /^[[:space:]]*auth[[:space:]]/ && !d {print "auth       sufficient   pam_fprintd.so  # Daimler: fingerprint"; d=1} {print}' "$f" > "$f.daimler" && mv "$f.daimler" "$f"
'''
PROMPTS_OFF = r'''set -e
f=/etc/pam.d/polkit-1
[ -f "$f" ] && sed -i '/# Daimler: fingerprint$/d' "$f"
# back to the system's own file when it's just a copy of it
[ -f /usr/lib/pam.d/polkit-1 ] && cmp -s "$f" /usr/lib/pam.d/polkit-1 && rm -f "$f"
true
'''

if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[:1] == ["status"]:
            print(json.dumps(status()))
        elif a[:1] == ["install"]:
            print(json.dumps(pk("pacman", "-S", "--needed", "--noconfirm", "fprintd")))
        elif a[:1] == ["enroll"]:
            sys.exit(enroll())
        elif a[:1] == ["remove"]:
            run("fprintd-delete", getpass.getuser())
            print(json.dumps({"ok": True}))
        elif a[:1] == ["prompts"] and a[1:2] in (["on"], ["off"]):
            if a[1] == "on" and not shutil.which("fprintd-list"):
                print(json.dumps({"ok": False, "error": "fprintd isn't installed"}))
            else:
                print(json.dumps(pk("sh", "-c", PROMPTS_ON if a[1] == "on" else PROMPTS_OFF)))
        else:
            print(__doc__.strip())
            sys.exit(2)
    except Exception as e:   # noqa: BLE001
        print(json.dumps({"ok": False, "error": str(e)}))
