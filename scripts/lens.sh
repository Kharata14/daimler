#!/usr/bin/env bash
# Search what's in a part of the screen with Google Lens: choose a region, it opens in the browser.
# The picture is uploaded to uguu.se (a temporary file host, files expire) so Lens can read it.
img="$(mktemp --suffix .png)"; trap 'rm -f "$img"' EXIT
region="$(slurp 2>/dev/null)" || exit 0
grim -g "$region" "$img" || exit 1
url="$(curl -sf -F "files[]=@$img" https://uguu.se/upload | jq -r '.files[0].url // empty')"
[[ -n "$url" ]] || { notify-send -a Daimler "Couldn't search the screen" "The upload didn't work. Check the internet connection."; exit 1; }
xdg-open "https://lens.google.com/uploadbyurl?url=$(jq -rn --arg u "$url" '$u|@uri')"
