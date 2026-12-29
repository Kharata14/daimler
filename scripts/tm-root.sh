#!/bin/bash
# Time Machine, the parts that need root (run through pkexec; asks for your password).
#   tm-root.sh setup <user>        let <user> read the snapshots; hourly snapshots of /home
#   tm-root.sh undo <pkg files…>   put back the package versions from before the last update
set -u
case "${1:-}" in
  setup)
    u="${2:-}"
    [[ "$u" =~ ^[a-z_][a-z0-9_.-]*$ ]] || { echo "not a user name: $u"; exit 2; }
    for c in root home; do
      snapper -c "$c" get-config >/dev/null 2>&1 || continue
      echo "[$c] before: $(snapper -c "$c" get-config | grep -E '^(ALLOW_USERS|SYNC_ACL|TIMELINE_CREATE|TIMELINE_LIMIT_HOURLY|TIMELINE_LIMIT_DAILY) ' | tr -s ' │' ' ' | tr '\n' ';')"
      snapper -c "$c" set-config "ALLOW_USERS=$u" "SYNC_ACL=yes"
    done
    snapper -c home set-config TIMELINE_CREATE=yes TIMELINE_CLEANUP=yes TIMELINE_LIMIT_HOURLY=12 \
      TIMELINE_LIMIT_DAILY=7 TIMELINE_LIMIT_WEEKLY=4 TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_YEARLY=0
    systemctl enable --now snapper-timeline.timer snapper-cleanup.timer >/dev/null 2>&1
    snapper -c home create -d "Time Machine on" -c timeline
    echo "[home] snapshots: $(snapper -c home list | tail -n +3 | wc -l)"
    ;;
  undo)
    shift
    [ $# -gt 0 ] || exit 2
    for f in "$@"; do   # only files right in pacman's own cache (no "..", no links to somewhere else)
      n="${f#/var/cache/pacman/pkg/}"
      case "$n" in */*|"$f") n="" ;; *.pkg.tar.*) ;; *) n="" ;; esac
      [ -n "$n" ] && [ -f "$f" ] && [ ! -L "$f" ] || { echo "not a cached package: $f"; exit 2; }
    done
    pacman -U --noconfirm "$@"
    ;;
  *) echo "usage: tm-root.sh setup <user> | undo <files>"; exit 2 ;;
esac
