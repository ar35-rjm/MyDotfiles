#!/usr/bin/env bash
# Draw one 16:9 tile for the image pickers in theme.sh. rofi runs this in the background
# (-preview-cmd) and caches the result under the whole <stamp>:<palette>:<wallpaper> string.
#
# Usage: thumbnail.sh <stamp>:<palette file>:<wallpaper file> <output file>
#   wallpaper only          the image, cropped to fill the tile
#   palette and wallpaper   the same, with the accent colors along the bottom edge
#   palette only            a code mock-up in the scheme's own colors, in place of the image
set -euo pipefail

IFS=: read -r _ palette wallpaper <<< "$1"
out="$2"
w=640 h=360 strip=28 radius=20
draw=""

if [[ -n "$palette" ]]; then
    declare -A color=()
    while IFS='=' read -r key value; do
        key="${key//[[:space:]]/}"
        [[ -z "$key" || "$key" == \#* ]] || color["$key"]="#${value//[[:space:]]/}"
    done < "$palette"

    if [[ -z "$wallpaper" ]]; then
        # x, y, width and color of every "word" in the mock-up, one line of code per row
        words=(
            "48 61 84 purple"  "148 61 140 blue"   "304 61 60 fg"
            "96 109 72 red"    "184 109 176 fg"    "376 109 84 orange"
            "96 157 132 aqua"  "244 157 188 green"
            "144 205 96 yellow" "256 205 72 fg"    "344 205 132 blue"
            "48 253 60 purple"
        )
        for word in "${words[@]}"; do
            read -r x y width name <<< "$word"
            draw+=" fill ${color[$name]} roundrectangle $x,$y $((x + width)),$((y + 17)) 9,9"
        done
    fi

    accents=(red orange yellow green aqua blue purple)
    for i in "${!accents[@]}"; do
        draw+=" fill ${color[${accents[i]}]}"
        draw+=" rectangle $((i * w / 7)),$((h - strip)) $(((i + 1) * w / 7)),$h"
    done
fi

if [[ -n "$wallpaper" ]]; then
    base=(-define "jpeg:size=$((w * 2))x$((h * 2))" "${wallpaper}[0]"
        -thumbnail "${w}x${h}^" -gravity center -extent "${w}x${h}" -gravity none)
else
    base=(-size "${w}x${h}" "xc:${color[bg0]}")
fi

# Write to a temporary file first: a half-written tile would stay in rofi's cache for good.
tmp="$out.$$"
trap 'rm -f "$tmp"' EXIT
magick -limit thread 1 "${base[@]}" -alpha set ${draw:+-draw "$draw"} \
    \( +clone -alpha transparent -fill white \
       -draw "roundrectangle 0,0 $((w - 1)),$((h - 1)) $radius,$radius" \) \
    -compose DstIn -composite "png:$tmp"
mv -f "$tmp" "$out"
