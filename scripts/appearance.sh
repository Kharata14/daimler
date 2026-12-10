#!/bin/sh
# Apps look like Daimler: one pointer and one icon set everywhere (GTK, KDE/Qt, Xwayland, Hyprland).
# Colours are done by the wallpaper colour generator; this is the rest.
#   appearance.sh sync <cursor theme> <size> <light|dark>
#   appearance.sh text <scale>     text size in apps (1 = normal; GTK and KDE/Qt apps)
if [ "$1" = text ]; then
  sc="${2:-1}"
  gsettings set org.gnome.desktop.interface text-scaling-factor "$sc"
  pt=$(awk -v s="$sc" 'BEGIN { printf "%d", 11 * s + 0.5 }')
  kwriteconfig6 --file kdeglobals --group General --key font "Google Sans Flex,$pt,-1,5,500,0,0,0,0,0,0,0,0,0,0,1,Medium"
  exit 0
fi
[ "$1" = sync ] || exit 2
cur="$2"; size="${3:-24}"; mode="$4"
stamp="${XDG_RUNTIME_DIR:-/tmp}/daimler-appearance"
[ "$(cat "$stamp" 2>/dev/null)" = "$cur $size $mode" ] && exit 0
echo "$cur $size $mode" > "$stamp"
icons=breeze-plus-dark; [ "$mode" = light ] && icons=breeze-plus
[ -d "/usr/share/icons/$icons" ] || icons=breeze
gsettings set org.gnome.desktop.interface cursor-theme "$cur"
gsettings set org.gnome.desktop.interface cursor-size "$size"
gsettings set org.gnome.desktop.interface icon-theme "$icons"
kwriteconfig6 --file kcminputrc --group Mouse --key cursorTheme "$cur"
kwriteconfig6 --file kcminputrc --group Mouse --key cursorSize "$size"
kwriteconfig6 --file kdeglobals --group Icons --key Theme "$icons"
mkdir -p "$HOME/.icons/default"
printf '[Icon Theme]\nInherits=%s\n' "$cur" > "$HOME/.icons/default/index.theme"   # Xwayland and older apps
hyprctl setcursor "$cur" "$size" >/dev/null 2>&1
exit 0
