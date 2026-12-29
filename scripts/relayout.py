#!/usr/bin/env python3
"""Typed with the keyboard in the wrong language (Super+Backspace): type it again in the other one.

    relayout.py go                 the selected text of the window in front: JSON {ok, layout} or {error}
    relayout.py convert [ACTIVE]   stdin -> JSON {text, to} (for tests; ACTIVE: the layout in use, 0, 1…)

What each key gives in each of your layouts comes from xkb itself (libxkbcommon), so it works for any
two layouts. The selected text is taken with Ctrl+C and put back with Ctrl+V; what you had copied is on
the clipboard again afterwards. Nothing is kept and nothing leaves this computer.
"""
import ctypes, json, os, re, subprocess, sys, time

TERMINALS = re.compile(r"foot|kitty|alacritty|wezterm|konsole|terminal|kgx|ghostty|xterm|tilix|terminator|yakuake|guake", re.I)
SECRET = "x-kde-passwordManagerHint"          # what password managers put next to a copied password
LIMIT = 20000


def hypr(*a):
    try:
        return json.loads(subprocess.run(["hyprctl", *a, "-j"], capture_output=True, text=True, timeout=4).stdout)
    except (ValueError, OSError, subprocess.TimeoutExpired):
        return {}


def option(name):
    v = str(hypr("getoption", name).get("str", "") or "")
    return "" if v == "[[EMPTY]]" else v


class Names(ctypes.Structure):
    _fields_ = [(n, ctypes.c_char_p) for n in ("rules", "model", "layout", "variant", "options")]


def tables(layouts, variants):
    """For each layout: {character: (key, level)} and {(key, level): character}"""
    x = ctypes.CDLL("libxkbcommon.so.0")
    x.xkb_context_new.restype = x.xkb_keymap_new_from_names.restype = ctypes.c_void_p
    x.xkb_context_new.argtypes = [ctypes.c_int]
    x.xkb_keymap_new_from_names.argtypes = [ctypes.c_void_p, ctypes.POINTER(Names), ctypes.c_int]
    x.xkb_keymap_key_get_syms_by_level.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32,
                                                   ctypes.POINTER(ctypes.POINTER(ctypes.c_uint32))]
    x.xkb_keysym_to_utf32.argtypes = [ctypes.c_uint32]
    x.xkb_keysym_to_utf32.restype = ctypes.c_uint32
    out = []
    ctx = x.xkb_context_new(0)
    for i, l in enumerate(layouts):               # one at a time: a keymap holds four at most
        v = variants[i] if i < len(variants) else ""
        km = x.xkb_keymap_new_from_names(ctx, ctypes.byref(Names(b"evdev", b"pc105", l.encode(), v.encode(), b"")), 0)
        to, of = {}, {}
        if km:
            for level in range(4):
                for key in [*range(10, 22), *range(24, 36), *range(38, 50), 51, *range(52, 62), 94]:   # the letter and number keys
                    syms = ctypes.POINTER(ctypes.c_uint32)()
                    if x.xkb_keymap_key_get_syms_by_level(km, key, 0, level, ctypes.byref(syms)) != 1:
                        continue
                    c = x.xkb_keysym_to_utf32(syms[0])
                    if c > 32 and c != 127:
                        of[(key, level)] = chr(c)
                        to.setdefault(chr(c), (key, level))
        out.append((to, of))
    return out


def convert(text, layouts, variants, active):
    """(new text, the layout it's in now), or None if there's nothing to change"""
    if len(layouts) < 2:
        return None
    t = tables(layouts, variants)
    letters = [c for c in text if c.isalpha()]
    known = [sum(c in to for c in letters) for to, _ in t]
    best = max(known)
    # the layout it was typed with: the one that has its letters; if several do, the one in use
    src = active if 0 <= active < len(t) and known[active] == best else known.index(best)
    dst = active if 0 <= active < len(t) and active != src else (src + 1) % len(t)
    to, of = t[src][0], t[dst][1]
    new = "".join(of.get(to[c], c) if c in to else c for c in text)
    return (new, dst) if new != text else None


