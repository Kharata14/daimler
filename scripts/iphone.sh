#!/usr/bin/env bash
# iPhone notifications on the island. KDE Connect can't get them from an iPhone (iOS doesn't allow it),
# so Daimler uses ancs-client (MIT, by Christian Fochler, https://codeberg.org/chf/ancs-client): it
# receives them over Bluetooth the way a smartwatch does, no app on the iPhone needed.
# There's no Arch package, so this builds that exact release from its source (checked by its commit).
#
#   iphone.sh status     {"installed", "running", "phones": [{"name", "connected"}]}
#   iphone.sh install    build and set it up (asks for the password once if Rust isn't installed)
#   iphone.sh pair       make this computer visible to the iPhone for 2 minutes (the PIN shows as a notification)
#   iphone.sh remove     stop it and take it away again
set -euo pipefail

VERSION=v1.1.4
COMMIT=3af8b54c65a80667b035942a84c6d6c3c35cae0a
REPO=https://codeberg.org/chf/ancs-client.git
BIN="$HOME/.local/bin/ancs-client"
UNIT="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/ancs-client.service"
DBUS="${XDG_DATA_HOME:-$HOME/.local/share}/dbus-1/services/de.christianfochler.AncsClient.service"
DESKTOP="${XDG_DATA_HOME:-$HOME/.local/share}/applications/de.christianfochler.AncsClient.desktop"

say() { printf '%s\n' "$*"; }
ancs() { if command -v ancs-client >/dev/null 2>&1; then command ancs-client "$@"; else "$BIN" "$@"; fi; }
have() { command -v ancs-client >/dev/null 2>&1 || [[ -x "$BIN" ]]; }

case "${1:-}" in
status)
  if ! have; then say '{"installed": false, "running": false, "phones": []}'; exit 0; fi
  ancs status --json 2>/dev/null | python3 -I -c '
import json, sys
try:
    s = json.load(sys.stdin)
except Exception:
    s = None
phones = [{"name": p.get("name", "iPhone"), "connected": bool(p.get("connected"))} for p in (s or {}).get("phones", [])]
print(json.dumps({"installed": True, "running": s is not None, "phones": phones}))' \
    || say '{"installed": true, "running": false, "phones": []}'
  ;;

install)
  say "Setting up iPhone notifications (ancs-client $VERSION)"
  for c in git curl; do command -v $c >/dev/null || { say "Needs $c: sudo pacman -S $c"; exit 1; }; done
  if ! command -v cargo >/dev/null; then
    say "Installing Rust to build it (asks for your password)…"
    pkexec pacman -S --needed --noconfirm rust
  fi
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  say "Downloading its source…"
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$VERSION" "$REPO" "$T/src"
  got=$(git -C "$T/src" rev-parse HEAD)
  [[ "$got" == "$COMMIT" ]] || { say "The download isn't the release Daimler expects ($got): stopping."; exit 1; }
  say "Building it (a few minutes the first time)…"
  (cd "$T/src" && cargo build --release --locked --quiet -p ancs_client)
  install -Dm755 "$T/src/target/release/ancs-client" "$BIN"
  # its own service files, pointed at ~/.local/bin
  mkdir -p "$(dirname "$UNIT")" "$(dirname "$DBUS")" "$(dirname "$DESKTOP")"
  sed "s|/usr/bin/ancs-client|$BIN|g" "$T/src/packaging/ancs-client.service" > "$UNIT"
  sed "s|/usr/bin/ancs-client|$BIN|g" "$T/src/packaging/de.christianfochler.AncsClient.service" > "$DBUS"
  install -m644 "$T/src/packaging/de.christianfochler.AncsClient.desktop" "$DESKTOP"
  systemctl --user daemon-reload
  systemctl --user enable --now ancs-client.service
  say "Done. Next: Settings › Phone › iPhone › Pair."
  ;;

pair)
  have || { say "Not set up yet: iphone.sh install"; exit 1; }
  systemctl --user start ancs-client.service 2>/dev/null || true
  exec_out=$(ancs pair --timeout 120 2>&1) || { say "$exec_out"; exit 1; }
  say "$exec_out"
  ;;

remove)
  systemctl --user disable --now ancs-client.service 2>/dev/null || true
  rm -f "$UNIT" "$DBUS" "$DESKTOP" "$BIN"
  systemctl --user daemon-reload
  say "Removed. (Forget this computer on the iPhone too: Settings › Bluetooth.)"
  ;;

*)
  sed -n '2,12p' "$0"; exit 1 ;;
esac
