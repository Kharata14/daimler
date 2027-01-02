#!/usr/bin/env bash
# Install or update the Daimler desktop for you (Arch Linux / CachyOS, Hyprland 0.55+ with Lua config).
#
#   ./install.sh           check what's needed, then install (anything it replaces is kept)
#   ./install.sh --deps    also install the missing packages with pacman (asks for your password)
#   ./install.sh --check   only say what's missing
#   ./install.sh --no-wallpapers   skip downloading Daimler's wallpapers (about 70 MB)
#
# What it does: copies Daimler to ~/.config/quickshell/daimler, its tools to ~/.local/bin, sets up
# Hyprland to load it (~/.config/hypr/hyprland.lua; your own settings go in ~/.config/hypr/custom/),
# adds the colours include to kitty, the app entries, and the fonts if they're missing.
# Files it replaces are kept in ~/.local/share/daimler/replaced-<date>/. Nothing needs root except --deps.
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
Q="$CFG/quickshell"; H="$CFG/hypr"; BIN="$HOME/.local/bin"
KEEP="$DATA/daimler/replaced-$(date +%Y%m%d-%H%M%S)"
REPO="${DAIMLER_REPO:-Kharata14/daimler}"   # where releases (the wallpapers) are downloaded from
WALL_SET=2; WALL_SHA="875342686d285b4d083207a204b6b3ca022a3a95899752607937d1611cf187cf"
bold() { printf '\033[1m%s\033[0m\n' "$*"; }
note() { printf '  %s\n' "$*"; }

# ------------------------------------------------------------------ what Daimler needs
# package:command (empty command = a library or theme, checked with pacman)
NEED=(quickshell:qs hyprland:Hyprland rsync:rsync hypridle:hypridle hyprlock:hyprlock matugen:matugen python-pillow:
      grim:grim slurp:slurp wl-clipboard:wl-copy cliphist:cliphist hyprshot:hyprshot jq:jq curl:curl
      inotify-tools:inotifywait libnotify:notify-send networkmanager:nmcli wireplumber:wpctl pipewire-pulse:pactl
      brightnessctl:brightnessctl playerctl:playerctl upower:upower bluez-utils:bluetoothctl kdialog:kdialog
      xdg-user-dirs:xdg-user-dir gnome-keyring:gnome-keyring-daemon polkit:pkexec xdg-desktop-portal-hyprland:
      adw-gtk-theme: breeze-icons: noto-fonts-emoji:)
# package:command:what it's for
NICE=("wf-recorder:wf-recorder:screen recording" "tesseract:tesseract:copying text from the screen"
      "tesseract-data-eng::copying text from the screen (English)" "translate-shell:trans:translating the screen"
      "hyprpicker:hyprpicker:colour picker" "hyprsunset:hyprsunset:night light" "kdeconnect:kdeconnect-cli:your phone"
      "scrcpy:scrcpy:your phone's screen" "snapper:snapper:Time Machine (file history)" "ufw:ufw:firewall switch"
      "power-profiles-daemon:powerprofilesctl:power modes" "cups:lpstat:printers" "kitty:kitty:the terminal Daimler colours"
      "qrencode:qrencode:QR codes (sharing Wi-Fi)" "zbar:zbarimg:reading QR codes" "wtype:wtype:voice typing"
      "python-gobject::file copies on the island")
has() { local pkg="${1%%:*}" cmd="${1#*:}"; cmd="${cmd%%:*}"
        if [[ -n "$cmd" ]]; then command -v "$cmd" >/dev/null 2>&1; else pacman -Q "$pkg" >/dev/null 2>&1; fi; }
missing=(); for d in "${NEED[@]}"; do has "$d" || missing+=("${d%%:*}"); done
optional=(); for d in "${NICE[@]}"; do has "$d" || optional+=("${d%%:*}"); done

