#!/usr/bin/env python3
"""QR codes (qrencode / zbarimg), everything on this laptop.

    qr.py make <out.png>    a QR code of the text on stdin (a link, the clipboard, anything)
    qr.py wifi <out.png>    the Wi-Fi you're on, for a phone to join: JSON {ok, ssid} (the password
                            only goes into the picture, never printed)
    qr.py scan              pick a part of the screen; JSON {ok, text, url} of the QR code in it
Pictures go to $XDG_RUNTIME_DIR (private to you) and are removed when the window closes.
"""
import json
import os
import re
import subprocess
import sys


def run(*a, inp=None, timeout=20):
    return subprocess.run(list(a), input=inp, capture_output=True, timeout=timeout)


def make(out, text):
    r = run("qrencode", "-o", out, "-s", "12", "-m", "2", "-l", "M", inp=text.encode())
    return r.returncode == 0


def esc(s):
    return re.sub(r'([\\;,:"])', r"\\\1", s)


def wifi(out):
    act = run("nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "connection", "show", "--active").stdout.decode()
    name = next((l.rsplit(":", 2)[0].replace("\\:", ":") for l in act.splitlines() if ":802-11-wireless:" in l), "")
    if not name:
        print(json.dumps({"ok": False, "error": "Not on Wi-Fi"}))
        return
    g = lambda f: run("nmcli", "-s", "-g", f, "connection", "show", "id", name).stdout.decode().strip()
    ssid = g("802-11-wireless.ssid") or name
    key = g("802-11-wireless-security.key-mgmt")
    psk = g("802-11-wireless-security.psk")
    kind = "nopass" if not key or key == "none" and not psk else ("WEP" if key == "none" else "WPA")
    if kind != "nopass" and not psk:
        print(json.dumps({"ok": False, "error": "The Wi-Fi password isn't saved on this laptop"}))
        return
    text = f"WIFI:T:{kind};S:{esc(ssid)};" + (f"P:{esc(psk)};" if kind != "nopass" else "") + ";"
    print(json.dumps({"ok": make(out, text), "ssid": ssid}, ensure_ascii=False))


def scan():
    tmp = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "daimler-qr-scan.png")
    region = run("slurp", timeout=120).stdout.decode().strip()
    if not region:
        print(json.dumps({"ok": False, "error": ""}))
        return
    try:
        if run("grim", "-g", region, tmp).returncode != 0:
            print(json.dumps({"ok": False, "error": "Couldn't take the picture"}))
            return
        r = run("zbarimg", "-q", "--raw", "-Sdisable", "-Sqrcode.enable", tmp)
        text = r.stdout.decode(errors="replace").strip()
    finally:
        try:
            os.remove(tmp)
        except OSError:
            pass
    if not text:
        print(json.dumps({"ok": False, "error": "No QR code there"}))
        return
    url = text if re.match(r"^(https?://|mailto:|tel:|geo:)", text, re.I) else ""
    print(json.dumps({"ok": True, "text": text, "url": url}, ensure_ascii=False))


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["make"] and len(a) == 2:
        print(json.dumps({"ok": make(a[1], sys.stdin.read())}))
    elif a[:1] == ["wifi"] and len(a) == 2:
        wifi(a[1])
    elif a[:1] == ["scan"]:
        scan()
    else:
        sys.exit(2)
