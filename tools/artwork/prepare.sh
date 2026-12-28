#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -O Sources/EyePet/Rendering/Bitmap.swift tools/artwork/generator/*.swift -o "$work/prepare"
cc -O2 tools/overlays/eye_overlay.c $(libpng-config --cflags --ldflags) -o "$work/overlay"
"$work/prepare" "$work"
dir="$work/slime"
for pose in eyes_base done closed; do
    "$work/overlay" "$dir/idle.png" "$dir/$pose.png" "$dir/$pose.overlay.png"
    rm "$dir/$pose.png"
done
for name in slime blue-snail; do
    mkdir -p "Characters/MapleStory/$name"
    cp "$work/$name/"* "Characters/MapleStory/$name/"
done
