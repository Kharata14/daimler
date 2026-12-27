#!/bin/sh
# Which programs have the camera open, printed again whenever that changes (no polling: inotify
# tells us when a camera device is opened or closed). One line per change: names, space separated.
last="x"
check() {
  now=$(for d in /dev/video*; do fuser "$d" 2>/dev/null; done | tr ' ' '\n' | grep -E '^[0-9]+$' | sort -u |
        while read -r p; do tr '\0' '\n' < "/proc/$p/comm" 2>/dev/null; done | sort -u | tr '\n' ' ')
  [ "$now" != "$last" ] && { echo "$now"; last="$now"; }
}
check
killtree() { for c in $(pgrep -P "$1"); do killtree "$c"; done; kill "$1" 2>/dev/null; }
stopall() { for c in $(pgrep -P $$); do killtree "$c"; done; exit 0; }
trap stopall TERM INT HUP
setpriv --pdeathsig KILL inotifywait -mq -e open,close_write,close_nowrite /dev/video* 2>/dev/null | while read -r _; do sleep 0.3; check; done &
wait   # until Daimler goes: it starts this with a parent-death signal (TERM), which runs stopall
stopall
