#!/usr/bin/env python3
"""The time zone follows you: where is this laptop now, and switching the clock to it.

    timezone.py detect      JSON {zone, current}: the time zone of where your internet connection
                            is (the same two services as the weather: wttr.in for the place,
                            Open-Meteo for its time zone) and the one the clock uses now
    timezone.py set ZONE    switch the clock (no password once `allow` was done, else it asks)
    timezone.py allow       let you change the time zone without a password from now on (asks for
                            your password once: a polkit rule for that one action, for you only)
    timezone.py disallow    take that rule away again
    timezone.py allowed     JSON {allowed}
"""
import getpass
import json
import os
import re
import subprocess
import sys
import urllib.parse
import urllib.request

RULE = "/etc/polkit-1/rules.d/50-daimler-timezone.rules"
UA = {"User-Agent": "daimler-desktop"}


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=10) as r:
        return json.loads(r.read().decode())


def zones():
    return set(subprocess.run(["timedatectl", "list-timezones"], capture_output=True, text=True, timeout=10).stdout.split())


def current():
    return subprocess.run(["timedatectl", "show", "-p", "Timezone", "--value"], capture_output=True, text=True, timeout=10).stdout.strip()


def detect():
    a = get("https://wttr.in/?format=j1").get("nearest_area", [{}])[0]
    q = urllib.parse.urlencode({"latitude": float(a["latitude"]), "longitude": float(a["longitude"]),
                                "timezone": "auto", "current": "is_day", "forecast_days": 1})
    z = get("https://api.open-meteo.com/v1/forecast?" + q).get("timezone", "")
    return {"zone": z if z in zones() else "", "current": current()}


def rule():
    user = getpass.getuser()
    if not re.fullmatch(r"[a-z_][a-z0-9_-]{0,31}", user):
        raise ValueError("unusual user name")
    return ("// Daimler: lets %s change the time zone without a password (Settings > Date & time)\n"
            "polkit.addRule(function(action, subject) {\n"
            "    if (action.id == \"org.freedesktop.timedate1.set-timezone\" && subject.user == \"%s\"\n"
            "        && subject.local && subject.active)\n"
            "        return polkit.Result.YES;\n"
            "});\n") % (user, user)


def pk(script, *args):
    p = subprocess.run(["pkexec", "sh", "-c", script, "sh", *args], capture_output=True, text=True)
    if p.returncode in (126, 127):
        return {"ok": False, "error": "cancelled"}
    return {"ok": p.returncode == 0, "error": p.stderr.strip()[-200:]}


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[:1] == ["detect"]:
            print(json.dumps(detect()))
        elif a[:1] == ["set"] and len(a) == 2:
            if a[1] not in zones():
                print(json.dumps({"ok": False, "error": "unknown time zone"}))
            else:
                r = subprocess.run(["timedatectl", "set-timezone", a[1]], capture_output=True, text=True)
                print(json.dumps({"ok": r.returncode == 0, "zone": current()}))
        elif a[:1] == ["allow"]:
            print(json.dumps(pk('printf "%s" "$1" > ' + RULE + '.new && chmod 644 ' + RULE + '.new && mv ' + RULE + '.new ' + RULE, rule())))
        elif a[:1] == ["disallow"]:
            print(json.dumps(pk("rm -f " + RULE)))
        elif a[:1] == ["allowed"]:
            # the rules folder can't be read by you: ask polkit whether it would let you without a password
            r = subprocess.run(["pkcheck", "--action-id", "org.freedesktop.timedate1.set-timezone", "--process", str(os.getpid())],
                               capture_output=True, timeout=10)
            print(json.dumps({"allowed": r.returncode == 0}))
        else:
            print(__doc__.strip())
            sys.exit(2)
    except Exception as e:   # noqa: BLE001
        print(json.dumps({"ok": False, "zone": "", "error": str(e)[:200]}))