bold "Daimler"
if ((${#missing[@]})); then
  note "Needed and missing: ${missing[*]}"
else
  note "Everything it needs is installed."
fi
((${#optional[@]})) && note "Optional, missing (for: $(for d in "${NICE[@]}"; do has "$d" || printf '%s, ' "${d##*:}"; done | sed 's/, $//')): ${optional[*]}"
[[ "${1:-}" == "--check" ]] && exit 0
if [[ "${1:-}" == "--deps" ]] && ((${#missing[@]} + ${#optional[@]})); then
  sudo pacman -S --needed "${missing[@]}" "${optional[@]}" || true
  missing=(); for d in "${NEED[@]}"; do has "$d" || missing+=("${d%%:*}"); done
fi
if ((${#missing[@]})); then
  bold "Install these first:  sudo pacman -S --needed ${missing[*]}"
  note "(or run ./install.sh --deps)"
  exit 1
fi

keep() {   # keep a copy of a file/folder before replacing it (skipped if it's already Daimler's)
  [[ -e "$1" ]] || return 0
  mkdir -p "$KEEP/$(dirname "${1#"$HOME"/}")"
  cp -a "$1" "$KEEP/${1#"$HOME"/}"
}

# ------------------------------------------------------------------ Daimler itself
bold "Installing"
mkdir -p "$Q" "$BIN" "$H/custom" "$DATA/applications" "$DATA/kio/servicemenus"
if [[ "$SRC" != "$Q/daimler" ]]; then
  # an update from the first release, which didn't note its version: What's new then shows everything since
  if [[ -f "$Q/daimler/shell.qml" && ! -e "$HOME/.local/state/daimler/seen-version" ]]; then
    mkdir -p "$HOME/.local/state/daimler"
    { cat "$Q/daimler/VERSION" 2>/dev/null || echo 0.1.0; } > "$HOME/.local/state/daimler/seen-version"
  fi
  # an update: the version you have now is the one to fall back to, if the new one doesn't start
  [[ -f "$Q/daimler/shell.qml" ]] && rsync -a --delete "$Q/daimler/" "$Q/daimler.good/"
  rsync -a --delete --exclude .git "$SRC/" "$Q/daimler/"
fi
[[ -d "$Q/daimler.good" ]] || rsync -a "$Q/daimler/" "$Q/daimler.good/"   # first install: this one
# which version, and the folder it came from (Settings › About, and updates: scripts/update.py)
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"; mkdir -p "$STATE/daimler"
python3 -I - "$SRC" "$STATE/daimler/installed.json" <<'PY'
import json, os, subprocess, sys, time
src, dst = sys.argv[1], sys.argv[2]
git = os.path.isdir(os.path.join(src, ".git"))
rev = subprocess.run(["git", "-C", src, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip() if git else ""
ver = open(os.path.join(src, "VERSION")).read().strip() if os.path.exists(os.path.join(src, "VERSION")) else ""
json.dump({"version": ver, "commit": rev, "source": src if git else "", "installed": int(time.time())}, open(dst, "w"))
PY
for t in daimler-deploy daimler-watchdog desktop-snapshot desktop-restore; do install -m755 "$SRC/bin/$t" "$BIN/$t"; done
note "desktop: $Q/daimler   tools: $BIN"

# ------------------------------------------------------------------ Hyprland
if ! grep -q "set up by the Daimler desktop" "$H/hyprland.lua" 2>/dev/null; then
  keep "$H/hyprland.lua"; keep "$H/hyprland.conf"
  [[ -f "$H/hyprland.lua" ]] && note "your old hyprland.lua is kept in $KEEP (move your own settings to $H/custom/)"
fi
# swapped in in one step: Hyprland reloads the moment this file changes, and a moment without it
# ("cannot open hyprland.lua") left it showing an error until the next reload
if ! cmp -s "$SRC/hypr/hyprland.lua" "$H/hyprland.lua"; then
  install -m644 "$SRC/hypr/hyprland.lua" "$H/.hyprland.lua.new" && mv -f "$H/.hyprland.lua.new" "$H/hyprland.lua"
fi
for f in env variables execs general rules keybinds; do
  [[ -f "$H/custom/$f.lua" ]] || printf -- '-- Your own Hyprland %s. Loaded after Daimler'"'"'s, never changed by updates.\n' "$f" > "$H/custom/$f.lua"
done
[[ -f "$H/hypridle.conf" ]] || install -m644 "$SRC/hypr/hypridle.conf" "$H/hypridle.conf"
if ! grep -q "Daimler's backup lock screen" "$H/hyprlock.conf" 2>/dev/null; then keep "$H/hyprlock.conf"; install -m644 "$SRC/hypr/hyprlock.conf" "$H/hyprlock.conf"; fi
note "Hyprland: $H/hyprland.lua (yours: $H/custom/*.lua)"

# ------------------------------------------------------------------ apps, terminal, fonts
for f in "$SRC"/share/applications/*.desktop; do install -m644 "$f" "$DATA/applications/"; done
install -m644 "$SRC/share/kio/daimler.desktop" "$DATA/kio/servicemenus/daimler.desktop"
update-desktop-database "$DATA/applications" 2>/dev/null || true
if command -v fish >/dev/null; then mkdir -p "$CFG/fish/conf.d"; install -m644 "$SRC/share/fish/daimler-activity.fish" "$CFG/fish/conf.d/"; fi
INC="include ~/.local/state/quickshell/daimler-colors/kitty.conf"
if command -v kitty >/dev/null && ! grep -qF "$INC" "$CFG/kitty/kitty.conf" 2>/dev/null; then
  mkdir -p "$CFG/kitty"; keep "$CFG/kitty/kitty.conf"
  printf '\n# Colours from your wallpaper (Daimler)\n%s\n' "$INC" >> "$CFG/kitty/kitty.conf"
fi
font() {   # name, file name, url
  fc-list : family | grep -i "$1" >/dev/null && return 0
  mkdir -p "$DATA/fonts/$2"
  curl -fsSL -o "$DATA/fonts/$2/$2.ttf" "$3" && note "font: $1" || note "couldn't download the font $1 (install it yourself)"
}
font "Google Sans Flex" google-sans-flex "https://raw.githubusercontent.com/google/fonts/main/ofl/googlesansflex/GoogleSansFlex%5BROND,opsz,slnt,wdth,wght%5D.ttf"
font "Material Symbols Rounded" material-symbols-rounded "https://raw.githubusercontent.com/google/material-design-icons/master/variablefont/MaterialSymbolsRounded%5BFILL,GRAD,opsz,wght%5D.ttf"
fc-cache -f "$DATA/fonts" >/dev/null 2>&1 || true

# ------------------------------------------------------------------ wallpapers (once; Settings › Look shows them)
WALLS="$DATA/wallpapers/Daimler"
if [[ ! -f "$WALLS/.set-$WALL_SET" && " $* " != *" --no-wallpapers "* ]]; then
  tmp="$(mktemp -d)"
  url="${DAIMLER_WALLPAPERS_URL:-https://github.com/$REPO/releases/download/wallpapers-$WALL_SET/daimler-wallpapers-$WALL_SET.tar}"
  note "downloading Daimler's wallpapers (about 70 MB)…"
  if curl -fsSL -o "$tmp/w.tar" "$url" && echo "$WALL_SHA  $tmp/w.tar" | sha256sum -c --status; then
    mkdir -p "$tmp/x" && tar -xf "$tmp/w.tar" -C "$tmp/x" --no-same-owner \
      && rm -rf "$WALLS" && mkdir -p "$(dirname "$WALLS")" && mv "$tmp/x" "$WALLS" && touch "$WALLS/.set-$WALL_SET" \
      && note "wallpapers: $WALLS"   # the folder is Daimler's: a newer set replaces the old one
  else
    note "couldn't download the wallpapers (run ./install.sh again later; your own go in ~/Pictures/Wallpapers)"
  fi
  rm -rf "$tmp"
fi

# ------------------------------------------------------------------ colours, and go
python3 -I "$Q/daimler/scripts/theme.py" init >/dev/null 2>&1 || note "colours: they'll be made when Daimler starts"
[[ -d "$KEEP" ]] && note "replaced files are kept in $KEEP"
bold "Done."
if [[ -n "${DAIMLER_UPDATE:-}" && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  # updating from Settings: Hyprland reads its config again, and a few seconds later (once Settings
  # has said "Updated") Daimler restarts as the new version. daimler-watchdog knows it's on purpose,
  # and puts the previous version back if the new one doesn't show up.
  hyprctl reload >/dev/null 2>&1 || true
  setsid -f bash -c 'sleep 4
    touch "${XDG_RUNTIME_DIR:-/tmp}/daimler-watchdog.deploy"
    pkill -f "qs -c daimler$"; sleep 5
    pgrep -f "qs -c daimler$" >/dev/null || { cd "$HOME" && exec env MALLOC_CONF=narenas:2,dirty_decay_ms:1000,muzzy_decay_ms:0 setsid qs -c daimler; }' >/dev/null 2>&1 < /dev/null
  note "Daimler restarts as the new version in a few seconds."
elif [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  note "Log out and back in to start Daimler (or now: hyprctl reload; qs -c daimler & disown)."
else
  note "Log in to Hyprland to start Daimler."
fi
note "Optional: the login screen (sddm/install.sh, needs root); the Atlas voice assistant (separate)."
