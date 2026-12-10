#!/bin/sh
# Daimler login screen for SDDM. Run as root (Daimler Settings does it through pkexec).
#   install.sh install <wallpaper>   copy the theme + wallpaper, make it the login screen
#   install.sh remove                back to SDDM's default look (theme files stay)
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
DEST=/usr/share/sddm/themes/daimler
CONF=/etc/sddm.conf.d/10-daimler-theme.conf
case "$1" in
  install)
    rm -rf "$DEST"; mkdir -p "$DEST"
    cp "$HERE/daimler/Main.qml" "$HERE/daimler/metadata.desktop" "$HERE/daimler/theme.conf" "$DEST/"
    if [ -n "$2" ] && [ -f "$2" ]; then
      ext="${2##*.}"; cp "$2" "$DEST/background.$ext"
      sed -i "s|^background=.*|background=background.$ext|" "$DEST/theme.conf"
    fi
    chmod -R a+rX "$DEST"
    mkdir -p /etc/sddm.conf.d
    printf '[Theme]\nCurrent=daimler\n' > "$CONF"
    ;;
  remove) rm -f "$CONF" ;;
  *) echo "usage: install.sh install <wallpaper> | remove"; exit 2 ;;
esac
