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
    pic=""; ext=""
    if [ -n "$2" ] && [ -f "$2" ]; then
      ext="$(printf %s "${2##*.}" | tr 'A-Z' 'a-z')"
      case "$ext" in jpg|jpeg|png|webp|bmp|jxl|avif) ;; *) echo "not a picture: $2"; exit 2 ;; esac
      pic="$(mktemp)"; trap 'rm -f "$pic"' EXIT
      # read as you, not as root: only a picture you can open yourself ends up on the login screen
      if [ -n "$PKEXEC_UID" ]; then
        setpriv --reuid="$PKEXEC_UID" --regid="$(id -g "$PKEXEC_UID")" --init-groups cat -- "$2" > "$pic"
      else cat -- "$2" > "$pic"; fi
    fi
    rm -rf "$DEST"; mkdir -p "$DEST"
    cp "$HERE/daimler/Main.qml" "$HERE/daimler/metadata.desktop" "$HERE/daimler/theme.conf" "$DEST/"
    if [ -n "$pic" ]; then
      install -m644 "$pic" "$DEST/background.$ext"
      sed -i "s|^background=.*|background=background.$ext|" "$DEST/theme.conf"
    fi
    chmod -R a+rX "$DEST"
    mkdir -p /etc/sddm.conf.d
    printf '[Theme]\nCurrent=daimler\n' > "$CONF"
    ;;
  remove) rm -f "$CONF" ;;
  *) echo "usage: install.sh install <wallpaper> | remove"; exit 2 ;;
esac
