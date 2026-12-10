#!/usr/bin/env python3
"""Instant commands: everyday requests done right away, no AI, no network, no quota.

    instant.py "volume 50"            do it; prints the answer, flashes the island, exit 0
    instant.py --check "wifi off"     only say what it would do (JSON), exit 0 / 3
    exit 3 = not an instant command (the caller hands it to Atlas)

English and Georgian. Covers: timers, volume, brightness, Wi-Fi, Bluetooth, dark mode,
night light, do not disturb, keep awake, music, screenshot, lock, panels, opening apps.
"""
import configparser
import glob
import json
import os
import re
import shutil
import subprocess
import sys

QS = shutil.which("qs") or "qs"
HOME = os.path.expanduser("~")


def sh(*cmd: str, timeout: float = 4) -> str:
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def daimler(*args: str) -> str:
    return sh(QS, "-c", "daimler", "ipc", "call", *args)


# ------------------------------------------------------------------ words
ON = r"(?:turn on|switch on|enable|on|ჩართე|ჩართო|ჩართვა|აანთე)"
OFF = r"(?:turn off|switch off|disable|off|გამორთე|გამორთო|გათიშე|გამორთვა|ჩააქრე)"
UP = r"(?:up|louder|raise|increase|more|აუწიე|აწიე|მოუმატე|გაზარდე)"
DOWN = r"(?:down|quieter|lower|decrease|less|დაუწიე|დაწიე|დაუკელი|შეამცირე)"
NUM = r"(\d{1,3})\s*%?"

UNITS = [(r"h|hr|hrs|hours?|სთ|საათ\w*", "h"), (r"m|min|mins|minutes?|წთ|წუთ\w*", "m"), (r"s|sec|secs|seconds?|წმ|წამ\w*", "s")]
DUR = re.compile(r"(\d+(?:[.,]\d+)?)\s*(" + "|".join(u for u, _ in UNITS) + r")(?![a-z])")


def switch(t: str) -> str:
    if re.search(rf"(^|\s){OFF}($|\s)", t):
        return "off"
    if re.search(rf"(^|\s){ON}($|\s)", t):
        return "on"
    return "toggle"


def has(t: str, words: str) -> bool:
    return re.search(rf"(^|\s)(?:{words})($|\s)", t) is not None


# ------------------------------------------------------------------ actions
# each returns (icon, title, sub, run) or None; run() does it and may return a better title

def focus(t: str):
    """focus 25 / focus session 50 min / ფოკუსი 30: a timer that also holds notifications."""
    if not has(t, r"focus|ფოკუს\w*"):
        return None
    m = re.search(r"(\d{1,3})", t)
    n = int(m.group(1)) if m else 25
    return ("center_focus_strong", f"Focus {n} min", "Notifications wait until it ends",
            lambda: daimler("timer", "focus", str(n)))


def follow(t: str):
    """follow arsenal / unfollow arsenal: live scores on the island."""
    m = re.match(r"^(un)?follow\s+(.{2,40})$", t.strip())
    if not m:
        return None
    team = m.group(2).strip()
    if m.group(1):
        return ("sports_score", f"Stop following {team}", "No more scores on the island", lambda: daimler("follow", "remove", team))
    return ("sports_score", f"Follow {team}", "Kick-off, goals and the result on the island", lambda: daimler("follow", "add", team))


def note_raw(text: str):
    m = re.match(r"^\s*(?:note|შენიშვნა|ჩანიშნე)[:\s]+(.{1,500})$", text, re.S | re.I)
    if not m:
        return None
    body = m.group(1).strip()
    return ("sticky_note_2", "Note: " + body[:40], "Kept on the island's shelf", lambda: daimler("shelf", "note", body))


def note(t: str):
    """note buy milk / შენიშვნა …: a sticky note on the island's shelf."""
    m = re.match(r"^(?:note|შენიშვნა|ჩანიშნე)[:\s]+(.{1,500})$", t.strip(), re.S)
    if not m:
        return None
    text = m.group(1).strip()
    return ("sticky_note_2", "Note: " + text[:40], "Kept on the island's shelf", lambda: daimler("shelf", "note", text))


