#!/usr/bin/env bash
# Qt doesn't decode images over 256 MB, so a huge wallpaper (e.g. upscaled 4×) doesn't show.
# For each wallpaper prints "original|copy to show" (if it's already a good size, the copy is itself).
# The copy covers <width>x<height> (twice the largest monitor) and lives in ~/.cache/shell/wallpapers.
# Pass every wallpaper in use: copies of others are listed as leftovers and --prune deletes them.
#   wallpaper-fit.sh [--prune] <width> <height> <image>...
set -uo pipefail
prune=0; [ "${1:-}" = --prune ] && { prune=1; shift; }
W=$1 H=$2; shift 2
cache="${XDG_CACHE_HOME:-$HOME/.cache}/shell/wallpapers"
declare -A keep

# libvips downscales in ~1 s what takes ImageMagick 10-20 s (it decodes the whole image)
shrink() {  # <in> <out> <ancho> <alto>
    if command -v vipsthumbnail >/dev/null; then
        local opts='[compression=6]'; [[ $2 == *.jpg ]] && opts='[Q=95]'
        vipsthumbnail "$1" -s "$3x$4" -o "$2$opts" 2>/dev/null && return
    fi
    magick "$1[0]" -resize "$3x$4" -quality 95 "$2"
}

for img in "$@"; do
    [ -f "$img" ] || continue
    read -r iw ih < <(magick identify -ping -format '%w %h\n' "$img[0]" 2>/dev/null) || { echo "$img|$img"; continue; }
    if (( iw * ih <= W * H )); then echo "$img|$img"; continue; fi
    ext=png; [[ ${img,,} =~ \.(jpe?g|webp|avif|heic)$ ]] && ext=jpg
    out="$cache/$(printf '%s|%s|%sx%s' "$img" "$(stat -c %Y "$img")" "$W" "$H" | md5sum | cut -c1-16).$ext"
    keep[$out]=1
    if [ ! -s "$out" ]; then
        mkdir -p "$cache"
        # Covers W×H without cropping: the extra side ends up longer
        if (( iw * H >= ih * W )); then tw=$(( (iw * H + ih - 1) / ih )); th=$H; else tw=$W; th=$(( (ih * W + iw - 1) / iw )); fi
        shrink "$img" "$out.tmp.$ext" "$tw" "$th" && mv "$out.tmp.$ext" "$out" || { rm -f "$out.tmp.$ext"; echo "$img|$img"; continue; }
    fi
    echo "$img|$out"
done

# Copies of wallpapers no longer set (only names this script generates)
for f in "$cache"/*; do
    [[ $(basename "$f") =~ ^[0-9a-f]{16}\.(png|jpg)$ ]] && [ -z "${keep[$f]:-}" ] || continue
    if (( prune )); then rm -f "$f"; else echo "unused (delete with --prune): $f" >&2; fi
done
