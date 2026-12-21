#!/usr/bin/env bash
# Wallpapers far bigger than the screens (e.g. upscaled 4×) can't be shown: Qt refuses to decode an
# image over 256 MB. For each one, print "original|copy to show"; images that are already a sane size
# print themselves. The copy covers <width>x<height> (twice the largest monitor) and is cached in
# ~/.cache/shell/wallpapers. Pass every wallpaper in use: copies of the others are listed as unused,
# and deleted only with --prune (what the shell does).
#   wallpaper-fit.sh [--prune] <width> <height> <image>...
set -uo pipefail
prune=0; [ "${1:-}" = --prune ] && { prune=1; shift; }
W=$1 H=$2; shift 2
cache="${XDG_CACHE_HOME:-$HOME/.cache}/shell/wallpapers"
declare -A keep

# libvips reduce en ~1 s lo que a ImageMagick le toma 10-20 s (decodifica la imagen entera)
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
        # Cubre W×H sin recortar: el lado que sobra queda más largo
        if (( iw * H >= ih * W )); then tw=$(( (iw * H + ih - 1) / ih )); th=$H; else tw=$W; th=$(( (ih * W + iw - 1) / iw )); fi
        shrink "$img" "$out.tmp.$ext" "$tw" "$th" && mv "$out.tmp.$ext" "$out" || { rm -f "$out.tmp.$ext"; echo "$img|$img"; continue; }
    fi
    echo "$img|$out"
done

# Copias de fondos que ya no están puestos (solo los nombres que genera este script)
for f in "$cache"/*; do
    [[ $(basename "$f") =~ ^[0-9a-f]{16}\.(png|jpg)$ ]] && [ -z "${keep[$f]:-}" ] || continue
    if (( prune )); then rm -f "$f"; else echo "unused (delete with --prune): $f" >&2; fi
done
