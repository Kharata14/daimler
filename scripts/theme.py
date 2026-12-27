#!/usr/bin/env python3
"""Daimler's wallpaper and colours: one wallpaper drives the accent of the desktop, GTK apps,
the terminal and window borders. Needs matugen (for the Material colour maths).

    theme.py wallpaper <image>   use this wallpaper (and recolour everything from it)
    theme.py random              a random wallpaper (yours and Daimler's)
    theme.py list                the wallpapers Settings shows, as JSON
    theme.py pick                choose an image in a file dialog
    theme.py mode light|dark     switch light / dark (apps follow too)
    theme.py apply               recolour from the saved wallpaper again
    theme.py init                first run: pick a wallpaper, make the colours
    theme.py accent <how>        where the accent comes from: wallpaper (its main colour), wallpaper:N
                                 (its Nth colour, 0-3), or a colour of your own, #rrggbb
    theme.py pickcolor           pick the accent from anything on screen (hyprpicker)
    theme.py style <style>       auto, soft, vivid, playful, muted or grey
    theme.py sources             JSON: the wallpaper's own colours, to choose from (remembered)
    theme.py look <key> <value>  island black|tinted, glass clear|normal|solid (no recolouring)

Wallpapers: yours in ~/Pictures/Wallpapers, Daimler's in ~/.local/share/wallpapers/Daimler.
name-dark.jpg / name-light.jpg pairs follow light and dark mode.

Saved: ~/.local/state/quickshell/daimler-theme.json (wallpaper, mode, accent, style, island, glass)
Made:  ~/.local/state/quickshell/daimler-colors/ (colors.json for the desktop, hyprland.lua,
       kitty.conf, sequences.txt for other terminals) and ~/.config/gtk-{3,4}.0/gtk.css
"""
import colorsys, glob, json, os, random, re, subprocess, sys, tempfile

