#!/usr/bin/env bash
# Your picture (Settings → Lock & login, mockup 19): crops the chosen square and saves it at 512 × 512.
#   picture.sh set SOURCE X Y SIDE   → an animated GIF stays a GIF; anything else, png. Prints {"picture": path}
#   picture.sh remove                → deletes the copies (and ~/.face if this script left it)
# A new name every time (AnimatedImage keeps reading a file that gets overwritten) and deletes the old ones.
# ~/.face = first frame as png, for other apps.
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
    echo "usage: picture.sh set SOURCE X Y SIDE | remove" >&2
    exit 2
    ;;
esac
