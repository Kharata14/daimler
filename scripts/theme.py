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
    theme.py look <key> <value>  island black|tinted, glass clear|normal|solid, corners round|softer|square,
                                 font <family>, glow on|off (the active window glows in the accent)
    theme.py window <key> <v>    how windows sit: gaps none|small|normal|large, border 0-3,
                                 dim off|light|medium|strong (inactive windows a little darker)

Looks (Settings › Style): everything about how the desktop looks, saved under a name.
    theme.py looks               JSON {looks: [{id, name, wallpaper, accent, …}], auto: {on, day, night, dayAt, nightAt}}
    theme.py look-save <name> [id]   the look you have now (over look <id> if given)
    theme.py look-use <id>       put that look on
    theme.py look-rename <id> <name> / look-remove <id>
    theme.py look-export <id>    save it as a .daimler-look file you can share (a file dialog asks where)
    theme.py look-import [file]  add a look from such a file (a file dialog if no file is given)
    theme.py starters            JSON: the ready-made looks; starter-use <id> puts one on (keeps your wallpaper)
    theme.py icon-packs          JSON {packs: [{id, name}], now, papirus}: the icon packs you have
    theme.py pick-picture [title]   a file dialog: JSON {ok, path} (nothing is changed)
    theme.py look-auto <on|off> [day id] [night id] [dayAt] [nightAt]   a day look and a night look

Wallpapers: yours in ~/Pictures/Wallpapers, Daimler's in ~/.local/share/wallpapers/Daimler.
name-dark.jpg / name-light.jpg pairs follow light and dark mode.

Saved: ~/.local/state/quickshell/daimler-theme.json (wallpaper, mode, accent, style, island, glass)
Made:  ~/.local/state/quickshell/daimler-colors/ (colors.json for the desktop, hyprland.lua,
       kitty.conf, sequences.txt for other terminals) and ~/.config/gtk-{3,4}.0/gtk.css
