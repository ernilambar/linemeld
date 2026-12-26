#!/bin/sh
# Regenerates assets/icon.icns, assets/icon.png, and assets/icon-128.png from the SVG masters.
# 16 and 32 px use icon-small.svg, which has no frame and a larger letter.
# sips ignores SVG filters, so avoid them in the artwork.
set -eu

ASSETS=$(CDPATH= cd -- "$(dirname -- "$0")/../assets" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
SET="$WORK/icon.iconset"
mkdir "$SET"

sips -s format png "$ASSETS/icon.svg" --out "$WORK/large.png" >/dev/null
sips -s format png "$ASSETS/icon-small.svg" --out "$WORK/small.png" >/dev/null

# resize <source> <pixels> <output>
resize() { sips -z "$2" "$2" "$WORK/$1.png" --out "$3" >/dev/null; }

resize small 16 "$SET/icon_16x16.png"
resize small 32 "$SET/icon_16x16@2x.png"
resize small 32 "$SET/icon_32x32.png"
resize large 64 "$SET/icon_32x32@2x.png"
for size in 128 256 512; do
  resize large "$size" "$SET/icon_${size}x${size}.png"
  resize large "$((size * 2))" "$SET/icon_${size}x${size}@2x.png"
done

iconutil -c icns "$SET" -o "$ASSETS/icon.icns"
resize large 512 "$ASSETS/icon.png"
resize large 128 "$ASSETS/icon-128.png"
