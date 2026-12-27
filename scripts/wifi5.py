#!/usr/bin/env python3
"""5 GHz Wi-Fi: why a laptop doesn't see 5 GHz networks, and the fix when there is one.

    wifi5.py check        JSON {state, card, driver, has5, country, countryName, selfManaged,
                                 suggest, suggestName, seen5, seen2g}
    wifi5.py fix <CC>     set the Wi-Fi country (two letters, e.g. DE) for good and right away;
                          asks for your password through the desktop's own prompt (pkexec)

state:  ok          5 GHz works (or nothing to fix)
        no-country  no Wi-Fi country is set ("world" rules): many cards then don't scan or use 5 GHz.
                    The fix sets one: the country your time zone is in, unless you pick another.
        card-24     the Wi-Fi card itself only does 2.4 GHz: no setting changes that
        no-wifi     no Wi-Fi card

Without a country, Linux uses the strictest worldwide rules, and many drivers (Realtek, MediaTek,
some Intel) then leave 5 GHz channels out of their scans. The country is kept where the system reads
it at start-up (/etc/conf.d/wireless-regdom from wireless-regdb, or else a cfg80211 option in
/etc/modprobe.d) and set now with `iw reg set`.
"""
import json
import os
import re
import shutil
import subprocess
import sys

ZONEINFO = "/usr/share/zoneinfo"
REGDOM_CONF = "/etc/conf.d/wireless-regdom"
MODPROBE = "/etc/modprobe.d/daimler-wifi-country.conf"


def run(*cmd, timeout=10):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def countries():
    names = {}
    try:
        with open(os.path.join(ZONEINFO, "iso3166.tab"), encoding="utf-8") as f:
            for line in f:
                if line[:1] != "#" and "\t" in line:
                    cc, name = line.rstrip("\n").split("\t", 1)
                    names[cc.strip()] = name.strip()
    except OSError:
        pass
    return names


def tz_country():
    """The country your time zone is in (zone.tab): what the fix suggests."""
    tz = run("timedatectl", "show", "-p", "Timezone", "--value").strip()
    if not tz:
        try:
            tz = os.path.realpath("/etc/localtime").split("/zoneinfo/", 1)[1]
        except (OSError, IndexError):
            return ""
    try:
        with open(os.path.join(ZONEINFO, "zone.tab"), encoding="utf-8") as f:
            for line in f:
                p = line.split("\t")
                if line[:1] != "#" and len(p) >= 3 and p[2].strip() == tz:
                    return p[0].strip()
    except OSError:
        pass
    return ""


def card():
    """The Wi-Fi card: its name, driver, and whether it does 5 GHz (None: can't tell)."""
    dev = next((d for d in os.listdir("/sys/class/net") if os.path.isdir(f"/sys/class/net/{d}/wireless")
                or os.path.isdir(f"/sys/class/net/{d}/phy80211")), "") if os.path.isdir("/sys/class/net") else ""
    if not dev:
        return None
    driver = os.path.basename(os.path.realpath(f"/sys/class/net/{dev}/device/driver")) if os.path.exists(f"/sys/class/net/{dev}/device/driver") else ""
    name = ""
    slot = os.path.basename(os.path.realpath(f"/sys/class/net/{dev}/device"))
    if re.match(r"^[0-9a-f]{4}:[0-9a-f]{2}:", slot):
        name = run("lspci", "-s", slot).split(": ", 1)[-1].strip()
    has5 = None
    try:
        phy = open(f"/sys/class/net/{dev}/phy80211/name").read().strip()
        info = run("iw", "phy", phy, "info")
        if info:
            has5 = bool(re.search(r"\*\s*5[0-9]{3}(\.0)? MHz(?!.*disabled)", info))
    except OSError:
        phy = ""
    return {"dev": dev, "phy": phy, "driver": driver, "name": re.sub(r"\s*\(rev [0-9a-f]+\)$", "", name), "has5": has5}


def regdom(phy):
    """The country in use: the card's own one if it keeps its own (self-managed), else the system's."""
    out = run("iw", "reg", "get")
    glob = re.search(r"^global\s*\ncountry (\w\w):", out, re.M)
    own = re.search(rf"^{re.escape(phy)} \(self-managed\)\s*\ncountry (\w\w):", out, re.M) if phy else None
    if own:
        return own.group(1), True
    return (glob.group(1) if glob else ""), False


def seen():
    out = run("nmcli", "-t", "-f", "FREQ", "dev", "wifi", "list")
    f = [int(m.group(1)) for m in re.finditer(r"^(\d+)", out, re.M)]
    return sum(1 for x in f if x >= 5000), sum(1 for x in f if x < 5000)


def check():
    names = countries()
    c = card()
    sug = tz_country()
    r = {"state": "no-wifi", "card": "", "driver": "", "has5": None, "country": "", "countryName": "",
         "selfManaged": False, "suggest": sug, "suggestName": names.get(sug, sug), "seen5": 0, "seen2g": 0}
    if not c:
        return r
    country, own = regdom(c["phy"])
    s5, s2g = seen()
    r.update(card=c["name"], driver=c["driver"], has5=c["has5"], country=country, selfManaged=own,
             countryName=names.get(country, "" if country in ("", "00") else country), seen5=s5, seen2g=s2g)
    if c["has5"] is False:
        r["state"] = "card-24"
    elif country in ("", "00") and not own:
        r["state"] = "no-country"
    else:
        r["state"] = "ok"
    return r


def fix(cc):
    cc = cc.upper()
    if not re.match(r"^[A-Z]{2}$", cc) or cc not in countries():
        return {"ok": False, "error": "That isn't a country code"}
    # the root part: keep it where the system reads it at start-up, then set it now
    script = r'''set -e
cc="$1"
if [ -f /etc/conf.d/wireless-regdom ]; then
  sed -i '/^[[:space:]]*WIRELESS_REGDOM=/d' /etc/conf.d/wireless-regdom
  printf 'WIRELESS_REGDOM="%s"\n' "$cc" >> /etc/conf.d/wireless-regdom
else
  printf '# Wi-Fi country, set by Daimler Settings (5 GHz networks need one)\noptions cfg80211 ieee80211_regdom=%s\n' "$cc" > /etc/modprobe.d/daimler-wifi-country.conf
fi
command -v iw >/dev/null && iw reg set "$cc" || true
'''
    if not shutil.which("pkexec"):
        return {"ok": False, "error": "pkexec is missing"}
    p = subprocess.run(["pkexec", "sh", "-c", script, "sh", cc], capture_output=True, text=True)
    if p.returncode in (126, 127):
        return {"ok": False, "error": "cancelled"}
    if p.returncode:
        return {"ok": False, "error": (p.stderr.strip().splitlines() or ["It didn't work"])[-1][:200]}
    subprocess.run(["nmcli", "dev", "wifi", "rescan"], capture_output=True, timeout=15)
    return {"ok": True, "country": cc, "now": run("iw", "reg", "get").startswith("global\ncountry " + cc)}


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[:1] == ["check"]:
            print(json.dumps(check(), ensure_ascii=False))
        elif a[:1] == ["fix"] and len(a) == 2:
            print(json.dumps(fix(a[1]), ensure_ascii=False))
        else:
            print(__doc__.strip())
            sys.exit(2)
    except Exception as e:   # noqa: BLE001 — always answer in JSON
        print(json.dumps({"ok": False, "state": "ok", "error": str(e)}))
