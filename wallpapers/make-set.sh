#!/usr/bin/env bash
# Build the wallpaper download: ./make-set.sh <photos folder> <out.tar>
# (renders the drawn ones at 8K, adds the photos and CREDITS.md, prints the sha256 for install.sh)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; photos="$(cd "$1" && pwd)"; out="$(realpath -m "$2")"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
python3 -I "$here/render.py" --out "$tmp" >/dev/null
cp "$photos"/*.jpg "$here/CREDITS.md" "$tmp/"
tar -cf "$out" -C "$tmp" --owner=0 --group=0 --sort=name --mtime=2026-12-10 .
du -h "$out"; sha256sum "$out"