def setup():
    layouts = [c.strip() for c in (option("input:kb_layout") or "us").split(",") if c.strip()]
    variants = [v.strip() for v in option("input:kb_variant").split(",")]
    active = next((k.get("active_layout_index", 0) for k in hypr("devices").get("keyboards", []) if k.get("main")), 0)
    return layouts, variants, active


def paste(mime=None):
    r = subprocess.run(["wl-paste", "-n", *(["-t", mime] if mime else [])], capture_output=True, timeout=5)
    return r.stdout if r.returncode == 0 else None


def copy(data, mime=None, secret=False):
    subprocess.run(["wl-copy", *(["--sensitive"] if secret else []), *(["-t", mime] if mime else [])], input=data, timeout=5,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def keep():
    """What's on the clipboard now, to put back later: (data, type, was it a password)"""
    types = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True, timeout=5).stdout.split("\n")
    pick = next((w for w in ("text/uri-list", "image/png", "text/plain;charset=utf-8", "text/plain", "UTF8_STRING") if w in types), None) \
        or next((w for w in types if "/" in w), None)
    if not pick:
        return None
    data = paste(pick)
    return (data, "text/plain;charset=utf-8" if pick == "UTF8_STRING" else pick, SECRET in types) if data is not None else None


def press(key):
    subprocess.run(["wtype", "-M", "ctrl", "-k", key, "-m", "ctrl"], timeout=5, stderr=subprocess.DEVNULL)


def go():
    w = hypr("activewindow")
    if not w.get("address"):
        return {"error": "Select the text first"}
    if TERMINALS.search(w.get("class") or w.get("initialClass") or ""):
        return {"error": "Not in terminals: Ctrl+C means something else there"}
    layouts, variants, active = setup()
    if len(layouts) < 2:
        return {"error": "You have one keyboard language (Settings › Keyboard)"}
    old = keep()
    mark = b"daimler-retype-%d" % time.time_ns()
    copy(mark, secret=True)
    try:
        press("c")
        got = mark
        for _ in range(16):
            time.sleep(0.05)
            got = paste("text/plain;charset=utf-8") or paste("text/plain") or mark
            if got != mark:
                break
        if got == mark:
            return {"error": "Select the text first"}
        text = got.decode("utf-8", "replace")
        if text.endswith("\n"):                   # code editors copy the whole line when nothing is selected
            sel = subprocess.run(["wl-paste", "-n", "-p"], capture_output=True, timeout=5).stdout.decode("utf-8", "replace")
            if sel != text:
                return {"error": "Select the text first"}
        if len(text) > LIMIT:
            return {"error": "That's a lot of text; select less"}
        r = convert(text, layouts, variants, active)
        if not r:
            return {"error": "Nothing to change in it"}
        if (hypr("activewindow") or {}).get("address") != w["address"]:
            return {"error": "The window changed; try again"}
        copy(r[0].encode(), secret=True)
        time.sleep(0.05)
        press("v")
        time.sleep(0.5)                           # the app reads the clipboard now; then it's yours again
        subprocess.run(["hyprctl", "switchxkblayout", "all", str(r[1])], capture_output=True, timeout=4)
        return {"ok": True, "layout": r[1]}
    finally:
        if old:
            copy(old[0], old[1], old[2])
        else:
            subprocess.run(["wl-copy", "--clear"], timeout=5)
            guard = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "daimler-clipguard")
            if os.path.exists(guard):             # (clipguard.sh would clear "a password" that was only ours)
                with open(guard, "w") as f:
                    f.write("retype\n")


if __name__ == "__main__":
    a = sys.argv[1:]
    if a == ["go"]:
        try:
            print(json.dumps(go()))
        except (OSError, subprocess.TimeoutExpired) as e:
            print(json.dumps({"error": "It didn't work: " + type(e).__name__}))
    elif a[:1] == ["convert"]:
        L, V, A = setup()
        if len(a) > 2:
            L, V = a[2].split(","), []
        r = convert(sys.stdin.read(), L, V, int(a[1]) if len(a) > 1 else A)
        print(json.dumps({"text": r[0], "to": r[1]} if r else {"text": None}, ensure_ascii=False))
    else:
        print(__doc__.strip())
        sys.exit(2)
