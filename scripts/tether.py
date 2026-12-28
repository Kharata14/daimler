#!/usr/bin/env python3
"""Your phone's internet over a USB cable (USB tethering), for services/Tether.qml.

    tether.py status          JSON {devs: [{dev, driver, phone, up, metric}], main, wifi: {dev, metric}}
                              main = the device the internet goes through now (the default route)
    tether.py connect         plugged in but not connected (NetworkManager gave up after it stalled): try again
    tether.py prefer usb|wifi which one the internet uses when both are connected. Only for now:
                              NetworkManager forgets it when the cable is plugged in again, and
                              nothing in your saved connections changes

Android phones show up as rndis_host or cdc_ncm, iPhones as ipheth (needs usbmuxd and "Trust").
"""
import glob, json, os, re, subprocess, sys

PHONE_DRIVERS = {"rndis_host", "ipheth"}                # these are always phones
MAYBE = {"cdc_ncm", "cdc_ether", "cdc_eem"}             # phones, or a USB network adapter / dock
PHONE_WORDS = re.compile(r"android|iphone|ipad|phone|samsung|pixel|google|xiaomi|redmi|poco|oneplus|huawei|honor|"
                         r"motorola|moto|nokia|sony|xperia|oppo|vivo|realme|nothing|fairphone|apple|asus|zte|tcl", re.I)
METRIC = {"usb": 100, "wifi": 700}                     # NetworkManager: wired 100, Wi-Fi 600


def read(p):
    try:
        return open(p).read().strip()
    except OSError:
        return ""


def usb_strings(dev):
    """Maker and product of the USB device behind a network interface."""
    d = os.path.realpath(f"/sys/class/net/{dev}/device")
    for _ in range(4):                       # interface -> device: walk up until it has a product
        if os.path.exists(os.path.join(d, "product")) or os.path.exists(os.path.join(d, "manufacturer")):
            return read(os.path.join(d, "manufacturer")), read(os.path.join(d, "product"))
        d = os.path.dirname(d)
    return "", ""


def pretty(maker, product, driver):
    if driver == "ipheth":
        return "iPhone"
    words = " ".join(w for w in re.split(r"[_\s]+", f"{maker} {product}") if w)
    words = re.sub(r"(?i)\b(inc\.?|corp\.?|electronics|co\.?,? ?ltd\.?|ltd\.?)\b", "", words).strip()
    words = re.sub(r"(?i)\bandroid\b", "", words).strip() or "Android"
    seen, out = set(), []
    for w in words.split():
        k = w.lower()
        if k not in seen:
            seen.add(k)
            out.append(w.capitalize() if w.isupper() and len(w) > 3 else w)
    return " ".join(out) + (" phone" if out and out != ["Android"] else " phone" if out else "")


def routes():
    try:
        r = subprocess.run(["ip", "-j", "route", "show", "default"], capture_output=True, text=True, timeout=3)
        return json.loads(r.stdout or "[]")
    except (OSError, ValueError, subprocess.SubprocessError):
        return []


def status():
    rs = routes()
    metric = {}
    for r in rs:
        metric.setdefault(r.get("dev"), r.get("metric", 0))
    main = min(rs, key=lambda r: r.get("metric", 0)).get("dev") if rs else ""
    devs, wifi = [], {}
    for path in sorted(glob.glob("/sys/class/net/*")):
        dev = os.path.basename(path)
        if os.path.isdir(os.path.join(path, "wireless")):
            if not wifi or dev in metric:
                wifi = {"dev": dev, "metric": metric.get(dev)}
            continue
        drv = os.path.basename(os.path.realpath(os.path.join(path, "device/driver"))) if os.path.exists(os.path.join(path, "device/driver")) else ""
        if drv not in PHONE_DRIVERS and drv not in MAYBE:
            continue
        maker, product = usb_strings(dev)
        if drv in MAYBE and not PHONE_WORDS.search(f"{maker} {product}"):
            continue
        devs.append({"dev": dev, "driver": drv, "phone": pretty(maker, product, drv),
                     "up": read(os.path.join(path, "carrier")) == "1", "metric": metric.get(dev)})
    return {"devs": devs, "main": main, "wifi": wifi}


def prefer(which):
    m = METRIC[which]
    out = []
    for d in status()["devs"]:
        if d["metric"] == m:
            out.append({"dev": d["dev"], "ok": True, "same": True})
            continue
        r = subprocess.run(["nmcli", "device", "modify", d["dev"], "ipv4.route-metric", str(m), "ipv6.route-metric", str(m)],
                           capture_output=True, text=True, timeout=15)
        out.append({"dev": d["dev"], "ok": r.returncode == 0, "error": (r.stderr or "").strip()[:160]})
    return {"ok": all(x["ok"] for x in out), "prefer": which, "devs": out}


def connect():
    out = []
    for d in status()["devs"]:
        if d["metric"] is None:
            r = subprocess.run(["nmcli", "device", "connect", d["dev"]], capture_output=True, text=True, timeout=60)
            out.append({"dev": d["dev"], "ok": r.returncode == 0, "error": (r.stderr or "").strip()[:160]})
    return {"ok": all(x["ok"] for x in out), "devs": out}


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["status"]:
        print(json.dumps(status()))
    elif a[:1] == ["connect"]:
        print(json.dumps(connect()))
    elif a[:1] == ["prefer"] and len(a) == 2 and a[1] in METRIC:
        print(json.dumps(prefer(a[1])))
    else:
        sys.exit(2)