"""
import colorsys, glob, hashlib, json, os, random, re, shutil, subprocess, sys, tempfile, time

HOME = os.path.expanduser("~")
STATE = os.path.join((os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state"), "quickshell")
CONF = (os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config")
SAVED = os.path.join(STATE, "daimler-theme.json")
OUT = os.path.join(STATE, "daimler-colors")
IMAGES = (".jpg", ".jpeg", ".png", ".webp", ".bmp", ".jxl", ".avif")
VIDEOS = (".mp4", ".webm", ".mkv", ".mov", ".m4v")      # live wallpapers
LIVE = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "daimler", "live")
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


# --- live wallpapers: a video plays on the desktop; its still frame (the poster) is what everything
# else uses (colours, lock screen, blur), so a video is "set" by setting its poster ---------------

def poster(video):
    """The still frame of a video wallpaper (made once, kept in ~/.cache/daimler/live)."""
    st = os.stat(video)
    name = hashlib.sha1(f"{video}|{st.st_size}|{int(st.st_mtime)}".encode()).hexdigest()[:16] + ".jpg"
    out = os.path.join(LIVE, name)
    if not os.path.isfile(out):
        os.makedirs(LIVE, exist_ok=True)
        run("ffmpeg", "-v", "error", "-y", "-ss", "1", "-i", video, "-frames:v", "1",
            "-vf", "scale='min(2560,iw)':-2", "-q:v", "3", out, timeout=60)
        if not os.path.isfile(out):          # shorter than a second
            run("ffmpeg", "-v", "error", "-y", "-i", video, "-frames:v", "1", "-q:v", "3", out, timeout=60)
    if not os.path.isfile(out):
        return ""
    idx = live_index()
    if idx.get(out) != video:
        idx[out] = video
        write(os.path.join(LIVE, "index.json"), json.dumps(idx, indent=1))
    return out


def live_index():
    try:
        with open(os.path.join(LIVE, "index.json")) as f:
            return {k: v for k, v in json.load(f).items() if os.path.isfile(k) and os.path.isfile(v)}
    except (OSError, ValueError):
        return {}


def wallpapers(mode=None):
    """Every wallpaper once (a dark/light pair counts as one, shown in the current mode). Videos are
    listed by their poster (under ~/.cache/daimler/live/)."""
    mode = mode or load().get("mode") or system_mode()
    seen, out = set(), []
    for d in wallpaper_dirs():
        for p in sorted(glob.glob(d + "/*")):
            if p.lower().endswith(VIDEOS):
                if p in seen:
                    continue
                seen.add(p)
                if shutil.which("ffmpeg"):
                    pp = poster(p)
                    if pp:
                        out.append(pp)
                continue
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
CORNERS = {"round": 18, "softer": 10, "square": 3}                 # window rounding for each
GAPS = {"none": (0, 0), "small": (2, 3), "normal": (4, 5), "large": (8, 14)}
DIM = {"off": 0.0, "light": 0.05, "medium": 0.12, "strong": 0.22}
HYPRSET = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hyprset.py")
LOOKS = os.path.join(CONF, "daimler", "looks.json")
LOOK_KEYS = ("wallpaper", "mode", "accent", "style", "island", "glass", "corners", "font", "glow", "gaps", "border", "dim",
             "icons", "anim", "lockclock", "iconpack")
# newer parts of a look: app icon shape, how things move, the lock screen clock (Settings › Style)
LOOK_MORE = {"icons": ("asis", "circle", "squircle", "rounded"), "anim": ("smooth", "snappy", "bouncy", "minimal"),
             "lockclock": ("classic", "bold", "thin", "stacked")}
ANIM_LUA = os.path.join(HOME, ".config/hypr/custom/daimler-anim.lua")
# ready-made looks (Settings › Style): they keep your wallpaper
STARTERS = [
    {"id": "s-calm", "name": "Calm", "mode": "light", "style": "soft", "corners": "round", "glass": "normal", "island": "black",
     "gaps": "normal", "border": 1, "dim": "light", "icons": "squircle", "anim": "smooth", "lockclock": "classic"},
    {"id": "s-midnight", "name": "Midnight", "mode": "dark", "style": "muted", "corners": "softer", "glass": "solid", "island": "tinted",
     "gaps": "small", "border": 1, "dim": "medium", "icons": "asis", "anim": "smooth", "lockclock": "thin"},
    {"id": "s-sharp", "name": "Sharp", "mode": "dark", "style": "grey", "corners": "square", "glass": "solid", "island": "black",
     "gaps": "small", "border": 2, "dim": "light", "icons": "rounded", "anim": "snappy", "lockclock": "bold"},
    {"id": "s-playful", "name": "Playful", "mode": "light", "style": "playful", "corners": "round", "glass": "clear", "island": "tinted",
     "glow": True, "gaps": "large", "border": 1, "dim": "off", "icons": "circle", "anim": "bouncy", "lockclock": "stacked"},
    {"id": "s-vivid", "name": "Vivid", "mode": "dark", "style": "vivid", "corners": "round", "glass": "normal", "island": "tinted",
     "glow": True, "gaps": "normal", "border": 1, "dim": "light", "icons": "squircle", "anim": "smooth", "lockclock": "bold"},
    {"id": "s-focus", "name": "Focus", "mode": "dark", "style": "grey", "corners": "softer", "glass": "solid", "island": "black",
     "gaps": "none", "border": 0, "dim": "strong", "icons": "asis", "anim": "minimal", "lockclock": "thin"},
]


def icon_packs():
    """Installed icon themes with app icons (not cursor themes), as [{id, name}]."""
    out = {}
    for d in (os.path.join(HOME, ".local/share/icons"), os.path.join(HOME, ".icons"), "/usr/share/icons"):
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for n in names:
            idx = os.path.join(d, n, "index.theme")
            if n in out or n in ("hicolor", "locolor", "default") or not os.path.isfile(idx):
                continue
            try:
                txt = open(idx, encoding="utf-8", errors="replace").read(20000)
            except OSError:
                continue
            if "Directories=" not in txt or not re.search(r"(^|[/,=])apps", txt, re.M):
                continue
            m = re.search(r"^Name=(.+)$", txt, re.M)
            out[n] = {"id": n, "name": (m.group(1).strip() if m else n)[:40]}
    return list(out.values())


def icon_pack_now():
    sect = ""
    try:
        with open(os.path.join(HOME, ".config/kdeglobals"), encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if line.startswith("["):
                    sect = line
                elif sect == "[Icons]" and line.startswith("Theme="):
                    return line[6:].strip()
    except OSError:
        pass
    r = run("gsettings", "get", "org.gnome.desktop.interface", "icon-theme", timeout=5)
    return r.stdout.strip().strip("'") if r.returncode == 0 else ""


def set_icon_pack(name):
    if name not in {p["id"] for p in icon_packs()}:
        return {"ok": False, "error": "not installed"}
    kw = shutil.which("kwriteconfig6") or shutil.which("kwriteconfig5")
    if kw:
        run(kw, "--file", "kdeglobals", "--group", "Icons", "--key", "Theme", name, timeout=5)
    if shutil.which("gsettings"):
        run("gsettings", "set", "org.gnome.desktop.interface", "icon-theme", name, timeout=5)
    # KDE apps (and the desktop) pick it up now: KGlobalSettings "icons changed"
    if shutil.which("dbus-send"):
        run("dbus-send", "--session", "--type=signal", "/KIconLoader", "org.kde.KIconLoader.iconChanged", "int32:0", timeout=5)
        run("dbus-send", "--session", "--type=signal", "/KGlobalSettings", "org.kde.KGlobalSettings.notifyChange", "int32:4", "int32:0", timeout=5)
    save(dict(load(), iconpack=name))
    return {"ok": True, "restart": True}


def set_anim(value):
    """How things move: the desktop reads it from the theme; Hyprland's window animations from ANIM_LUA."""
    old = load().get("anim", "smooth")
    save(dict(load(), anim=value))
    os.makedirs(os.path.dirname(ANIM_LUA), exist_ok=True)
    write(ANIM_LUA, "-- Daimler Settings › Style › How things move (written by Daimler)\nreturn { feel = \"%s\" }\n" % value)
    if old != value and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        run("hyprctl", "reload", timeout=10)
    return {"ok": True}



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
        + (f'    decoration = {{ shadow = {{ range = 22, render_power = 3, color = "rgba({strip("primary", "44")})", color_inactive = "rgba(00000020)" }} }},\n'
           if load().get("glow") else
           '    decoration = { shadow = { range = 20, render_power = 4, color = "rgba(00000020)", color_inactive = "rgba(00000020)" } },\n')
        + "})\n"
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
        with open(os.path.join(OUT, "hyprland.lua")) as f:   # (without the comment: hyprctl reads "--" as an option)
            run("hyprctl", "eval", "\n".join(l for l in f.read().splitlines() if not l.lstrip().startswith("--")), timeout=5)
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
    live = live_index().get(wallpaper, "") if wallpaper else s.get("live", "")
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
    save(dict(load(), wallpaper=wallpaper, mode=mode, accent=accent, live=live))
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