def timer(t: str):
    if not has(t, r"timer|ტაიმერ\w*|remind me in|შემახსენე"):
        return None
    parts = DUR.findall(t)
    if not parts:
        bare = re.search(r"(^|\s)(\d+(?:[.,]\d+)?)($|\s)", t)
        if not bare:
            return None
        parts = [(bare.group(2), "m")]
    spec = ""
    for n, u in parts:
        unit = next(code for pat, code in UNITS if re.fullmatch(pat, u))
        spec += n.replace(",", ".") + unit
    rest = DUR.sub(" ", t)
    rest = re.sub(r"(^|\s)(?:set|start|a|an|the|for|of|timer|ტაიმერ\w*|დააყენე|ჩართე|დამიყენე|remind me in|შემახსენე|\d+)(?=$|\s)", " ", rest)
    label = " ".join(rest.split())[:40]
    return ("timer", "Timer " + spec, label or "Started",
            lambda: daimler("timer", "start", spec, label))


def volume(t: str):
    if has(t, r"unmute|ხმა ჩართე|ხმა დააბრუნე"):
        return ("volume_up", "Sound on", "", lambda: sh("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"))
    if has(t, r"mute|ჩაახშე|გააჩუმე|ხმა გამორთე|ხმა გათიშე"):
        return ("volume_off", "Muted", "", lambda: sh("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "1"))
    if not has(t, r"volume|sound|ხმა|ხმას|ხმის|louder|quieter"):
        return None
    m = re.search(NUM, t)
    if m:
        v = min(100, int(m.group(1)))
        return ("volume_up", f"Volume {v}%", "", lambda: (sh("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"),
                                                         sh("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{v}%")))
    step = "+" if has(t, UP) else "-" if has(t, DOWN) else ""
    if not step:
        return None

    def run():
        sh("wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "10%" + step)
        v = re.search(r"([\d.]+)", sh("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"))
        return f"Volume {round(float(v.group(1)) * 100)}%" if v else None
    return ("volume_up" if step == "+" else "volume_down", "Volume " + ("up" if step == "+" else "down"), "", run)


def brightness(t: str):
    if not has(t, r"brightness|bright|brighter|dimmer|dim|screen|სიკაშკაშე|სიკაშკაშეს|ეკრანი|ეკრანის"):
        return None
    m = re.search(NUM, t)
    if m:
        v = max(1, min(100, int(m.group(1))))
        return ("brightness_6", f"Brightness {v}%", "", lambda: sh("brightnessctl", "-q", "set", f"{v}%"))
    up = has(t, UP + r"|brighter")
    down = has(t, DOWN + r"|dimmer|dim")
    if not (up or down):
        return None

    def run():
        sh("brightnessctl", "-q", "set", "10%+" if up else "10%-")
        cur, mx = sh("brightnessctl", "get"), sh("brightnessctl", "max")
        return f"Brightness {round(int(cur) * 100 / int(mx))}%" if cur.isdigit() and mx.isdigit() and int(mx) else None
    return ("brightness_6", "Brightness " + ("up" if up else "down"), "", run)


def toggles(t: str):
    s = switch(t)
    if s == "toggle":   # a bare "wifi" / "dark mode" is someone looking for it, not asking to flip it
        if not has(t, r"toggle|switch|გადართე"):
            return None
    word = {"on": " on", "off": " off", "toggle": ""}[s]
    if has(t, r"wi-?fi|wireless|ვაიფაი|ვაი-ფაი|ვაიფაის|ინტერნეტი|ინტერნეტს"):
        def run():
            st = s if s != "toggle" else ("off" if sh("nmcli", "radio", "wifi") == "enabled" else "on")
            sh("nmcli", "radio", "wifi", st)
            return "Wi-Fi " + st
        return ("wifi", "Wi-Fi" + word, "", run)
    if has(t, r"bluetooth|bt|ბლუთუზი|ბლუთუსი|ბლუთუზს|ბლუთუთი"):
        def run():
            st = s if s != "toggle" else ("off" if "Powered: yes" in sh("bluetoothctl", "show") else "on")
            sh("bluetoothctl", "power", st)
            return "Bluetooth " + st
        return ("bluetooth", "Bluetooth" + word, "", run)
    for keys, name, icon, title in (
        (r"dark mode|dark theme|ბნელი რეჟიმი|მუქი რეჟიმი|მუქი თემა|ბნელი თემა", "dark", "dark_mode", "Dark mode"),
        (r"night light|night mode|night shift|ღამის რეჟიმი|ღამის განათება|ღამის შუქი", "night", "nightlight", "Night light"),
        (r"work mode|work focus|სამუშაო რეჟიმი", "work", "work", "Work focus"),
        (r"sleep mode|sleep focus|ძილის რეჟიმი", "sleep", "bedtime", "Sleep focus"),
        (r"do not disturb|dnd|focus|don'?t disturb|არ შემაწუხო|შეტყობინებები", "dnd", "do_not_disturb_on", "Do not disturb"),
        (r"keep awake|stay awake|caffeine|ნუ დაიძინებ|ნუ ჩაქრები", "awake", "coffee", "Keep awake"),
    ):
        if has(t, keys):
            v = s
            if name == "dnd" and has(t, r"შეტყობინებები"):   # "notifications off" = do not disturb on
                v = {"on": "off", "off": "on"}.get(s, s)
            return (icon, title + {"on": " on", "off": " off"}.get(v, ""), "",
                    lambda: daimler("desktop", "set", name, v))
    if has(t, r"light mode|light theme|ნათელი რეჟიმი|ღია რეჟიმი|ღია თემა|ნათელი თემა"):
        return ("light_mode", "Light mode", "", lambda: daimler("desktop", "set", "dark", "off"))
    return None


def media(t: str):
    for keys, cmd, icon, title in (
        (r"next|skip|next song|შემდეგი|გადართე|გამოტოვე", "next", "skip_next", "Next"),
        (r"previous|prev|last song|go back|წინა|უკან", "previous", "skip_previous", "Previous"),
        (r"pause|stop music|stop the music|პაუზა|გააჩერე|შეაჩერე|დააპაუზე", "pause", "pause", "Paused"),
        (r"play|resume|play music|continue|გააგრძელე|ჩართე მუსიკა|მუსიკა ჩართე|დაუკარი", "play", "play_arrow", "Playing"),
    ):
        if re.fullmatch(rf"(?:{keys})(?: (?:music|song|track|it|the music|მუსიკა|სიმღერა|სიმღერას))?", t):
            return (icon, title, "", lambda: sh("playerctl", cmd))
    return None


def desktop_actions(t: str):
    if re.fullmatch(r"(?:take (?:a )?)?(?:screenshot|screen shot)|სქრინშოტი|სქრინი|გადაიღე ეკრანი|ეკრანის სურათი", t):
        return ("screenshot_region", "Screenshot", "", lambda: daimler("desktop", "run", "screenshot"))
    if re.fullmatch(r"lock|lock (?:the )?(?:screen|computer|pc)|დაბლოკე|ჩაკეტე|დაბლოკე ეკრანი|ჩაკეტე კომპიუტერი", t):
        return ("lock", "Locked", "", lambda: daimler("desktop", "run", "lock"))
    for keys, what, icon, title in (
        (r"(?:open |show )?(?:wi-?fi|network) (?:settings|menu|list)|ვაიფაის პარამეტრები", "wifi", "wifi", "Wi-Fi"),
        (r"(?:open |show )?bluetooth (?:settings|menu|devices)|ბლუთუზის პარამეტრები", "bluetooth", "bluetooth", "Bluetooth"),
        (r"(?:open |show )?(?:sound|audio) (?:settings|menu|output)|ხმის პარამეტრები", "sound", "volume_up", "Sound"),
        (r"(?:open |show )?(?:clipboard|clipboard history)|ბუფერი", "clipboard", "content_paste", "Clipboard"),
        (r"(?:open |show )?(?:emoji|emojis|emoji picker)|ემოჯი|სმაილები", "emoji", "mood", "Emoji"),
        (r"(?:open |show )?(?:power menu|shutdown menu)|გამორთვის მენიუ", "power", "power_settings_new", "Power"),
        (r"(?:open |show )?(?:control center|quick settings)|მართვის ცენტრი", "cc", "tune", "Control Center"),
        (r"(?:show )?(?:shortcuts|keybinds|keyboard shortcuts)|მალსახმობები", "keys", "keyboard", "Shortcuts"),
    ):
        if re.fullmatch(keys, t):
            return (icon, title, "", lambda: daimler("desktop", "open", what))
    return None


def apps() -> list[tuple[str, str, str]]:
    """(desktop id, name, generic name) of every visible app."""
    dirs = [os.path.join(HOME, ".local/share/applications"), "/usr/share/applications",
            os.path.join(HOME, ".local/share/flatpak/exports/share/applications"), "/var/lib/flatpak/exports/share/applications"]
    out, seen = [], set()
    for d in dirs:
        for f in sorted(glob.glob(d + "/*.desktop")):
            did = os.path.basename(f)[:-8]
            if did in seen:
                continue
            seen.add(did)
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                cp.read(f, encoding="utf-8")
                e = cp["Desktop Entry"]
            except (configparser.Error, KeyError, UnicodeDecodeError):
                continue
            if e.get("NoDisplay", "").lower() == "true" or e.get("Hidden", "").lower() == "true" or e.get("Type") != "Application":
                continue
            out.append((did, e.get("Name", did), e.get("GenericName", "")))
    return out


def open_app(t: str):
    m = re.fullmatch(r"(?:open|launch|start|run|გახსენი|ჩართე|გაუშვი)\s+(.+?)(?:\s+(?:app|application|აპი|აპლიკაცია))?", t)
    if not m:
        return None
    want = m.group(1).strip()
    best, rank = None, 0
    for did, name, gen in apps():
        n = name.lower()
        r = 5 if n == want else 4 if did.lower().split(".")[-1] == want else 3 if n.startswith(want) else \
            2 if re.search(rf"\b{re.escape(want)}", n) else 1 if want in gen.lower() and len(want) > 3 else 0
        if r > rank:
            best, rank = (did, name), r
    if not best:
        return None
    did, name = best
    return ("open_in_new", "Open " + name, "", lambda: subprocess.Popen(
        ["gtk-launch", did], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True))


MATCHERS = [note, focus, follow, timer, desktop_actions, volume, brightness, toggles, media, open_app]


def normalize(text: str) -> str:
    t = text.strip().lower()
    t = re.sub(r"^(?:hey\s+)?(?:atlas|ატლას[იო]?)[\s,:!]+", "", t)
    t = re.sub(r"[!?.…,;]+", " ", t)
    t = re.sub(r"(^|\s)(?:please|pls|can you|could you|გთხოვ|თუ შეიძლება|მინდა|now|ახლა)(?=$|\s)", " ", t)
    t = re.sub(r"(^|\s)(?:the|my)(?=\s)", " ", t)
    return " ".join(t.split())


def match(text: str):
    raw = note_raw(text)   # a note keeps your exact words (no lower-casing, any length)
    if raw:
        return raw
    t = normalize(text)
    if not t or len(t) > 80:
        return None
    for fn in MATCHERS:
        hit = fn(t)
        if hit:
            return hit
    return None


def log_chat(asked: str, answer: str) -> None:
    import time
    path = os.path.join(HOME, ".local/state/atlas/chat.jsonl")
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
        with os.fdopen(fd, "a", encoding="utf-8") as f:
            for who, text in (("you", asked), ("atlas", answer)):
                f.write(json.dumps({"t": round(time.time(), 1), "who": who, "text": text, "via": "instant"}, ensure_ascii=False) + "\n")
    except OSError:
        pass


def main() -> None:
    args = sys.argv[1:]
    check = bool(args) and args[0] == "--check"
    if check:
        args = args[1:]
    hit = match(" ".join(args))
    if not hit:
        sys.exit(3)
    icon, title, sub, run = hit
    if check:
        print(json.dumps({"icon": icon, "name": title, "sub": sub}))
        return
    better = run()
    if isinstance(better, str) and better:
        title = better
    if os.environ.get("INSTANT_QUIET") != "1":
        daimler("activity", "flash", icon, title, sub)
    if os.environ.get("INSTANT_LOG") == "1":     # asked through Atlas: keep it in his chat history
        log_chat(" ".join(args), title + (" · " + sub if sub else ""))
    print(title + (" · " + sub if sub else ""))


if __name__ == "__main__":
    main()
