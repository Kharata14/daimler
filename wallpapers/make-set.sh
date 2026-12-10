#!/usr/bin/env bash
# Build the wallpaper download: ./make-set.sh <folder of originals> <out.tar>
# Each original is resized to at most 7680 px wide (never enlarged); CREDITS.md goes along.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; src="$(cd "$1" && pwd)"; out="$(realpath -m "$2")"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
for f in "$src"/*.orig; do
  n="$(basename "$f" .orig)"
  magick "$f" -auto-orient -colorspace sRGB -resize '7680x>' -strip -quality 92 "$tmp/$n.jpg"
done
cp "$here/CREDITS.md" "$tmp/"
tar -cf "$out" -C "$tmp" --owner=0 --group=0 --sort=name --mtime=2026-12-10 .
du -h "$out"; sha256sum "$out"