# --- looks: corners, font, windows, and named sets of all of it ------------------------------------

def hyprset(opt, value):
    run(sys.executable, "-I", HYPRSET, "set", opt, str(value), timeout=10)


def set_look(key, value, recolour=True):
    if key in LOOK_MORE:
        if value not in LOOK_MORE[key]:
            return {"ok": False, "error": "unknown"}
        if key == "anim":
            return set_anim(value)
        save(dict(load(), **{key: value}))
        return {"ok": True}
    if key == "iconpack":
        return set_icon_pack(value)
    ok = {"island": ("black", "tinted"), "glass": ("clear", "normal", "solid"), "corners": tuple(CORNERS),
          "glow": ("on", "off")}
    if key == "font" and value == "default":
        save({k: v for k, v in load().items() if k != "font"})
        return {"ok": True}
    if key == "font":
        value = value.strip()
        if not value or len(value) > 64 or not all(ch.isprintable() for ch in value):
            return {"ok": False, "error": "no such font"}
        save(dict(load(), font=value))
        return {"ok": True}
    if value not in ok.get(key, ()):
        return {"ok": False, "error": "unknown"}
    if key == "glow":
        save(dict(load(), glow=value == "on"))
        return apply() if recolour else {"ok": True}
    save(dict(load(), **{key: value}))
    if key == "corners":
        hyprset("decoration:rounding", CORNERS[value])
    return {"ok": True}


