#!/usr/bin/env bash
# Remove the Daimler desktop and put back what install.sh replaced.
#
#   ./uninstall.sh           remove Daimler, keep your Daimler settings (pins, theme…) for a reinstall
#   ./uninstall.sh --purge   also remove your Daimler settings and caches
#
# Nothing is deleted: everything taken away goes to ~/.local/share/daimler/removed-<date>/ (delete that
# folder yourself once you're happy). Your own Hyprland settings in ~/.config/hypr/custom/ stay, and so do
# the fonts and the packages (remove those with pacman if you want).
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
Q="$CFG/quickshell"; H="$CFG/hypr"; BIN="$HOME/.local/bin"
OUT="$DATA/daimler/removed-$(date +%Y%m%d-%H%M%S)"
PURGE=0; [[ "${1:-}" == "--purge" ]] && PURGE=1
note() { printf '  %s\n' "$*"; }

away() {   # move a file/folder into $OUT, keeping its path under your home
  [[ -e "$1" || -L "$1" ]] || return 0
  local rel="${1#"$HOME"/}"
  mkdir -p "$OUT/$(dirname "$rel")"
  mv "$1" "$OUT/$rel"
}
original() {   # the copy install.sh kept the first time it replaced this file (empty if none)
  local rel="${1#"$HOME"/}" d
  for d in $(ls -d "$DATA"/daimler/replaced-* 2>/dev/null | sort); do
    [[ -e "$d/$rel" ]] && { echo "$d/$rel"; return 0; }
  done
  return 0
}
put_back() {   # Daimler's file goes away; your original comes back if there was one
  local o; o="$(original "$1")"
  away "$1"
  if [[ -n "$o" ]]; then cp -a "$o" "$1"; note "put back your $(basename "$1")"; fi
}

printf '\033[1mRemoving Daimler\033[0m\n'

# stop it (and its watchdog, so it isn't started again)
if [[ -z "${DAIMLER_TEST:-}" ]]; then   # (DAIMLER_TEST: a test run in another home, leave the real one alone)
  pkill -f "daimler-watchdog" 2>/dev/null || true
  pkill -f "qs -c daimler$" 2>/dev/null || true
fi

# Hyprland: the files Daimler set up
grep -q "set up by the Daimler desktop" "$H/hyprland.lua" 2>/dev/null && put_back "$H/hyprland.lua"
[[ -e "$H/hyprland.conf" ]] || { o="$(original "$H/hyprland.conf")"; [[ -n "$o" ]] && cp -a "$o" "$H/hyprland.conf" && note "put back your hyprland.conf"; } || true
grep -q "Daimler's backup lock screen" "$H/hyprlock.conf" 2>/dev/null && put_back "$H/hyprlock.conf"
cmp -s "$H/hypridle.conf" "$SRC/hypr/hypridle.conf" 2>/dev/null && away "$H/hypridle.conf"
grep -q "daimler:" "$H/hypridle.conf" 2>/dev/null && note "your hypridle.conf still calls Daimler's lock screen: change it to hyprlock"

# the desktop, its tools and app entries
away "$Q/daimler"; away "$Q/daimler.good"
for t in daimler-deploy daimler-watchdog desktop-snapshot desktop-restore; do away "$BIN/$t"; done
for f in "$SRC"/share/applications/*.desktop; do away "$DATA/applications/$(basename "$f")"; done
away "$DATA/kio/servicemenus/daimler.desktop"
away "$CFG/fish/conf.d/daimler-activity.fish"
update-desktop-database "$DATA/applications" 2>/dev/null || true
away "$DATA/wallpapers/Daimler"
# the iPhone helper, if Settings › Phone › iPhone set it up (stopped first, then moved away like the rest)
if [[ -x "$BIN/ancs-client" ]]; then
  [[ -n "${DAIMLER_TEST:-}" ]] || systemctl --user disable --now ancs-client.service 2>/dev/null || true
  away "$BIN/ancs-client"; away "$CFG/systemd/user/ancs-client.service"
  away "$DATA/dbus-1/services/de.christianfochler.AncsClient.service"; away "$DATA/applications/de.christianfochler.AncsClient.desktop"
  [[ -n "${DAIMLER_TEST:-}" ]] || systemctl --user daemon-reload 2>/dev/null || true
fi

# kitty: just the colours line it added (the rest of your kitty.conf stays as it is)
if [[ -f "$CFG/kitty/kitty.conf" ]] && grep -q "daimler-colors/kitty.conf" "$CFG/kitty/kitty.conf"; then
  mkdir -p "$OUT/.config/kitty"; cp -a "$CFG/kitty/kitty.conf" "$OUT/.config/kitty/kitty.conf"
  sed -i '/^# Colours from your wallpaper (Daimler)$/d; /daimler-colors\/kitty.conf/d' "$CFG/kitty/kitty.conf"
  k="$(cat "$CFG/kitty/kitty.conf")"
  if [[ -n "${k//[[:space:]]/}" ]]; then printf '%s\n' "$k" > "$CFG/kitty/kitty.conf"   # and the blank line before it
  else rm "$CFG/kitty/kitty.conf"; rmdir "$CFG/kitty" 2>/dev/null || true; fi           # Daimler made it: nothing else in it
fi

# GTK colours: your own gtk.css comes back if Daimler kept it
for v in gtk-3.0 gtk-4.0; do
  f="$CFG/$v/gtk.css"
  grep -q "Made by Daimler" "$f" 2>/dev/null && away "$f"
  [[ -f "$f.before-daimler" && ! -e "$f" ]] && mv "$f.before-daimler" "$f" && note "put back your $v/gtk.css"
done

# your Daimler settings and caches
away "$STATE/daimler"                     # which version was installed, which reminders were shown
if ((PURGE)); then
  for f in "$STATE"/quickshell/daimler-*; do away "$f"; done
  away "$CACHE/daimler"
  away "$CFG/daimler"                     # your calendars' addresses (Settings › Calendar)
  note "your Daimler settings were removed too"
else
  note "kept your Daimler settings ($STATE/quickshell/daimler-*, calendars in $CFG/daimler): ./uninstall.sh --purge removes them"
fi

[[ -d "$OUT" ]] && note "everything taken away is in $OUT"
printf '\033[1mDone.\033[0m\n'
note "Log out and back in. Your own settings in $H/custom/ are still there."
