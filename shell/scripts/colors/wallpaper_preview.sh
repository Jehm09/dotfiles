#!/usr/bin/env bash
# Thumbnail of the current wallpaper for the Settings → Quick preview. Upscaled wallpapers weigh 10+ MB
# (4K+ PNG) and decoding them in full left a black flash when opening Settings.
# $1 = image. Writes preview.txt with two lines: the image and its thumbnail.
img=$1
[[ -f "$img" ]] || exit 0
case "${img,,}" in *.mp4|*.webm|*.mkv|*.avi|*.mov|*.gif) exit 0 ;; esac
dir="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/wallpaper"
key=$(printf '%s:%s' "$img" "$(stat -c %Y "$img")" | sha1sum | cut -c1-16)
thumb="$dir/preview-$key.jpg"
mkdir -p "$dir"
if [[ ! -f "$thumb" ]]; then
    magick "$img[0]" -resize '960x540^' -quality 88 "$thumb.tmp.jpg" 2>/dev/null && mv -- "$thumb.tmp.jpg" "$thumb" || exit 1
    # Only the current wallpaper's one is kept.
    for old in "$dir"/preview-*.jpg; do
        [[ "$old" != "$thumb" ]] && rm -f -- "$old"
    done
fi
printf '%s\n%s\n' "$img" "$thumb" > "$dir/preview.txt"