def set_window(key, value):
    if key == "gaps" and value in GAPS:
        save(dict(load(), gaps=value))
        hyprset("general:gaps_in", GAPS[value][0])
        hyprset("general:gaps_out", GAPS[value][1])
    elif key == "border" and value in ("0", "1", "2", "3"):
        save(dict(load(), border=int(value)))
        hyprset("general:border_size", int(value))
    elif key == "dim" and value in DIM:
        save(dict(load(), dim=value))
        hyprset("decoration:dim_inactive", "true" if DIM[value] else "false")
        if DIM[value]:
            hyprset("decoration:dim_strength", DIM[value])
    else:
        return {"ok": False, "error": "unknown"}
    return {"ok": True}


def looks_load():
    try:
        with open(LOOKS) as f:
            d = json.load(f)
        if isinstance(d, dict) and isinstance(d.get("looks"), list):
            return d
    except (OSError, ValueError):
        pass
    return {"looks": [], "auto": {"on": False, "day": "", "night": "", "dayAt": 7, "nightAt": 19}}


def looks_keep(d):
    os.makedirs(os.path.dirname(LOOKS), exist_ok=True)
    write(LOOKS, json.dumps(d, indent=1, ensure_ascii=False))


def current_look():
    s = load()
    cur = {k: s[k] for k in LOOK_KEYS if k in s}
    cur.setdefault("mode", system_mode())
    return cur


def look_save(name, lid=None):
    d = looks_load()
    name = " ".join(name.split())[:40]
    for l in d["looks"]:
        if lid and l["id"] == lid:
            l.update(current_look(), name=name or l["name"])
            looks_keep(d)
            return {"ok": True, "id": lid}
    lid = "k" + str(int(time.time() * 1000))
    d["looks"].append(dict(current_look(), id=lid, name=name or "My look"))
    looks_keep(d)
    return {"ok": True, "id": lid}


def look_use(lid, look=None):
    l = look or next((l for l in looks_load()["looks"] if l["id"] == lid), None)
    if not l:
        return {"ok": False, "error": "No such look"}
    l = dict({"island": "black", "glass": "normal", "corners": "round", "glow": False, "gaps": "normal",
              "border": 1, "dim": "light", "font": ""}, **l)         # what a look leaves out: Daimler's own
    for k in ("island", "glass", "corners", "glow"):
        set_look(k, ("on" if l[k] else "off") if k == "glow" else l[k], recolour=False)
    if l["font"]:
        set_look("font", l["font"])
    else:
        save({k: v for k, v in load().items() if k != "font"})
    for k in ("gaps", "dim"):
        set_window(k, l[k])
    set_window("border", str(l["border"]))
    for k, d in (("icons", "asis"), ("lockclock", "classic"), ("anim", "smooth")):
        set_look(k, l.get(k) if l.get(k) in LOOK_MORE[k] else d)
    if l.get("iconpack") and l["iconpack"] != load().get("iconpack"):
        set_look("iconpack", l["iconpack"])          # only if it's installed here
    s = load()
    if l.get("accent") and (l["accent"] in ("wallpaper",) or HEX.match(l["accent"]) or re.match(r"^wallpaper:[0-3]$", l["accent"])):
        s["accent"] = l["accent"]
    if l.get("style") in STYLES or l.get("style") == "auto":
        s["style"] = l["style"]
    wall = l.get("wallpaper") if l.get("wallpaper") and os.path.isfile(l["wallpaper"]) else s.get("wallpaper")
    save(dict(s, wallpaper=wall or s.get("wallpaper", "")))
    r = apply(wall, l.get("mode") if l.get("mode") in ("light", "dark") else None)
    return dict(r, look=l.get("name", ""))


def look_edit(lid, name=None, remove=False):
    d = looks_load()
    if remove:
        d["looks"] = [l for l in d["looks"] if l["id"] != lid]
        for k in ("day", "night"):
            if d.get("auto", {}).get(k) == lid:
                d["auto"][k] = ""
    else:
        for l in d["looks"]:
            if l["id"] == lid:
                l["name"] = " ".join(name.split())[:40] or l["name"]
    looks_keep(d)
    return {"ok": True}


