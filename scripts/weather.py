#!/usr/bin/env python3
"""Weather for the island: {"temp", "feels", "desc", "icon", "place", "unit", "rain": {"now", "in"}}.

    weather.py [--unit auto|c|f] [--place "City"] [--fresh]

Where you are: the place you typed in Settings › Weather (found with Open-Meteo's place search), or
else the town your internet connection is in (wttr.in, asked once a day). The weather itself and
the rain in the next two hours, in 15-minute steps: Open-Meteo (no account; only the place is sent).
Cached 10 minutes in ~/.cache/daimler/. "rain.in" is minutes until it starts (-1: no rain coming).
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

CACHE = os.path.expanduser("~/.cache/daimler")
UA = {"User-Agent": "daimler-desktop"}
# WMO weather codes -> words and icons
CODES = {0: ("Clear", "sunny"), 1: ("Mostly clear", "partly_cloudy_day"), 2: ("Partly cloudy", "partly_cloudy_day"),
         3: ("Cloudy", "cloud"), 45: ("Fog", "foggy"), 48: ("Fog", "foggy"), 51: ("Drizzle", "rainy"), 53: ("Drizzle", "rainy"),
         55: ("Drizzle", "rainy"), 56: ("Freezing drizzle", "rainy"), 57: ("Freezing drizzle", "rainy"), 61: ("Light rain", "rainy"),
         63: ("Rain", "rainy"), 65: ("Heavy rain", "rainy"), 66: ("Freezing rain", "rainy"), 67: ("Freezing rain", "rainy"),
         71: ("Light snow", "weather_snowy"), 73: ("Snow", "weather_snowy"), 75: ("Heavy snow", "weather_snowy"),
         77: ("Snow grains", "weather_snowy"), 80: ("Showers", "rainy"), 81: ("Showers", "rainy"), 82: ("Heavy showers", "rainy"),
         85: ("Snow showers", "weather_snowy"), 86: ("Snow showers", "weather_snowy"), 95: ("Thunderstorm", "thunderstorm"),
         96: ("Thunderstorm", "thunderstorm"), 99: ("Thunderstorm", "thunderstorm")}
WET = 0.1   # mm in 15 minutes that counts as rain


def get(url, timeout=8):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
        return json.load(r)


def slug(s):
    return "".join(c for c in s.lower() if c.isalnum())[:40]


def cached(name, max_age):
    p = os.path.join(CACHE, name)
    try:
        if time.time() - os.path.getmtime(p) < max_age:
            return json.load(open(p))
    except (OSError, ValueError):
        pass
    return None


def keep(name, data):
    os.makedirs(CACHE, exist_ok=True)
    tmp = os.path.join(CACHE, name + ".new")
    json.dump(data, open(tmp, "w"))
    os.replace(tmp, os.path.join(CACHE, name))


def where(place):
    """{lat, lon, name} of the typed place, or of your internet connection."""
    if place:
        key = "weather-place-" + slug(place) + ".json"
        hit = cached(key, 30 * 86400)
        if not hit:
            r = get("https://geocoding-api.open-meteo.com/v1/search?count=1&format=json&name=" + urllib.parse.quote(place))
            res = (r.get("results") or [None])[0]
            if not res:
                raise LookupError("place not found")
            hit = {"lat": res["latitude"], "lon": res["longitude"], "name": res.get("name", place)}
            keep(key, hit)
        return hit
    hit = cached("weather-here.json", 86400)
    if not hit:
        a = get("https://wttr.in/?format=j1").get("nearest_area", [{}])[0]
        hit = {"lat": float(a["latitude"]), "lon": float(a["longitude"]),
               "name": a.get("areaName", [{}])[0].get("value", "").strip("() ")}
        keep("weather-here.json", hit)
    return hit


def fahrenheit(unit):
    if unit in ("c", "f"):
        return unit == "f"
    loc = os.environ.get("LC_MEASUREMENT") or os.environ.get("LC_ALL") or os.environ.get("LANG") or ""
    return loc.split(".")[0].split("_")[-1] in ("US", "LR", "MM")   # where °F is what people use


def main():
    a = sys.argv[1:]
    unit = a[a.index("--unit") + 1] if "--unit" in a else "auto"
    place = a[a.index("--place") + 1].strip() if "--place" in a else ""
    f = fahrenheit(unit)
    key = "weather-" + ("f" if f else "c") + "-" + slug(place) + ".json"
    if "--fresh" not in a:
        hit = cached(key, 600)
        if hit:
            print(json.dumps(hit))
            return
    try:
        loc = where(place)
        q = urllib.parse.urlencode({"latitude": loc["lat"], "longitude": loc["lon"], "timeformat": "unixtime",
                                    "current": "temperature_2m,apparent_temperature,weather_code,precipitation,is_day",
                                    "minutely_15": "precipitation", "forecast_minutely_15": 9,
                                    "temperature_unit": "fahrenheit" if f else "celsius"})
        d = get("https://api.open-meteo.com/v1/forecast?" + q)
        c = d["current"]
        desc, icon = CODES.get(int(c.get("weather_code", 3)), ("Cloudy", "cloud"))
        if not c.get("is_day", 1):
            icon = {"sunny": "bedtime", "partly_cloudy_day": "partly_cloudy_night"}.get(icon, icon)
        # rain: minutes until the first wet 15-minute step (one that's going on now counts as now)
        m, now = d.get("minutely_15", {}), time.time()
        rain_in = -1
        for t, p in zip(m.get("time", []), m.get("precipitation", [])):
            if t + 900 <= now or p is None:
                continue
            if p >= WET:
                rain_in = max(0, round((t - now) / 60))
                break
        out = {"temp": round(c["temperature_2m"]), "feels": round(c["apparent_temperature"]), "desc": desc, "icon": icon,
               "place": loc["name"], "unit": "F" if f else "C",
               "rain": {"now": (c.get("precipitation") or 0) >= WET or rain_in == 0, "in": rain_in}, "t": int(now)}
        keep(key, out)
        print(json.dumps(out))
    except LookupError:
        print(json.dumps({"error": "place"}))
    except Exception:
        try:
            print(open(os.path.join(CACHE, key)).read())      # offline: the last one there was
        except OSError:
            print("{}")


if __name__ == "__main__":
    main()
