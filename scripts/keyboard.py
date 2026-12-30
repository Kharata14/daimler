#!/usr/bin/env python3
"""Your keyboard layouts, as Hyprland has them, for Settings and the island.

    keyboard.py         JSON {layouts: [{code, variant, name, native, short, latin}], switch: "Alt + Shift" | "",
                        grp: "alt_shift_toggle" | "", active: "English (US)"}
    keyboard.py all     JSON [{code, variant, name, native, ime}]: every language there is, to add one
    keyboard.py set     stdin {"layouts": [[code, variant], …], "grp": "alt_shift_toggle"} -> the same as above
                        + {ok, error, map: {old place: new place}}

`set` remembers it in ~/.config/hypr/custom/daimler-settings.lua (scripts/hyprset.py) and uses it right away;
your own config files are never edited. A language with Latin letters always stays, and comes first:
shortcuts (Super+Q…) and most passwords need one. Hyprland takes four languages at most.
"""
import json, os, re, subprocess, sys

sys.dont_write_bytecode = True
sys.path.append(os.path.dirname(os.path.abspath(__file__)))     # (at the end: scripts/calendar.py isn't Python's)

# the language in its own words (shown on the island when you switch); others keep their English name
NATIVE = {"ge": "ქართული", "ru": "Русский", "ua": "Українська", "by": "Беларуская", "de": "Deutsch", "fr": "Français",
          "es": "Español", "it": "Italiano", "pt": "Português", "br": "Português", "pl": "Polski", "cz": "Čeština",
          "tr": "Türkçe", "gr": "Ελληνικά", "am": "Հայերեն", "az": "Azərbaycan", "il": "עברית", "ara": "العربية",
          "ir": "فارسی", "jp": "日本語", "kr": "한국어", "cn": "中文", "th": "ไทย", "se": "Svenska", "no": "Norsk",
          "dk": "Dansk", "fi": "Suomi", "nl": "Nederlands", "hu": "Magyar", "ro": "Română", "bg": "Български",
          "rs": "Српски", "kz": "Қазақ", "in": "हिन्दी", "vn": "Tiếng Việt",
          "ee": "Eesti", "lv": "Latviešu", "lt": "Lietuvių", "sk": "Slovenčina", "si": "Slovenščina", "hr": "Hrvatski",
          "ba": "Bosanski", "mk": "Македонски", "al": "Shqip", "is": "Íslenska", "latam": "Español", "mn": "Монгол",
          "uz": "Oʻzbek", "kg": "Кыргызча", "tj": "Тоҷикӣ", "bd": "বাংলা", "pk": "اردو", "tw": "中文", "et": "አማርኛ",
          "id": "Indonesia", "my": "Melayu", "ie": "Gaeilge", "mt": "Malti", "np": "नेपाली", "lk": "සිංහල", "kh": "ខ្មែរ", "la": "ລາວ"}
IME = ("cn", "jp", "kr", "tw")            # the keys alone don't write these: they need an input program too
MOST = 4
SWITCH = {"alt_shift_toggle": "Alt + Shift", "ctrl_shift_toggle": "Ctrl + Shift", "win_space_toggle": "Super + Space",
          "alt_space_toggle": "Alt + Space", "ctrl_space_toggle": "Ctrl + Space", "caps_toggle": "Caps Lock",
          "shifts_toggle": "both Shift keys", "alt_caps_toggle": "Alt + Caps Lock", "lwin_toggle": "Left Super",
          "menu_toggle": "the Menu key", "ctrl_alt_toggle": "Ctrl + Alt"}


def opt(name):
    out = subprocess.run(["hyprctl", "getoption", name, "-j"], capture_output=True, text=True).stdout
    try:
        v = str(json.loads(out).get("str", ""))
        return "" if v == "[[EMPTY]]" else v
    except ValueError:
        return ""


def names():
    """English names of layouts and variants from xkb's list."""
    found = {}
    try:
        section = ""
        for line in open("/usr/share/X11/xkb/rules/base.lst", encoding="utf-8"):
            if line.startswith("!"):
                section = line[1:].strip()
                continue
            m = re.match(r"\s+(\S+)\s+(?:(\S+): )?(.+)$", line)
            if m and section == "layout":
                found[m.group(1)] = m.group(3).strip()
            elif m and section == "variant":
                found[f"{m.group(2)}({m.group(1)})"] = m.group(3).strip()
    except OSError:
        pass
    return found


def native(code, name):
    return NATIVE.get(code, re.sub(r"\s*\(.*\)$", "", name))


def latin(layouts):
    """[bool]: does it write a-z without holding anything"""
    try:
        from relayout import tables
        t = tables([c for c, _ in layouts], [v for _, v in layouts])
        return [all(to.get(ch, (0, 9))[1] == 0 for ch in "abcdefghijklmnopqrstuvwxyz") for to, _ in t]
    except Exception:
        return [c == "us" for c, _ in layouts]


