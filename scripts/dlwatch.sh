#!/bin/sh
# New downloads for the island's shelf: prints the path of every finished download in Downloads.
# (browsers write "x.part" / "x.crdownload" and rename it when done; empty placeholders are skipped)
D="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"; mkdir -p "$D"
killtree() { for c in $(pgrep -P "$1"); do killtree "$c"; done; kill "$1" 2>/dev/null; }
stopall() { for c in $(pgrep -P $$); do killtree "$c"; done; exit 0; }
trap stopall TERM INT HUP
setpriv --pdeathsig KILL inotifywait -mq -e close_write,moved_to --format '%w%f' "$D" | while read -r f; do
  case "$(basename "$f")" in .*|*.part|*.crdownload|*.download|*.tmp|*.!qB|*.aria2) continue ;; esac
  sleep 0.4
  [ -s "$f" ] && [ ! -e "$f.part" ] && echo "$f"
done &
wait   # until Daimler goes: it starts this with a parent-death signal (TERM), which runs stopall
stopall
