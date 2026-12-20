#!/usr/bin/env bash
# Tu foto (Settings → Lock & login, mockup 19): recorta el cuadrado elegido y lo deja en 512 × 512.
#   picture.sh set ORIGEN X Y LADO   → GIF animado sigue siendo GIF; lo demás, png. Imprime {"picture": ruta}
#   picture.sh remove                → borra las copias (y ~/.face si es la que dejó este script)
# Cada vez con un nombre nuevo (AnimatedImage sigue leyendo un archivo que se pisa) y borra las anteriores.
# ~/.face = primer cuadro en png, para otras apps.
set -euo pipefail

DIR="${XDG_DATA_HOME:-$HOME/.local/share}/shell/avatar"
FACE="$HOME/.face"

clean_except() {
    for f in "$DIR"/picture-*; do
        [[ -e "$f" && "$f" != "$1" ]] && rm -f "$f"
    done
    return 0
}

case "${1:-}" in
set)
    src="$2" x="$3" y="$4" side="$5"
    mkdir -p "$DIR"
    crop="crop=$side:$side:$x:$y,scale=512:512:flags=lanczos"
    frames=$(ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "$src" 2>/dev/null || echo 1)
    if [[ "${src,,}" == *.gif && "${frames:-1}" -gt 1 ]]; then
        out="$DIR/picture-$(date +%s%N).gif"
        ffmpeg -v error -y -i "$src" -vf "$crop,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse" "$out"
    else
        out="$DIR/picture-$(date +%s%N).png"
        ffmpeg -v error -y -i "$src" -frames:v 1 -vf "$crop" "$out"
    fi
    ffmpeg -v error -y -i "$out" -frames:v 1 -vf scale=256:256 -c:v png -f image2 "$DIR/face.png"
    cp -f "$DIR/face.png" "$FACE"
    clean_except "$out"
    jq -cn --arg p "$out" '{picture: $p}'
    ;;
remove)
    [[ -f "$FACE" && -f "$DIR/face.png" ]] && cmp -s "$FACE" "$DIR/face.png" && rm -f "$FACE"
    rm -f "$DIR/face.png"
    clean_except ""
    ;;
*)
    echo "uso: picture.sh set ORIGEN X Y LADO | remove" >&2
    exit 2
    ;;
esac