def compiles(layouts, options):
    try:
        import ctypes
        from relayout import Names
        x = ctypes.CDLL("libxkbcommon.so.0")
        x.xkb_context_new.restype = x.xkb_keymap_new_from_names.restype = ctypes.c_void_p
        x.xkb_context_new.argtypes = [ctypes.c_int]
        x.xkb_keymap_new_from_names.argtypes = [ctypes.c_void_p, ctypes.POINTER(Names), ctypes.c_int]
        return bool(x.xkb_keymap_new_from_names(x.xkb_context_new(0), ctypes.byref(Names(
            b"evdev", b"pc105", ",".join(c for c, _ in layouts).encode(), ",".join(v for _, v in layouts).encode(), options.encode())), 0))
    except OSError:
        return True


def current():
    codes = [c.strip() for c in (opt("input:kb_layout") or "us").split(",") if c.strip()]
    variants = [v.strip() for v in opt("input:kb_variant").split(",")]
    return [(c, variants[i] if i < len(variants) else "") for i, c in enumerate(codes)]


def in_use():
    """(name, place) of the language in use"""
    try:
        kbs = json.loads(subprocess.run(["hyprctl", "devices", "-j"], capture_output=True, text=True).stdout).get("keyboards", [])
        k = next((k for k in kbs if k.get("main")), kbs[0] if kbs else {})
        return k.get("active_keymap", ""), k.get("active_layout_index", 0)
    except ValueError:
        return "", 0


def info():
    now, known, out = current(), names(), []
    for (c, v), la in zip(now, latin(now)):
        name = (known.get(f"{c}({v})") if v else None) or known.get(c, c.upper())
        out.append({"code": c, "variant": v, "name": name, "native": native(c, name), "short": c[:2].upper(), "latin": la})
    grp = next((o[4:] for o in opt("input:kb_options").split(",") if o.startswith("grp:")), "")
    return {"layouts": out, "switch": SWITCH.get(grp, ""), "grp": grp, "active": in_use()[0]}


def every():
    out = []
    for key, name in names().items():
        m = re.match(r"([^()]+)(?:\(|$)", key)
        v = re.match(r"(.+)\(([^()]+)\)$", key)
        code, variant = (v.group(2), v.group(1)) if v else (m.group(1), "")
        if code != "custom":
            out.append({"code": code, "variant": variant, "name": name, "native": native(code, name), "ime": code in IME})
    return sorted(out, key=lambda o: (o["variant"] != "", o["name"]))


def change(req):
    import hyprset
    known, was = names(), current()
    new = []
    for l in req.get("layouts") or []:
        c, v = str(l[0]), str(l[1] or "")
        if (f"{c}({v})" if v else c) not in known and (c, v) not in was:
            return {"error": "That language isn't there"}
        if (c, v) not in new:
            new.append((c, v))
    if not new:
        return {"error": "Keep at least one language"}
    if len(new) > MOST:
        return {"error": f"{MOST} languages at most. Remove one first"}
    la = latin(new)
    if not any(la):
        return {"error": "Keep one with Latin letters: shortcuts and passwords need it"}
    if not la[0]:
        new.insert(0, new.pop(la.index(True)))
    options = [o for o in opt("input:kb_options").split(",") if o]
    grp = req.get("grp") or next((o[4:] for o in options if o.startswith("grp:")), "") or "alt_shift_toggle"
    if grp not in SWITCH:
        return {"error": "Those keys can't switch languages"}
    mine = [o for o in options if o.startswith("grp:")]
    if [o[4:] for o in mine] != [grp]:
        options = [o for o in options if not o.startswith("grp:")] + ([f"grp:{grp}"] if len(new) > 1 or mine else [])
    if not compiles(new, ",".join(options)):
        return {"error": "These don't work together"}
    at = in_use()[1]
    part = {"input:kb_layout": ",".join(c for c, _ in new), "input:kb_variant": ",".join(v for _, v in new) if any(v for _, v in new) else "",
            "input:kb_options": ",".join(options)}
    out = hyprset.hyprctl("eval", hyprset.lua_table(part)).strip()
    if out != "ok":
        hyprset.hyprctl("reload")                    # as it was
        return {"error": "Hyprland didn't take it"}
    state = hyprset.load()
    state.update(part)
    hyprset.save(state)
    if at < len(was):                                # stay in the language you were in
        hyprset.hyprctl("switchxkblayout", "all", str(new.index(was[at]) if was[at] in new else 0))
    return {"ok": True, "map": {str(i): new.index(l) for i, l in enumerate(was) if l in new}}


def main():
    a = sys.argv[1:2]
    if a == ["all"]:
        print(json.dumps(every()))
    elif a == ["set"]:
        r = change(json.load(sys.stdin))
        print(json.dumps({**info(), **r}))
    else:
        print(json.dumps(info()))


if __name__ == "__main__":
    main()
