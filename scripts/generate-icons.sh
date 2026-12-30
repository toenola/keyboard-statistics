#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../Resources/Icons"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for svg in C-*.svg; do
    name=${svg%.svg}
    icons="$tmp/$name.iconset"
    mkdir "$icons"
    sips -s format png "$svg" --out "$tmp/base.png" >/dev/null
    for size in 16 32 128 256 512; do
        for scale in 1 2; do
            suffix=""
            if [[ $scale == 2 ]]; then suffix="@2x"; fi
            px=$((size * scale))
            sips -z "$px" "$px" "$tmp/base.png" --out "$icons/icon_${size}x${size}$suffix.png" >/dev/null
        done
    done
    iconutil -c icns "$icons" -o "$name.icns"
done
