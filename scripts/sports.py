#!/usr/bin/env python3
"""Teams you follow, for the island (ESPN's public scoreboards; no account).
    sports.py find <name>                      -> [{"name", "sport", "league", "id", "logo"}]
    sports.py game <sport> <league> <id>       -> {"state": pre|in|post|none, "start", "home", "away", "clock", "detail", "name"}
"""
import json
import sys
import urllib.parse
import urllib.request

API = "https://site.api.espn.com/apis/site/v2/sports"


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=8) as r:
        return json.load(r)


def score(v):
    if isinstance(v, dict):
        v = v.get("displayValue", v.get("value"))
    try:
        return int(float(v))
    except (TypeError, ValueError):
        return None


def side(c):
    t = c.get("team", {})
    return {"id": str(t.get("id", "")), "name": t.get("shortDisplayName") or t.get("displayName", ""), "abbr": t.get("abbreviation", ""),
            "score": score(c.get("score")), "logo": (t.get("logos") or [{}])[0].get("href") or t.get("logo", "")}


def event(e):
    c = e["competitions"][0]
    st = c.get("status") or e.get("status") or {}
    teams = {x.get("homeAway"): side(x) for x in c.get("competitors", [])}
    return {"state": st.get("type", {}).get("state", "pre"), "start": e.get("date", ""), "name": e.get("shortName") or e.get("name", ""),
            "home": teams.get("home", {}), "away": teams.get("away", {}), "clock": st.get("displayClock", ""),
            "detail": st.get("type", {}).get("shortDetail", "")}


def find(q):
    d = get("https://site.web.api.espn.com/apis/search/v2?" + urllib.parse.urlencode({"query": q, "limit": 6, "type": "team"}))
    out = []
    for r in d.get("results", []):
        for c in r.get("contents", []):
            uid = c.get("uid", "")
            if "~t:" not in uid or not c.get("defaultLeagueSlug"):
                continue
            out.append({"name": c.get("displayName", ""), "sport": c.get("sport", ""), "league": c["defaultLeagueSlug"],
                        "id": uid.split("~t:")[1], "logo": (c.get("image") or {}).get("default", "")})
    return out


def game(sport, league, tid):
    # live and today's games are on the scoreboard (fresh); otherwise the team's next game
    try:
        for e in get(f"{API}/{sport}/{league}/scoreboard").get("events", []):
            if any(str(x.get("team", {}).get("id")) == tid for x in e["competitions"][0].get("competitors", [])):
                return event(e)
    except Exception:
        pass
    t = get(f"{API}/{sport}/{league}/teams/{tid}").get("team", {})
    ev = t.get("nextEvent") or []
    return event(ev[0]) if ev else {"state": "none"}


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[0] == "find":
            print(json.dumps(find(" ".join(a[1:]))))
        elif a[0] == "game":
            print(json.dumps(game(a[1], a[2], a[3])))
    except Exception as e:
        print(json.dumps({"error": str(e)}))
