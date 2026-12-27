#!/usr/bin/env python3
"""Hibernation ("save and turn off"): is it ready on this computer, and set it up when it isn't.

    hibernate.py check     JSON {ready, can, reason, text, fs, ram, need, free, file}
    hibernate.py setup     make a swap file big enough to save memory to the disk, and turn it on
                           (asks for your password through the desktop's own prompt, pkexec)
    hibernate.py remove    undo setup: turn the swap file off and delete it

Hibernating writes everything in memory to the disk and turns the computer off; switching it on
brings every window back. It needs swap space on the disk at least as big as the memory in use:
zram (swap kept in memory, the CachyOS default) can't hold it. Setup adds /swap/swapfile (btrfs: in
its own subvolume, so snapshots leave it out) with a lower priority than zram, so day to day
nothing changes. Waking from it is handled by systemd's initramfs on UEFI computers (it saves where
the swap file is in an EFI variable), which is the only kind this sets up by itself; others get an
explanation instead.
"""
import json
import os
import re
import shutil
import subprocess
import sys

SWAP = "/swap/swapfile"


def run(*cmd, timeout=10):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def mem_gib():
    with open("/proc/meminfo") as f:
        for line in f:
            if line.startswith("MemTotal:"):
                return int(line.split()[1]) / 1048576
    return 0


def check():
    can = re.search(r'"(\w+)"', run("busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
                                     "org.freedesktop.login1.Manager", "CanHibernate"))
    can = can.group(1) if can else "na"
    fs = run("findmnt", "-no", "FSTYPE", "/").strip()
    ram = mem_gib()
    need = int(ram + 0.999) + 2                          # a little more than all of memory
    free = shutil.disk_usage("/").free / 1073741824
    r = {"ready": can in ("yes", "challenge"), "can": can, "fs": fs, "ram": round(ram, 1), "need": need,
         "free": int(free), "file": os.path.exists(SWAP), "reason": "", "text": ""}
    if r["ready"]:
        r["reason"], r["text"] = "ok", "Ready: it saves your work and turns off"
        return r
    try:
        states = open("/sys/power/state").read()
        lock = open("/sys/kernel/security/lockdown").read() if os.path.exists("/sys/kernel/security/lockdown") else ""
    except OSError:
        states, lock = "", ""
    hooks = ""
    try:
        hooks = next((l for l in open("/etc/mkinitcpio.conf") if l.startswith("HOOKS=")), "")
    except OSError:
        pass
    if "disk" not in states or re.search(r"\[(integrity|confidentiality)\]", lock):
        r["reason"], r["text"] = "blocked", "Secure Boot (kernel lockdown) doesn't allow hibernating on this computer"
    elif r["file"]:
        r["reason"], r["text"] = "pending", "The swap file is there; it works after the next restart"
    elif not os.path.isdir("/sys/firmware/efi") or (hooks and not re.search(r"\bsystemd\b", hooks)):
        r["reason"], r["text"] = "manual", "This computer needs a resume setting Daimler doesn't change by itself (see the Arch wiki: Hibernation)"
    elif fs not in ("btrfs", "ext4", "xfs"):
        r["reason"], r["text"] = "manual", f"Daimler can't make a swap file on {fs or 'this disk'}"
    elif free < need + 10:
        r["reason"], r["text"] = "space", f"Needs {need} GB free on the disk ({int(free)} GB free)"
    else:
        r["reason"], r["text"] = "setup", f"Not set up: it needs a {need} GB swap file on the disk"
    return r


SETUP = r'''set -e
need="$1"; fs="$2"
if [ "$fs" = btrfs ]; then
  [ -e /swap ] || btrfs subvolume create /swap >/dev/null
  [ -f /swap/swapfile ] || btrfs filesystem mkswapfile --size "${need}g" --uuid clear /swap/swapfile >/dev/null
else
  mkdir -p /swap
  [ -f /swap/swapfile ] || { fallocate -l "${need}G" /swap/swapfile; chmod 600 /swap/swapfile; mkswap /swap/swapfile >/dev/null; }
fi
grep -qE '^/swap/swapfile[[:space:]]' /etc/fstab || printf '/swap/swapfile none swap defaults,pri=0 0 0  # Daimler: hibernation\n' >> /etc/fstab
swapon -p 0 /swap/swapfile 2>/dev/null || true
'''

REMOVE = r'''set -e
swapoff /swap/swapfile 2>/dev/null || true
sed -i '\#^/swap/swapfile[[:space:]]#d' /etc/fstab
rm -f /swap/swapfile
btrfs subvolume delete /swap >/dev/null 2>&1 || rmdir /swap 2>/dev/null || true
'''


def root(script, *args):
    if not shutil.which("pkexec"):
        return {"ok": False, "error": "pkexec is missing"}
    p = subprocess.run(["pkexec", "sh", "-c", script, "sh", *args], capture_output=True, text=True)
    if p.returncode in (126, 127):
        return {"ok": False, "error": "cancelled"}
    if p.returncode:
        return {"ok": False, "error": (p.stderr.strip().splitlines() or ["It didn't work"])[-1][:200]}
    return {"ok": True}


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[:1] == ["check"]:
            print(json.dumps(check()))
        elif a[:1] == ["setup"]:
            c = check()
            if c["reason"] != "setup":
                print(json.dumps({"ok": False, "error": c["text"]}))
            else:
                r = root(SETUP, str(c["need"]), c["fs"])
                print(json.dumps(dict(r, check=check())))
        elif a[:1] == ["remove"]:
            print(json.dumps(dict(root(REMOVE), check=check())))
        else:
            print(__doc__.strip())
            sys.exit(2)
    except Exception as e:   # noqa: BLE001 — always answer in JSON
        print(json.dumps({"ok": False, "ready": False, "reason": "error", "text": str(e), "error": str(e)}))
