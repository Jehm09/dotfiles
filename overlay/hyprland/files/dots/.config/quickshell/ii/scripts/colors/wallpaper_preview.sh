#!/usr/bin/env bash
# Miniatura del fondo actual para la vista previa de Settings → Quick. Los fondos escalados pesan 10+ MB
# (4K+ en PNG) y decodificarlos enteros dejaba un instante en negro al abrir Settings.
# $1 = imagen. Escribe preview.txt con dos líneas: la imagen y su miniatura.
img=$1
[[ -f "$img" ]] || exit 0
case "${img,,}" in *.mp4|*.webm|*.mkv|*.avi|*.mov|*.gif) exit 0 ;; esac
dir="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/wallpaper"
key=$(printf '%s:%s' "$img" "$(stat -c %Y "$img")" | sha1sum | cut -c1-16)
thumb="$dir/preview-$key.jpg"
mkdir -p "$dir"
if [[ ! -f "$thumb" ]]; then
    magick "$img[0]" -resize '960x540^' -quality 88 "$thumb.tmp.jpg" 2>/dev/null && mv -- "$thumb.tmp.jpg" "$thumb" || exit 1
    # Solo se guarda la del fondo actual.
    for old in "$dir"/preview-*.jpg; do
        [[ "$old" != "$thumb" ]] && rm -f -- "$old"
    done
fi
printf '%s\n%s\n' "$img" "$thumb" > "$dir/preview.txt"
