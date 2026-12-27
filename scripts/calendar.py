#!/usr/bin/env python3
"""Your calendars on the island: Google, Outlook, iCloud or anything with an iCal (.ics) address.

    calendar.py add            the calendar's address on stdin (it's private: never on the command line)
    calendar.py list           [{"id", "name", "ok", "error", "checked"}]   (no addresses)
    calendar.py remove <id>
    calendar.py events         the next 8 days, as JSON: [{"title", "start", "end", "allDay", "where", "join", "cal"}]
                               (times in ms since 1970; each calendar is downloaded at most every 15 minutes)

The addresses are kept in ~/.config/daimler/calendars.json, readable only by you, and are only ever sent
to the calendar's own server. Standard library only: no packages to install.
"""
import datetime as dt
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid
from zoneinfo import ZoneInfo

HOME = os.path.expanduser("~")
CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config", "daimler", "calendars.json")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "daimler", "calendar")
FRESH = 15 * 60
LOCAL = dt.datetime.now().astimezone().tzinfo
UTC = dt.timezone.utc

# Outlook names its time zones the Windows way
WINDOWS = {
    "UTC": "UTC", "GMT Standard Time": "Europe/London", "Greenwich Standard Time": "Atlantic/Reykjavik",
    "W. Europe Standard Time": "Europe/Berlin", "Central Europe Standard Time": "Europe/Budapest",
    "Romance Standard Time": "Europe/Paris", "Central European Standard Time": "Europe/Warsaw",
    "E. Europe Standard Time": "Europe/Chisinau", "FLE Standard Time": "Europe/Kiev", "GTB Standard Time": "Europe/Bucharest",
    "Russian Standard Time": "Europe/Moscow", "Turkey Standard Time": "Europe/Istanbul", "Israel Standard Time": "Asia/Jerusalem",
    "Georgian Standard Time": "Asia/Tbilisi", "Caucasus Standard Time": "Asia/Yerevan", "Azerbaijan Standard Time": "Asia/Baku",
    "Arabian Standard Time": "Asia/Dubai", "Arab Standard Time": "Asia/Riyadh", "Iran Standard Time": "Asia/Tehran",
    "India Standard Time": "Asia/Kolkata", "Pakistan Standard Time": "Asia/Karachi", "SE Asia Standard Time": "Asia/Bangkok",
    "China Standard Time": "Asia/Shanghai", "Singapore Standard Time": "Asia/Singapore", "Tokyo Standard Time": "Asia/Tokyo",
    "Korea Standard Time": "Asia/Seoul", "AUS Eastern Standard Time": "Australia/Sydney", "New Zealand Standard Time": "Pacific/Auckland",
    "Eastern Standard Time": "America/New_York", "Central Standard Time": "America/Chicago", "Mountain Standard Time": "America/Denver",
    "Pacific Standard Time": "America/Los_Angeles", "Atlantic Standard Time": "America/Halifax", "US Mountain Standard Time": "America/Phoenix",
    "Alaskan Standard Time": "America/Anchorage", "Hawaiian Standard Time": "Pacific/Honolulu", "E. South America Standard Time": "America/Sao_Paulo",
    "Argentina Standard Time": "America/Buenos_Aires", "SA Pacific Standard Time": "America/Bogota", "Central America Standard Time": "America/Guatemala",
    "Mexico Standard Time": "America/Mexico_City", "Canada Central Standard Time": "America/Regina", "South Africa Standard Time": "Africa/Johannesburg",
    "Egypt Standard Time": "Africa/Cairo", "W. Central Africa Standard Time": "Africa/Lagos", "E. Africa Standard Time": "Africa/Nairobi",
}
JOIN = re.compile(r"https://(?:meet\.google\.com/[a-z0-9-]+|[\w.-]*zoom\.us/(?:j|my|w)/[^\s<>\"')\\]+|teams\.microsoft\.com/l/meetup-join/[^\s<>\"')\\]+"
                  r"|teams\.live\.com/meet/[^\s<>\"')\\]+|[\w.-]*webex\.com/[^\s<>\"')\\]+|whereby\.com/[^\s<>\"')\\]+|meet\.jit\.si/[^\s<>\"')\\]+)", re.I)
DAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]


def out(x):
    print(json.dumps(x, ensure_ascii=False))


def load():
    try:
        with open(CONF) as f:
            return json.load(f)
    except (OSError, ValueError):
        return []


def save(cals):
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    tmp = CONF + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(cals, f, indent=1)
    os.replace(tmp, CONF)


