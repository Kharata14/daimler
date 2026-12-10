#!/usr/bin/env bash
# Search what's in a part of the screen with Google Lens: choose a region, it opens in the browser.
# The picture is uploaded to uguu.se (a temporary file host, files expire) so Lens can read it.
img="$(mktemp --suffix .png)"; trap 'rm -f "$img"' EXIT
ok="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/daimler-lens-ok"
if [[ ! -f "$ok" ]]; then   # the first time: say what happens to the picture, and only go on if you agree
  kdialog --title "Search the screen" --yes-label "Upload and search" --no-label "Cancel" --yesno \
"To search with Google Lens, the part of the screen you choose is uploaded to uguu.se,
a public file host (the link is hard to guess and expires after a few hours), and Google
Lens opens it.

Don't use it on anything private: passwords, messages, documents.
(Asked once: after you agree, Super+Shift+A searches right away.)" || exit 0
  mkdir -p "$(dirname "$ok")" && touch "$ok"
fi
region="$(slurp 2>/dev/null)" || exit 0
grim -g "$region" "$img" || exit 1
url="$(curl -sf -F "files[]=@$img" https://uguu.se/upload | jq -r '.files[0].url // empty')"
[[ -n "$url" ]] || { notify-send -a Daimler "Couldn't search the screen" "The upload didn't work. Check the internet connection."; exit 1; }
xdg-open "https://lens.google.com/uploadbyurl?url=$(jq -rn --arg u "$url" '$u|@uri')"
