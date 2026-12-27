#!/bin/sh
# Microphones off while the screen is locked (Settings › Privacy & security), back on after.
#   lockmute.sh mute [pattern]     mute every mic that's on, and remember which
#   lockmute.sh restore            unmute the ones it muted (never one you had muted yourself)
# The list lives in /run (gone after a reboot), so a crash while locked still restores them later.
# pattern: only sources whose name matches (for tests)
F="${XDG_RUNTIME_DIR:-/tmp}/daimler-lock-muted"
case "$1" in
  mute)
    pactl list short sources 2>/dev/null | awk '{print $2}' | grep -v '\.monitor$' | grep -E -- "${2:-.}" | while read -r s; do
      [ "$(pactl get-source-mute "$s" 2>/dev/null | awk '{print $2}')" = "no" ] || continue
      pactl set-source-mute "$s" 1 && printf '%s\n' "$s" >> "$F"
    done ;;
  restore)
    [ -f "$F" ] || exit 0
    sort -u "$F" | while read -r s; do pactl set-source-mute "$s" 0 2>/dev/null; done
    rm -f "$F" ;;
  *) echo "usage: lockmute.sh mute|restore"; exit 2 ;;
esac