def fetch(url):
    url = re.sub(r"^webcals?://", "https://", url.strip(), flags=re.I)
    if not re.match(r"^https?://", url, re.I) and not url.startswith("file://"):
        raise ValueError("That isn't a web address")
    req = urllib.request.Request(url, headers={"User-Agent": "Daimler-calendar", "Accept": "text/calendar, */*"})
    with urllib.request.urlopen(req, timeout=20) as r:
        data = r.read(20 * 1024 * 1024)
    text = data.decode("utf-8", "replace")
    if "BEGIN:VCALENDAR" not in text[:4096]:
        raise ValueError("That address doesn't give a calendar (it should end in .ics)")
    return text


def why(e):
    s = str(e)
    if isinstance(e, urllib.error.HTTPError):
        return {401: "The calendar wants a password: use its private/secret iCal address", 403: "Not allowed: use the calendar's private/secret iCal address",
                404: "No calendar at that address (it may have been reset)"}.get(e.code, f"The calendar's server said {e.code}")
    if isinstance(e, urllib.error.URLError) or "timed out" in s:
        return "Couldn't reach the calendar (no internet?)"
    return s[:160]


# ---------------------------------------------------------------- reading .ics
def lines(text):
    cur = None
    for raw in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        if raw[:1] in (" ", "\t") and cur is not None:
            cur += raw[1:]
            continue
        if cur is not None:
            yield cur
        cur = raw
    if cur:
        yield cur


def prop(line):
    # NAME;PARAM=a;PARAM="b:c":VALUE
    i, q = 0, False
    while i < len(line):
        c = line[i]
        if c == '"':
            q = not q
        elif c == ":" and not q:
            break
        i += 1
    head, value = line[:i], line[i + 1:]
    parts = re.findall(r'(?:[^;"]|"[^"]*")+', head)
    name = parts[0].upper() if parts else ""
    params = {}
    for p in parts[1:]:
        k, _, v = p.partition("=")
        params[k.upper()] = v.strip('"')
    return name, params, value


def unescape(v):
    return re.sub(r"\\([\\;,nN])", lambda m: "\n" if m.group(1) in "nN" else m.group(1), v)


def zone(tzid):
    if not tzid:
        return LOCAL
    tzid = tzid.strip().strip("/")
    for name in (tzid, WINDOWS.get(tzid, ""), re.sub(r"^.*?/(?=[A-Z][a-z]+/)", "", tzid)):
        if name:
            try:
                return ZoneInfo(name)
            except Exception:
                pass
    return LOCAL


def when(value, params):
    """-> (datetime with tz, all_day)"""
    v = value.strip()
    if params.get("VALUE") == "DATE" or re.fullmatch(r"\d{8}", v):
        d = dt.datetime.strptime(v[:8], "%Y%m%d")
        return d.replace(tzinfo=LOCAL), True
    utc = v.endswith("Z")
    d = dt.datetime.strptime(v.rstrip("Z")[:15], "%Y%m%dT%H%M%S")
    return d.replace(tzinfo=UTC if utc else zone(params.get("TZID"))), False


def duration(v):
    m = re.fullmatch(r"([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", v.strip())
    if not m:
        return dt.timedelta(hours=1)
    sign = -1 if m.group(1) == "-" else 1
    w, d, h, mi, s = (int(x or 0) for x in m.groups()[1:])
    return sign * dt.timedelta(weeks=w, days=d, hours=h, minutes=mi, seconds=s)


def events_of(text):
    evs, cur, depth, calname = [], None, 0, ""
    for line in lines(text):
        name, params, value = prop(line)
        if name == "BEGIN":
            if value.upper() == "VEVENT":
                cur, depth = {"exdate": []}, 0
            elif cur is not None:
                depth += 1          # an alarm inside the event
            continue
        if name == "END":
            if value.upper() == "VEVENT" and cur is not None:
                evs.append(cur)
                cur = None
            elif cur is not None:
                depth -= 1
            continue
        if name == "X-WR-CALNAME" and cur is None:
            calname = unescape(value)
        if cur is None or depth:
            continue
        try:
            if name in ("DTSTART", "DTEND", "RECURRENCE-ID"):
                cur[name], ad = when(value, params)
                if name == "DTSTART":
                    cur["allDay"] = ad
            elif name == "EXDATE":
                for v in value.split(","):
                    cur["exdate"].append(when(v, params)[0])
            elif name in ("SUMMARY", "LOCATION", "DESCRIPTION", "URL", "X-GOOGLE-CONFERENCE", "UID", "STATUS", "RRULE", "DURATION", "TRANSP"):
                cur[name] = unescape(value) if name not in ("RRULE",) else value
        except ValueError:
            pass
    return evs, calname


