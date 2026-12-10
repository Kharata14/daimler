#!/usr/bin/env python3
"""Weather for the island's hover card: {"temp", "feels", "desc", "icon", "place"}.
wttr.in, located by your internet connection; cached 30 minutes in ~/.cache/daimler/weather.json."""
import json
import os
import time
import urllib.request

CACHE = os.path.expanduser("~/.cache/daimler/weather.json")
ICONS = {"113": "sunny", "116": "partly_cloudy_day", "119": "cloud", "122": "cloud", "143": "foggy", "248": "foggy", "260": "foggy",
         "176": "rainy", "263": "rainy", "266": "rainy", "293": "rainy", "296": "rainy", "299": "rainy", "302": "rainy", "305": "rainy",
         "308": "rainy", "353": "rainy", "356": "rainy", "359": "rainy", "179": "weather_snowy", "227": "weather_snowy", "230": "weather_snowy",
         "323": "weather_snowy", "326": "weather_snowy", "329": "weather_snowy", "332": "weather_snowy", "335": "weather_snowy",
         "338": "weather_snowy", "368": "weather_snowy", "371": "weather_snowy", "200": "thunderstorm", "386": "thunderstorm", "389": "thunderstorm"}


def main():
    try:
        if time.time() - os.path.getmtime(CACHE) < 1800:
            print(open(CACHE).read())
            return
    except OSError:
        pass
    try:
        req = urllib.request.Request("https://wttr.in/?format=j1", headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req, timeout=8) as r:
            d = json.load(r)
        c = d["current_condition"][0]
        area = d.get("nearest_area", [{}])[0]
        # °F where that's what people use (from your locale: en_US, Liberia, Myanmar), °C elsewhere
        loc = os.environ.get("LC_MEASUREMENT") or os.environ.get("LC_ALL") or os.environ.get("LANG") or ""
        f = loc.split(".")[0].split("_")[-1] in ("US", "LR", "MM")
        out = {"temp": int(c["temp_F" if f else "temp_C"]), "feels": int(c["FeelsLikeF" if f else "FeelsLikeC"]), "desc": c["weatherDesc"][0]["value"],
               "icon": ICONS.get(c["weatherCode"], "partly_cloudy_day"), "place": area.get("areaName", [{}])[0].get("value", "").strip("() ")}
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        with open(CACHE, "w") as f:
            json.dump(out, f)
        print(json.dumps(out))
    except Exception:
        try:
            print(open(CACHE).read())
        except OSError:
            print("{}")


if __name__ == "__main__":
    main()
