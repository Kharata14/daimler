#!/usr/bin/env python3
"""VPN connections, through NetworkManager (Control Center and Settings › Wi-Fi).

    vpn.py list               JSON [{name, uuid, kind: "WireGuard"|"OpenVPN"|"VPN", active}]
    vpn.py up|down <uuid>     JSON {ok, error}
    vpn.py import             pick a .conf / .ovpn file (a file window), add it: JSON {ok, name, error}
    vpn.py remove <uuid>
"""
import json
import os
import shutil
import subprocess
import sys


def nm(*a, timeout=40):
    return subprocess.run(["nmcli", *a], capture_output=True, text=True, timeout=timeout)


def split(line):
    out, cur, esc = [], "", False
    for ch in line:
        if esc:
            cur += ch; esc = False
        elif ch == "\\":
            esc = True
        elif ch == ":":
            out.append(cur); cur = ""
        else:
            cur += ch
    return out + [cur]


def items():
    r = nm("-t", "-f", "NAME,UUID,TYPE,ACTIVE", "connection", "show", timeout=10)
    out = []
    for l in r.stdout.splitlines():
        f = split(l)
        if len(f) < 4 or f[2] not in ("vpn", "wireguard"):
            continue
        kind = "WireGuard" if f[2] == "wireguard" else "VPN"
        if f[2] == "vpn":
            st = nm("-g", "vpn.service-type", "connection", "show", "uuid", f[1], timeout=10).stdout
            kind = "OpenVPN" if "openvpn" in st else "WireGuard" if "wireguard" in st else "VPN"
        out.append({"name": f[0], "uuid": f[1], "kind": kind, "active": f[3] == "yes"})
    return out


def err(r):
    e = (r.stderr or r.stdout).strip().splitlines()
    msg = e[-1] if e else "That didn't work"
    if "secrets were required" in msg or "no secrets" in msg.lower():
        return "It needs a password or key that isn't saved"
    return msg.replace("Error: ", "")[:160]


def pick():
    for cmd in (["kdialog", "--getopenfilename", os.path.expanduser("~"), "*.conf *.ovpn|VPN files"],
                ["zenity", "--file-selection", "--title=Pick a VPN file", "--file-filter=VPN files | *.conf *.ovpn"]):
        if shutil.which(cmd[0]):
            return subprocess.run(cmd, capture_output=True, text=True).stdout.strip()
    return None


def main():
    a = sys.argv[1:]
    if a[:1] == ["list"]:
        print(json.dumps(items(), ensure_ascii=False))
    elif a[:1] in (["up"], ["down"]) and len(a) == 2:
        r = nm("connection", a[0], "uuid", a[1])
        print(json.dumps({"ok": r.returncode == 0, "error": "" if r.returncode == 0 else err(r)}))
    elif a[:1] == ["remove"] and len(a) == 2:
        r = nm("connection", "delete", "uuid", a[1])
        print(json.dumps({"ok": r.returncode == 0, "error": "" if r.returncode == 0 else err(r)}))
    elif a[:1] == ["import"]:
        f = pick()
        if f is None:
            print(json.dumps({"ok": False, "error": "Needs a file window (kdialog or zenity)"}))
            return
        if not f:
            print(json.dumps({"ok": False, "error": ""}))
            return
        kind = "openvpn" if f.lower().endswith(".ovpn") else "wireguard"
        r = nm("connection", "import", "type", kind, "file", f)
        if r.returncode != 0 and kind == "openvpn" and "plugin" in (r.stderr + r.stdout).lower():
            print(json.dumps({"ok": False, "error": "OpenVPN needs NetworkManager's OpenVPN part (networkmanager-openvpn)"}))
            return
        print(json.dumps({"ok": r.returncode == 0, "name": os.path.splitext(os.path.basename(f))[0],
                          "error": "" if r.returncode == 0 else err(r)}, ensure_ascii=False))
    else:
        sys.exit(2)


if __name__ == "__main__":
    main()