# ---------------------------------------------------------------- repeating events
def nth_weekdays(year, month, wd, n):
    """n-th weekday (1-based, negative from the end) of a month, or all of them (n = 0)"""
    first = dt.date(year, month, 1)
    nxt = dt.date(year + (month == 12), month % 12 + 1, 1)
    days = [first + dt.timedelta(i) for i in range((nxt - first).days) if (first + dt.timedelta(i)).weekday() == wd]
    if n == 0:
        return days
    try:
        return [days[n - 1 if n > 0 else n]]
    except IndexError:
        return []


def expand(start, rule, until_window):
    """occurrence starts (naive local times of the event's zone) from start, up to until_window"""
    r = dict(p.split("=", 1) for p in rule.split(";") if "=" in p)
    freq = r.get("FREQ", "").upper()
    step = max(1, int(r.get("INTERVAL", "1")))
    count = int(r["COUNT"]) if r.get("COUNT", "").isdigit() else None
    until = None
    if "UNTIL" in r:
        try:
            u, _ = when(r["UNTIL"], {})
            until = u.astimezone(start.tzinfo).replace(tzinfo=None)
        except ValueError:
            pass
    byday = []
    for d in filter(None, r.get("BYDAY", "").split(",")):
        m = re.fullmatch(r"([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)", d.upper())
        if m:
            byday.append((int(m.group(1) or 0), DAYS.index(m.group(2))))
    bymday = [int(x) for x in r.get("BYMONTHDAY", "").split(",") if re.fullmatch(r"-?\d+", x)]
    bymonth = [int(x) for x in r.get("BYMONTH", "").split(",") if x.isdigit()]
    setpos = [int(x) for x in r.get("BYSETPOS", "").split(",") if re.fullmatch(r"-?\d+", x)]
    s = start.replace(tzinfo=None)
    t = s.time()
    end = until_window.astimezone(start.tzinfo).replace(tzinfo=None)
    made, period = 0, 0
    while period < 200000:
        if freq == "DAILY":
            day = s.date() + dt.timedelta(days=period * step)
            cands = [day] if (not bymonth or day.month in bymonth) and (not byday or day.weekday() in [w for _, w in byday]) else []
        elif freq == "WEEKLY":
            wk = s.date() - dt.timedelta(days=s.weekday()) + dt.timedelta(weeks=period * step)
            wds = sorted({w for _, w in byday}) or [s.weekday()]
            cands = [wk + dt.timedelta(days=w) for w in wds]
        elif freq == "MONTHLY":
            mi = s.month - 1 + period * step
            y, m = s.year + mi // 12, mi % 12 + 1
            if bymonth and m not in bymonth:
                cands = []
            elif byday:
                cands = sorted(d for k, w in byday for d in nth_weekdays(y, m, w, k))
                if bymday:
                    cands = [d for d in cands if d.day in bymday]
            else:
                last = (dt.date(y + (m == 12), m % 12 + 1, 1) - dt.timedelta(1)).day
                days = bymday or [s.day]
                cands = sorted(dt.date(y, m, d if d > 0 else last + d + 1) for d in days if 1 <= (d if d > 0 else last + d + 1) <= last)
        elif freq == "YEARLY":
            y = s.year + period * step
            months = bymonth or [s.month]
            cands = []
            for m in months:
                if byday:
                    cands += [d for k, w in byday for d in nth_weekdays(y, m, w, k)]
                else:
                    for d in bymday or [s.day]:
                        try:
                            cands.append(dt.date(y, m, d))
                        except ValueError:
                            pass
            cands.sort()
        else:
            yield s
            return
        if setpos and cands:
            cands = [cands[p - 1 if p > 0 else p] for p in setpos if -len(cands) <= p <= len(cands) and p != 0]
        for d in cands:
            occ = dt.datetime.combine(d, t)
            if occ < s:
                continue
            if until and occ > until:
                return
            if count is not None and made >= count:
                return
            made += 1
            if occ > end:
                return
            yield occ
        period += 1


