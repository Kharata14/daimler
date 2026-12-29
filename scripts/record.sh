#!/usr/bin/env bash
# Screen recording for Daimler. Run it once to start, again to stop.
#   record.sh               choose a region
#   record.sh --sound       a region, with the sound your computer plays
#   record.sh --fullscreen  the whole screen you're on (can be combined with --sound)
#   record.sh --region "X,Y WxH"
# Saved in your Videos folder as recording_<date>.mp4. Needs wf-recorder and slurp.
if pgrep -x wf-recorder >/dev/null; then
  pkill -INT -x wf-recorder   # (the island says when it's saved: services/Trim.qml)
  exit 0
fi
dir="$(xdg-user-dir VIDEOS 2>/dev/null)"; [[ -n "$dir" && "$dir" != "$HOME" ]] || dir="$HOME/Videos"
mkdir -p "$dir" && cd "$dir" || exit 1
sound=0 full=0 region=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --sound) sound=1 ;;
    --fullscreen) full=1 ;;
    --region) region="$2"; shift ;;
  esac
  shift
done
file="recording_$(date '+%Y-%m-%d_%H.%M.%S').mp4"
args=(--pixel-format yuv420p -f "./$file" -t)
if (( full )); then
  args+=(-o "$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')")
else
  [[ -n "$region" ]] || region="$(slurp 2>/dev/null)" || { notify-send -a Recorder "Recording cancelled"; exit 1; }
  args+=(--geometry "$region")
fi
if (( sound )); then   # what the speakers play: the default output's monitor
  mon="$(pactl get-default-sink 2>/dev/null).monitor"
  pactl list short sources | cut -f2 | grep -qx "$mon" || mon="$(pactl list short sources | cut -f2 | grep '\.monitor$' | head -1)"
  args+=(--audio="$mon")
fi
notify-send -a Recorder "Recording" "$file"
printf '%s' "$PWD/$file" > "${XDG_RUNTIME_DIR:-/tmp}/daimler-recording"
exec wf-recorder "${args[@]}"
