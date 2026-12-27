#!/bin/sh
# Copied passwords clear themselves (Settings › Privacy & security). Run for each clipboard change by
#   wl-paste --watch sh clipguard.sh <seconds>
# Password managers mark what they copy as secret (wl-paste then sets CLIPBOARD_STATE=sensitive; the
# clipboard history leaves those out by itself). After <seconds>, if nothing new was copied since,
# the clipboard is emptied. The content itself is read and thrown away, never kept anywhere.
cat >/dev/null
M="${XDG_RUNTIME_DIR:-/tmp}/daimler-clipguard"
t=$(date +%s%N)
( umask 077; echo "$t" > "$M" )
[ "$CLIPBOARD_STATE" = "sensitive" ] || exit 0
echo secret
( sleep "${1:-30}"; [ "$(cat "$M" 2>/dev/null)" = "$t" ] && wl-copy --clear && echo cleared ) &