HOME = os.path.expanduser("~")
STATE = os.path.join((os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state"), "quickshell")
CONF = (os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config")
SAVED = os.path.join(STATE, "daimler-theme.json")
OUT = os.path.join(STATE, "daimler-colors")
IMAGES = (".jpg", ".jpeg", ".png", ".webp", ".bmp", ".jxl", ".avif")
DATA = (os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share")
DAIMLER_WALLS = os.path.join(DATA, "wallpapers", "Daimler")
FIRST = "fuji-sunset.jpg"   # what a new install starts with


def run(*cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=kw.pop("timeout", 30), **kw)


def load():
    try:
        with open(SAVED) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save(d):
    os.makedirs(STATE, exist_ok=True)
    write(SAVED, json.dumps(d, indent=1))


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def system_mode():
    out = run("gsettings", "get", "org.gnome.desktop.interface", "color-scheme").stdout
    return "light" if "light" in out else "dark"


def notify(title, body=""):
    subprocess.Popen(["notify-send", "-a", "Daimler", title, body],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def pictures():
    return run("xdg-user-dir", "PICTURES").stdout.strip() or HOME + "/Pictures"


def wallpaper_dirs():
    """Yours first, then Daimler's. (~/Wallpapers still counts if you keep one.)"""
    return [d for d in (pictures() + "/Wallpapers", HOME + "/Wallpapers", DAIMLER_WALLS) if os.path.isdir(d)]


def pair_key(path):
    stem, ext = os.path.splitext(path)
    for suffix in ("-dark", "-light"):
        if stem.endswith(suffix):
            return stem[: -len(suffix)] + ext
    return path


def wallpapers(mode=None):
    """Every wallpaper once (a dark/light pair counts as one, shown in the current mode)."""
    mode = mode or load().get("mode") or system_mode()
    seen, out = set(), []
    for d in wallpaper_dirs():
        for p in sorted(glob.glob(d + "/*")):
            if not p.lower().endswith(IMAGES) or pair_key(p) in seen:
                continue
            seen.add(pair_key(p))
            out.append(variant(p, mode))
    return out


# --- colour maths --------------------------------------------------------------------------------

def colorfulness(path):
    """How colourful a picture is (Hasler & Süsstrunk). Grey-ish pictures get a calmer palette."""
    try:
        from PIL import Image
        im = Image.open(path).convert("RGB")
        im.thumbnail((128, 128))
        px = list(getattr(im, "get_flattened_data", im.getdata)())
    except Exception:
        return 100.0
    rg = [abs(r - g) for r, g, b in px]
    yb = [abs(0.5 * (r + g) - b) for r, g, b in px]

    def mean_std(v):
        m = sum(v) / len(v)
        return m, (sum((x - m) ** 2 for x in v) / len(v)) ** 0.5
    mrg, srg = mean_std(rg)
    myb, syb = mean_std(yb)
    return (srg ** 2 + syb ** 2) ** 0.5 + 0.3 * (mrg ** 2 + myb ** 2) ** 0.5


STYLES = {"soft": "scheme-tonal-spot", "vivid": "scheme-vibrant", "playful": "scheme-expressive",
          "muted": "scheme-neutral", "grey": "scheme-monochrome"}
HEX = re.compile(r"^#[0-9a-fA-F]{6}$")


def matugen(*args, timeout=60):
    with tempfile.NamedTemporaryFile("w", suffix=".toml", delete=False) as t:
        t.write("[config]\nversion_check = false\n[templates]\n")
    try:
        return run("matugen", *args, "-c", t.name, timeout=timeout)
    finally:
        os.unlink(t.name)


def palette(image, accent="wallpaper", style="auto"):
    """The colours, from the wallpaper (its main colour, or the Nth of its own) or from a colour you chose."""
    scheme = STYLES.get(style) or ("scheme-neutral" if image and colorfulness(image) < 40 and not HEX.match(accent)
                                   else "scheme-tonal-spot")
    if HEX.match(accent or ""):
        r = matugen("color", "hex", accent, "-m", "dark", "-t", scheme, "--dry-run", "-j", "hex")
    else:
        n = accent.split(":", 1)[1] if accent.startswith("wallpaper:") else "0"
        n = n if n in ("0", "1", "2", "3") else "0"
        r = matugen("image", image, "-m", "dark", "-t", scheme, "--source-color-index", n, "--dry-run", "-j", "hex")
    if r.returncode != 0:
        raise RuntimeError(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "matugen failed")
    c = json.loads(r.stdout)["colors"]
    return {m: {k: v[m]["color"] for k, v in c.items()} for m in ("dark", "light")}


def hx(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def to_hex(rgb):
    return "#%02x%02x%02x" % tuple(round(max(0, min(1, x)) * 255) for x in rgb)


def lum(h):
    r, g, b = (x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4 for x in hx(h))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def lean(base, toward, amount=0.2, cap=12):
    """Turn a colour's hue part of the way toward the accent, so terminal colours belong to the
    wallpaper but red stays red."""
    h, l, s = colorsys.rgb_to_hls(*hx(base))
    th = colorsys.rgb_to_hls(*hx(toward))[0]
    d = ((th - h + 0.5) % 1.0) - 0.5
    shift = max(-cap / 360, min(cap / 360, d * amount))
    return to_hex(colorsys.hls_to_rgb((h + shift) % 1.0, l, s))


def readable(fg, bg, need=4.0):
    """Lighten / darken a colour until it reads well on the background."""
    h, l, s = colorsys.rgb_to_hls(*hx(fg))
    up = lum(bg) < 0.2
    for _ in range(40):
        if contrast(to_hex(colorsys.hls_to_rgb(h, l, s)), bg) >= need:
            break
        l = min(1, l + 0.02) if up else max(0, l - 0.02)
    return to_hex(colorsys.hls_to_rgb(h, l, s))


# Daimler's terminal colours before they lean toward the wallpaper: black, red, green, yellow,
# blue, magenta, cyan, white, then the bright versions.
TERM_BASE = ["#2a2a2e", "#e05561", "#8cc265", "#e6b450", "#4aa5f0", "#c162de", "#42b3c2", "#c8ccd4",
             "#5c6370", "#ff6b78", "#a5e075", "#ffd166", "#6cbcff", "#d685f0", "#5fd4e0", "#f2f4f8"]


def terminal(c, mode):
    bg, fg = c["surface"], c["on_surface"]
    cols = [lean(x, c["primary"]) for x in TERM_BASE]
    cols[0], cols[8] = c["surface_container_high"], c["outline"]
    cols[7], cols[15] = c["on_surface_variant"], fg
    for i in list(range(1, 7)) + list(range(9, 15)):
        cols[i] = readable(cols[i], bg, 4.5 if mode == "light" else 4.0)
    return bg, fg, cols


# --- writers -------------------------------------------------------------------------------------

def write_all(pal, mode, wallpaper):
    c = pal[mode]
    write(os.path.join(OUT, "colors.json"), json.dumps(dict(c, mode=mode, wallpaper=wallpaper), indent=1))

    def strip(k, a="ff"):
        return c[k].lstrip("#") + a
    dark = pal["dark"]
    hyprl = (
        "-- Made by Daimler (scripts/theme.py) from the wallpaper. Changes are overwritten.\n"
        "hl.config({\n"
        "    general = { col = {\n"
        f'        active_border   = "rgba({strip("outline_variant", "77")})",\n'
        f'        inactive_border = "rgba({strip("surface_container_low", "33")})",\n'
        "    } },\n"
        f'    misc = {{ background_color = "rgba({dark["surface"].lstrip("#")}ff)" }},\n'
        "})\n"
        f'hl.window_rule({{ match = {{ pin = 1 }}, border_color = "rgba({strip("primary", "aa")}) rgba({strip("primary", "77")})" }})\n')
    write(os.path.join(OUT, "hyprland.lua"), hyprl)

    bg, fg, cols = terminal(c, mode)
    kitty = ["# Made by Daimler from the wallpaper (include it from kitty.conf)",
             f"background {bg}", f"foreground {fg}", f"cursor {c['primary']}",
             f"selection_background {c['secondary_container']}", f"selection_foreground {c['on_secondary_container']}",
             f"url_color {c['primary']}"]
    kitty += [f"color{i} {x}" for i, x in enumerate(cols)]
    kitty += [f"color255 {c['primary']}", f"color254 {c['primary_container']}", f"color253 {c['secondary']}"]
    write(os.path.join(OUT, "kitty.conf"), "\n".join(kitty) + "\n")
    seq = "".join(f"\033]4;{i};{x}\033\\" for i, x in enumerate(cols))
    seq += f"\033]10;{fg}\033\\\033]11;{bg}\033\\\033]12;{c['primary']}\033\\"
    write(os.path.join(OUT, "sequences.txt"), seq)

    gtk = gtk_css(c)
    for v in ("gtk-3.0", "gtk-4.0"):
        path = os.path.join(CONF, v, "gtk.css")
        try:   # a gtk.css that isn't Daimler's: keep it once (uninstall.sh puts it back)
            old = open(path).read()
            if old.strip() and "Made by Daimler" not in old and not os.path.exists(path + ".before-daimler"):
                os.rename(path, path + ".before-daimler")
        except OSError:
            pass
        write(path, gtk)
    return seq


def gtk_css(c):
    def rgba(k, a):
        r, g, b = (round(x * 255) for x in hx(c[k]))
        return f"rgba({r}, {g}, {b}, {a})"
    named = {
        "accent_color": c["primary"], "accent_bg_color": c["primary"], "accent_fg_color": c["on_primary"],
        "destructive_color": c["error"], "destructive_bg_color": c["error_container"],
        "destructive_fg_color": c["on_error_container"],
        "window_bg_color": c["surface"], "window_fg_color": c["on_surface"],
        "view_bg_color": c["surface_container_low"], "view_fg_color": c["on_surface"],
        "headerbar_bg_color": c["surface_container"], "headerbar_backdrop_color": c["surface_container"],
        "headerbar_fg_color": c["on_surface"], "headerbar_shade_color": rgba("shadow", 0.12),
        "sidebar_bg_color": c["surface_container_low"], "sidebar_fg_color": c["on_surface"],
        "sidebar_backdrop_color": c["surface_container_low"],
        "secondary_sidebar_bg_color": c["surface_container_low"], "secondary_sidebar_fg_color": c["on_surface"],
        "card_bg_color": c["surface_container"], "card_fg_color": c["on_surface"],
        "dialog_bg_color": c["surface_container_high"], "dialog_fg_color": c["on_surface"],
        "popover_bg_color": c["surface_container_high"], "popover_fg_color": c["on_surface"],
        "thumbnail_bg_color": c["surface_container_high"], "thumbnail_fg_color": c["on_surface"],
        "borders": rgba("outline_variant", 0.5),
        # GTK 3 (adw-gtk3) names
        "theme_bg_color": c["surface"], "theme_fg_color": c["on_surface"],
        "theme_base_color": c["surface_container_low"], "theme_text_color": c["on_surface"],
        "theme_selected_bg_color": c["primary"], "theme_selected_fg_color": c["on_primary"],
    }
    css = "/* Made by Daimler (scripts/theme.py) from the wallpaper. Changes are overwritten. */\n"
    css += "".join(f"@define-color {k} {v};\n" for k, v in named.items())
    css += ("\nentry, text { caret-color: @accent_color; }\n"
            ".text-button, button.suggested-action, button.destructive-action { border-radius: 999px; }\n")
    return css


def tell_apps(seq):
    """Running terminals pick up the new colours now, not only in new windows."""
    if os.environ.get("DAIMLER_TEST"):   # the test desktop / installer test: leave your real apps alone
        return
    for pid in run("pidof", "kitty").stdout.split():
        try:
            os.kill(int(pid), 10)   # SIGUSR1: kitty re-reads its config
        except (OSError, ValueError):
            pass
    me = os.getuid()
    for p in glob.glob("/dev/pts/[0-9]*"):
        try:
            if os.stat(p).st_uid != me:
                continue
            fd = os.open(p, os.O_WRONLY | os.O_NONBLOCK | os.O_NOCTTY)
            try:
                os.write(fd, seq.encode())
            finally:
                os.close(fd)
        except OSError:
            pass
    try:
        with open(os.path.join(OUT, "hyprland.lua")) as f:
            run("hyprctl", "eval", f.read(), timeout=5)
    except (OSError, subprocess.SubprocessError):
        pass


# --- commands ------------------------------------------------------------------------------------

def variant(path, mode):
    """wall-dark.jpg / wall-light.jpg pairs: use the one that matches the mode."""
    d, b = os.path.split(path)
    stem, ext = os.path.splitext(b)
    for suffix in ("-dark", "-light"):
        if stem.endswith(suffix):
            stem = stem[: -len(suffix)]
    for cand in (f"{stem}-{mode}{ext}", f"{stem}{ext}", b):
        if os.path.isfile(os.path.join(d, cand)):
            return os.path.join(d, cand)
    return path


def apply(wallpaper=None, mode=None):
    s = load()
    wallpaper = wallpaper or s.get("wallpaper", "")
    mode = mode or system_mode()
    if wallpaper:
        wallpaper = variant(wallpaper, mode)
    if mode in ("light", "dark"):
        run("gsettings", "set", "org.gnome.desktop.interface", "color-scheme", "prefer-" + mode)
        run("gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", "adw-gtk3" + ("-dark" if mode == "dark" else ""))
    if not wallpaper or not os.path.isfile(wallpaper):
        save(dict(s, mode=mode))
        return {"ok": False, "error": "no wallpaper"}
    accent = s.get("accent") or "wallpaper"
    if accent.startswith("wallpaper:") and pair_key(wallpaper) != pair_key(s.get("wallpaper", "")):
        accent = "wallpaper"          # the Nth colour of the old wallpaper means nothing for a new one
    pal = palette(wallpaper, accent, s.get("style") or "auto")
    save(dict(load(), wallpaper=wallpaper, mode=mode, accent=accent))
    tell_apps(write_all(pal, mode, wallpaper))
    return {"ok": True, "wallpaper": wallpaper, "mode": mode, "accent": pal[mode]["primary"]}


def fit(path):
    """How good a picture is as a wallpaper: landscape first, then the bigger the better."""
    try:
        from PIL import Image
        with Image.open(path) as im:
            w, h = im.size
    except Exception:
        return (0, 0)
    return (1 if w >= h and w >= 1280 else 0, w * h)


def init():
    s = load()
    if not s.get("wallpaper") and os.path.isfile(os.path.join(DAIMLER_WALLS, FIRST)) \
            and not os.path.isdir(pictures() + "/Wallpapers"):
        s["wallpaper"] = os.path.join(DAIMLER_WALLS, FIRST)
        save(s)
    if not s.get("wallpaper"):   # a new computer: one of your pictures, or one your system came with
        for d in wallpaper_dirs() + [pictures(), "/usr/share/wallpapers", "/usr/share/backgrounds"]:
            pics = [p for p in sorted(glob.glob(d + "/**/*", recursive=True))[:400] if p.lower().endswith(IMAGES)]
            best = max(pics, key=fit, default=None)
            if best and fit(best) > (0, 0):
                s["wallpaper"] = best
                save(s)
                break
    if os.path.isfile(os.path.join(OUT, "colors.json")):
        return {"ok": True, "already": True}
    return apply()


def main(a):
    cmd = a[0] if a else "apply"
    if cmd == "wallpaper" and len(a) > 1:
        p = os.path.abspath(os.path.expanduser(a[1]))
        if not p.lower().endswith(IMAGES) or not os.path.isfile(p):
            notify("Can't use that as a wallpaper", "Pick a picture (JPG, PNG, WebP…).")
            return {"ok": False, "error": "not an image"}
        return apply(p)
    if cmd == "random":
        cur = pair_key(load().get("wallpaper", ""))
        pics = [p for p in wallpapers() if pair_key(p) != cur]
        if not pics:
            notify("No wallpapers found", "Put pictures in ~/Pictures/Wallpapers.")
            return {"ok": False, "error": "none"}
        return apply(random.choice(pics))
    if cmd == "pick":
        start = (wallpaper_dirs() or [pictures()])[0]
        r = subprocess.run(["kdialog", "--getopenfilename", start, "Images (" + " ".join("*" + e for e in IMAGES) + ")",
                            "--title", "Choose wallpaper"], capture_output=True, text=True)
        p = r.stdout.strip()
        return main(["wallpaper", p]) if p else {"ok": False, "error": "cancelled"}
    if cmd == "mode" and len(a) > 1 and a[1] in ("light", "dark"):
        return apply(mode=a[1])
    if cmd == "list":
        return wallpapers()
    if cmd == "init":
        return init()
    if cmd == "accent" and len(a) > 1 and (a[1] == "wallpaper" or re.match(r"^wallpaper:[0-3]$", a[1]) or HEX.match(a[1])):
        save(dict(load(), accent=a[1].lower()))
        return apply()
    if cmd == "pickcolor":
        r = run("hyprpicker", "-f", "hex", timeout=120)
        c = (r.stdout.strip().splitlines() or [""])[-1].strip()
        if not HEX.match(c):
            return {"ok": False, "error": "cancelled"}
        return main(["accent", c])
    if cmd == "style" and len(a) > 1 and (a[1] == "auto" or a[1] in STYLES):
        save(dict(load(), style=a[1]))
        return apply()
    if cmd == "sources":
        s = load()
        w = variant(s.get("wallpaper", ""), system_mode()) if s.get("wallpaper") else ""
        if not w or not os.path.isfile(w):
            return []
        key = w + "|" + str(int(os.path.getmtime(w)))
        if s.get("sourcesFor") == key:
            return s.get("sources", [])
        r = matugen("image", w, "--show-source-colors", timeout=60)
        cols = [c.strip().lower() for c in r.stdout.split() if HEX.match(c.strip())][:4]
        save(dict(load(), sources=cols, sourcesFor=key))
        return cols
    if cmd == "look" and len(a) > 2 and (a[1], a[2]) in {("island", "black"), ("island", "tinted"),
                                                          ("glass", "clear"), ("glass", "normal"), ("glass", "solid")}:
        save(dict(load(), **{a[1]: a[2]}))
        return {"ok": True}
    if cmd == "apply":
        return apply()
    print(__doc__)
    return {"ok": False}


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:])))
    except Exception as e:   # noqa: BLE001 — always say what went wrong, as JSON
        print(json.dumps({"ok": False, "error": str(e)}))
        sys.exit(1)