def occurrences(evs, frm, to):
    moved = {}
    for e in evs:
        if "RECURRENCE-ID" in e and "UID" in e:
            moved[(e["UID"], e["RECURRENCE-ID"].timestamp())] = e
    found = []
    for e in evs:
        if "DTSTART" not in e or e.get("STATUS", "").upper() == "CANCELLED":
            continue
        start = e["DTSTART"]
        length = (e["DTEND"] - start) if "DTEND" in e else duration(e["DURATION"]) if "DURATION" in e else (dt.timedelta(days=1) if e.get("allDay") else dt.timedelta(0))
        if "RECURRENCE-ID" in e:
            starts = [start]
        elif "RRULE" in e:
            ex = {x.timestamp() for x in e["exdate"]}
            starts = []
            for occ in expand(start, e["RRULE"], to):
                o = occ.replace(tzinfo=start.tzinfo)
                if o.timestamp() in ex or (e.get("UID"), o.timestamp()) in moved:
                    continue
                starts.append(o)
        else:
            starts = [start]
        for o in starts:
            if o + length < frm or o > to:
                continue
            text = " ".join(e.get(k, "") for k in ("X-GOOGLE-CONFERENCE", "LOCATION", "URL", "DESCRIPTION"))
            j = JOIN.search(text)
            where = e.get("LOCATION", "")
            if re.match(r"^https?://", where):
                where = ""
            found.append({"title": e.get("SUMMARY", "").strip() or "Event", "start": int(o.timestamp() * 1000),
                          "end": int((o + length).timestamp() * 1000), "allDay": bool(e.get("allDay")),
                          "where": where.split("\n")[0][:80], "join": j.group(0) if j else "",
                          "free": e.get("TRANSP", "").upper() == "TRANSPARENT"})
    return found


# ---------------------------------------------------------------- commands
def cached(c, force=False):
    os.makedirs(CACHE, mode=0o700, exist_ok=True)
    p = os.path.join(CACHE, c["id"] + ".ics")
    if not force and os.path.exists(p) and time.time() - os.path.getmtime(p) < FRESH:
        with open(p, encoding="utf-8") as f:
            return f.read(), None
    try:
        text = fetch(c["url"])
        fd = os.open(p + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.replace(p + ".tmp", p)
        return text, None
    except Exception as e:
        if os.path.exists(p):           # offline: the last copy still has your events
            with open(p, encoding="utf-8") as f:
                return f.read(), why(e)
        return "", why(e)


def main():
    a = sys.argv[1:]
    cmd = a[0] if a else ""
    if cmd == "add":
        url = sys.stdin.readline().strip()
        if not url:
            return out({"ok": False, "error": "Paste the calendar's address first"})
        cals = load()
        if any(c["url"] == url for c in cals):
            return out({"ok": False, "error": "That calendar is already added"})
        try:
            text = fetch(url)
        except Exception as e:
            return out({"ok": False, "error": why(e)})
        evs, name = events_of(text)
        host = re.sub(r"^\w+://(?:www\.)?([^/]+).*", r"\1", url)
        c = {"id": uuid.uuid4().hex[:10], "name": name or ("Google Calendar" if "google.com" in host else "Outlook" if "outlook" in host or "office365" in host
                                                            else "iCloud" if "icloud.com" in host else "Calendar"), "url": url}
        save(cals + [c])
        cached(c, force=True)
        return out({"ok": True, "id": c["id"], "name": c["name"], "events": len(evs)})
    if cmd == "list":
        res = []
        for c in load():
            p = os.path.join(CACHE, c["id"] + ".ics")
            res.append({"id": c["id"], "name": c["name"], "checked": int(os.path.getmtime(p) * 1000) if os.path.exists(p) else 0,
                        "error": c.get("error", "")})
        return out(res)
    if cmd == "remove" and len(a) > 1:
        cals = load()
        save([c for c in cals if c["id"] != a[1]])
        try:
            os.remove(os.path.join(CACHE, a[1] + ".ics"))
        except OSError:
            pass
        return out({"ok": True})
    if cmd == "events":
        now = dt.datetime.now(LOCAL)
        frm = now.replace(hour=0, minute=0, second=0, microsecond=0)
        to = frm + dt.timedelta(days=8)
        cals, found, changed = load(), [], False
        for c in cals:
            text, err = cached(c, force="--refresh" in a)
            if (err or "") != c.get("error", ""):
                c["error"], changed = err or "", True
            if not text:
                continue
            try:
                evs, _ = events_of(text)
                for x in occurrences(evs, frm, to):
                    x["cal"] = c["name"]
                    found.append(x)
            except Exception as e:      # one broken calendar doesn't hide the others
                c["error"], changed = "Couldn't read this calendar (" + type(e).__name__ + ")", True
        if changed:
            save(cals)
        found.sort(key=lambda x: (x["start"], not x["allDay"]))
        return out(found)
    print(__doc__.strip())
    sys.exit(1)


if __name__ == "__main__":
    main()
