#!/bin/sh
# Pictures for the island: every picture copied to the clipboard (screenshots go there) is saved
# under ~/.cache/daimler/snaps, and every new file in ~/Pictures/Screenshots is announced.
# Prints lines: "clip <path> <shot|pic>" or "file <path>".
D="$HOME/.cache/daimler/snaps"; mkdir -p "$D"
S="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"; mkdir -p "$S"
# everything below stops with Daimler (no watchers left behind after a restart)
killtree() { for c in $(pgrep -P "$1"); do killtree "$c"; done; kill "$1" 2>/dev/null; }
stopall() { for c in $(pgrep -P $$); do killtree "$c"; done; exit 0; }
trap stopall TERM INT HUP
setpriv --pdeathsig KILL inotifywait -mq -e close_write,moved_to --format '%w%f' "$S" | while read -r f; do echo "file $f"; done &
# the newest 20 kept
setpriv --pdeathsig KILL wl-paste --type image --watch sh -c '
  f="$1/clip-$(date +%Y%m%d-%H%M%S%N | cut -c1-18)"
  cat > "$f"
  [ -s "$f" ] || { rm -f "$f"; exit 0; }            # nothing there (the watcher starting up)
  case "$(file -b --mime-type "$f")" in               # the right extension for what it really is
    image/png) mv "$f" "$f.png"; f="$f.png" ;; image/jpeg) mv "$f" "$f.jpg"; f="$f.jpg" ;;
    image/webp) mv "$f" "$f.webp"; f="$f.webp" ;; image/gif) mv "$f" "$f.gif"; f="$f.gif" ;;
    image/*) mv "$f" "$f.img"; f="$f.img" ;; *) rm -f "$f"; exit 0 ;;
  esac
  kind=pic; pgrep -x "grim|hyprshot|slurp|grimblast|wayfreeze" >/dev/null && kind=shot
  [ $(( $(date +%s) - $(stat -c %Y "${XDG_RUNTIME_DIR:-/tmp}/daimler-shot" 2>/dev/null || echo 0) )) -lt 15 ] && kind=shot
  echo "clip $f $kind"
  ls -1t "$1"/clip-* 2>/dev/null | tail -n +21 | xargs -r rm -f
' _ "$D" &
wait   # until Daimler goes: it starts this with a parent-death signal (TERM), which runs stopall
stopall