def look_auto(on, day="", night="", day_at="", night_at=""):
    d = looks_load()
    a = dict({"on": False, "day": "", "night": "", "dayAt": 7, "nightAt": 19}, **d.get("auto", {}))
    a["on"] = on
    ids = {l["id"] for l in d["looks"]}
    if day in ids or day == "-":
        a["day"] = "" if day == "-" else day
    if night in ids or night == "-":
        a["night"] = "" if night == "-" else night
    for k, v in (("dayAt", day_at), ("nightAt", night_at)):
        if str(v).isdigit() and 0 <= int(v) <= 23:
            a[k] = int(v)
    d["auto"] = a
    looks_keep(d)
    return {"ok": True, "auto": a}


def look_export(lid):
    import zipfile
    l = next((l for l in looks_load()["looks"] if l["id"] == lid), None)
    if not l:
        return {"ok": False, "error": "No such look"}
    safe = re.sub(r"[^\w\- ]+", "", l["name"]).strip() or "look"
    start = os.path.join(HOME, "Documents" if os.path.isdir(os.path.join(HOME, "Documents")) else "", safe + ".daimler-look")
    r = subprocess.run(["kdialog", "--getsavefilename", start, "Daimler look (*.daimler-look)", "--title", "Share this look"],
                       capture_output=True, text=True)
    out = r.stdout.strip()
    if not out:
        return {"ok": False, "error": "cancelled"}
    if not out.endswith(".daimler-look"):
        out += ".daimler-look"
    look = {k: l[k] for k in LOOK_KEYS if k in l and k != "wallpaper"}
    look["name"] = l["name"]
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        w = l.get("wallpaper", "")
        if w and os.path.isfile(w) and w.lower().endswith(IMAGES) and os.path.getsize(w) < 40 * 1024 * 1024:
            look["wallpaper"] = "wallpaper" + os.path.splitext(w)[1].lower()
            z.write(w, look["wallpaper"])
        z.writestr("look.json", json.dumps(look, indent=1, ensure_ascii=False))
    notify("Look saved", os.path.basename(out))
    return {"ok": True, "file": out}


def look_import(path=None):
    """A .daimler-look file: look.json (only the known settings are read) and maybe its wallpaper."""
    import zipfile
    if not path:
        r = subprocess.run(["kdialog", "--getopenfilename", HOME, "Daimler look (*.daimler-look)", "--title", "Add a look"],
                           capture_output=True, text=True)
        path = r.stdout.strip()
        if not path:
            return {"ok": False, "error": "cancelled"}
    try:
        with zipfile.ZipFile(path) as z:
            names = z.namelist()
            if "look.json" not in names or z.getinfo("look.json").file_size > 64 * 1024:
                raise ValueError("not a look")
            raw = json.loads(z.read("look.json").decode("utf-8"))
            look = {"name": " ".join(str(raw.get("name", "Shared look")).split())[:40] or "Shared look"}
            for k, allowed in (("mode", ("light", "dark")), ("style", ("auto",) + tuple(STYLES)), ("island", ("black", "tinted")),
                               ("glass", ("clear", "normal", "solid")), ("corners", tuple(CORNERS)), ("gaps", tuple(GAPS)),
                               ("dim", tuple(DIM))):
                if raw.get(k) in allowed:
                    look[k] = raw[k]
            if isinstance(raw.get("accent"), str) and (raw["accent"] == "wallpaper" or HEX.match(raw["accent"])
                                                       or re.match(r"^wallpaper:[0-3]$", raw["accent"])):
                look["accent"] = raw["accent"].lower()
            for k, allowed in LOOK_MORE.items():
                if raw.get(k) in allowed:
                    look[k] = raw[k]
            if isinstance(raw.get("iconpack"), str) and re.fullmatch(r"[\w.+ -]{1,60}", raw["iconpack"]):
                look["iconpack"] = raw["iconpack"]
            if raw.get("border") in (0, 1, 2, 3):
                look["border"] = raw["border"]
            if isinstance(raw.get("glow"), bool):
                look["glow"] = raw["glow"]
            if isinstance(raw.get("font"), str) and 0 < len(raw["font"]) <= 64 and raw["font"].isprintable():
                look["font"] = raw["font"]
            w = raw.get("wallpaper")
            if isinstance(w, str) and w in names and re.match(r"^wallpaper\.(jpe?g|png|webp|bmp|jxl|avif)$", w) \
                    and z.getinfo(w).file_size < 40 * 1024 * 1024:
                d = os.path.join(pictures(), "Wallpapers", "Looks")
                os.makedirs(d, exist_ok=True)
                base = re.sub(r"[^\w\- ]+", "", look["name"]).strip() or "look"
                dest = os.path.join(d, base + os.path.splitext(w)[1])
                n = 2
                while os.path.exists(dest):
                    dest = os.path.join(d, f"{base} {n}{os.path.splitext(w)[1]}")
                    n += 1
                with z.open(w) as src, open(dest, "wb") as out:
                    out.write(src.read())
                look["wallpaper"] = dest
    except (OSError, ValueError, zipfile.BadZipFile, KeyError, UnicodeDecodeError) as e:
        notify("Can't add that look", "It isn't a Daimler look file.")
        return {"ok": False, "error": str(e) or "not a look"}
    d = looks_load()
    look["id"] = "k" + str(int(time.time() * 1000))
    d["looks"].append(look)
    looks_keep(d)
    return {"ok": True, "id": look["id"], "name": look["name"]}


