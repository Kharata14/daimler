#!/usr/bin/env python3
"""Your keyboard layouts, as Hyprland has them, for Settings and the island.

    keyboard.py   JSON {layouts: [{code, variant, name, native, short}], switch: "Alt + Shift" | "", active: "English (US)"}
"""
import json, re, subprocess

# the language in its own words (shown on the island when you switch); others keep their English name
NATIVE = {"ge": "ქართული", "ru": "Русский", "ua": "Українська", "by": "Беларуская", "de": "Deutsch", "fr": "Français",
          "es": "Español", "it": "Italiano", "pt": "Português", "br": "Português", "pl": "Polski", "cz": "Čeština",
          "tr": "Türkçe", "gr": "Ελληνικά", "am": "Հայերեն", "az": "Azərbaycan", "il": "עברית", "ara": "العربية",
          "ir": "فارسی", "jp": "日本語", "kr": "한국어", "cn": "中文", "th": "ไทย", "se": "Svenska", "no": "Norsk",
          "dk": "Dansk", "fi": "Suomi", "nl": "Nederlands", "hu": "Magyar", "ro": "Română", "bg": "Български",
          "rs": "Српски", "kz": "Қазақ", "in": "हिन्दी", "vn": "Tiếng Việt"}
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


def main():
    codes = [c.strip() for c in (opt("input:kb_layout") or "us").split(",")]
    variants = [v.strip() for v in opt("input:kb_variant").split(",")] if opt("input:kb_variant") else []
    known = names()
    out = []
    for i, c in enumerate(codes):
        v = variants[i] if i < len(variants) else ""
        name = known.get(f"{c}({v})") if v else None
        name = name or known.get(c, c.upper())
        out.append({"code": c, "variant": v, "name": name, "native": NATIVE.get(c, re.sub(r"\s*\(.*\)$", "", name)),
                    "short": c[:2].upper()})
    sw = ""
    for o in opt("input:kb_options").split(","):
        if o.startswith("grp:"):
            sw = SWITCH.get(o[4:], "")
    active = ""
    try:
        kbs = json.loads(subprocess.run(["hyprctl", "devices", "-j"], capture_output=True, text=True).stdout).get("keyboards", [])
        active = next((k["active_keymap"] for k in kbs if k.get("main")), kbs[0]["active_keymap"] if kbs else "")
    except (ValueError, KeyError, IndexError):
        pass
    print(json.dumps({"layouts": out, "switch": sw, "active": active}))


if __name__ == "__main__":
    main()
