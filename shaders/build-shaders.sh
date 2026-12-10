#!/usr/bin/env bash
# Compile the glass shaders (Qt 6 needs them pre-built as .qsb). Run after editing a .frag.
set -e
cd "$(dirname "$0")"
QSB=$(command -v qsb || echo /usr/lib/qt6/bin/qsb)
for f in *.frag; do
    "$QSB" --glsl "100es,120,150" --hlsl 50 --msl 12 --qt6 -o "$f.qsb" "$f"
done
echo "shaders built"