def main(a):
    cmd = a[0] if a else "apply"
    if cmd == "wallpaper" and len(a) > 1:
        p = os.path.abspath(os.path.expanduser(a[1]))
        if p.lower().endswith(VIDEOS) and os.path.isfile(p):
            pp = poster(p) if shutil.which("ffmpeg") else ""
            if not pp:
                notify("Can't use that video", "Daimler couldn't read a frame from it.")
                return {"ok": False, "error": "no frame"}
            return apply(pp)
        if not p.lower().endswith(IMAGES) or not os.path.isfile(p):
            notify("Can't use that as a wallpaper", "Pick a picture (JPG, PNG, WebP…) or a video (MP4, WebM…).")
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
        r = subprocess.run(["kdialog", "--getopenfilename", start, "Pictures and videos (" + " ".join("*" + e for e in IMAGES + VIDEOS) + ")",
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
    if cmd == "pick-picture":      # a file dialog; just says which picture (for a workspace, the lock screen)
        start = (wallpaper_dirs() or [pictures()])[0]
        r = subprocess.run(["kdialog", "--getopenfilename", start, "Pictures (" + " ".join("*" + e for e in IMAGES) + ")",
                            "--title", a[1] if len(a) > 1 else "Choose a picture"], capture_output=True, text=True)
        p = r.stdout.strip()
        return {"ok": bool(p) and os.path.isfile(p), "path": p}
    if cmd == "icon-packs":
        return {"packs": icon_packs(), "now": load().get("iconpack") or icon_pack_now(),
                "papirus": any(p["id"].startswith("Papirus") for p in icon_packs())}
    if cmd == "starters":
        return STARTERS
    if cmd == "starter-use" and len(a) == 2:
        st = next((x for x in STARTERS if x["id"] == a[1]), None)
        return look_use(None, look=dict(st)) if st else {"ok": False, "error": "No such look"}
    if cmd == "look" and len(a) > 2:
        return set_look(a[1], a[2])
    if cmd == "window" and len(a) > 2:
        return set_window(a[1], a[2])
    if cmd == "looks":
        return looks_load()
    if cmd == "look-save" and len(a) in (2, 3):
        return look_save(a[1], a[2] if len(a) == 3 else None)
    if cmd == "look-use" and len(a) == 2:
        return look_use(a[1])
    if cmd == "look-rename" and len(a) == 3:
        return look_edit(a[1], name=a[2])
    if cmd == "look-remove" and len(a) == 2:
        return look_edit(a[1], remove=True)
    if cmd == "look-export" and len(a) == 2:
        return look_export(a[1])
    if cmd == "look-import":
        return look_import(a[1] if len(a) > 1 else None)
    if cmd == "look-auto" and len(a) >= 2 and a[1] in ("on", "off"):
        return look_auto(a[1] == "on", *a[2:6])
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
