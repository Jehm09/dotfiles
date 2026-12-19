#!/usr/bin/env bash
# Recognize the text in a region of a screenshot and copy it to the clipboard.
#   ocr-region.sh <image> <WxH+X+Y>
# The image is always deleted. Each run goes to ocr.log next to it and ends in a
# notification, so a failure is visible instead of leaving the clipboard silently untouched.
set -uo pipefail

img=${1:?usage: ocr-region.sh <image> <WxH+X+Y>}
geometry=${2:?usage: ocr-region.sh <image> <WxH+X+Y>}
log="$(dirname "$img")/ocr.log"
work=$(mktemp --suffix=.png)
trap 'rm -f "$img" "$work"' EXIT
exec 2>>"$log"
echo "--- $(date '+%F %T') $img $geometry" >&2

notify() { notify-send -a 'Text recognition' -i edit-copy "$@" || true; }

# Gris + texto oscuro sobre fondo claro + escalado: tesseract rinde mejor con texto de UI chico
if ! magick "$img" -crop "$geometry" +repage -colorspace Gray "$work"; then
    notify 'Text recognition failed' 'Could not crop the screenshot'
    exit 1
fi
mean=$(magick "$work" -format '%[fx:mean]' info:)
negate=$(awk -v m="$mean" 'BEGIN { if (m < 0.5) print "-negate" }')
magick "$work" $negate -resize 300% "$work"

# osd solo detecta orientación; como idioma de reconocimiento empeora el resultado
langs=$(tesseract --list-langs 2>/dev/null | awk 'NR > 1 && $1 != "osd" { print $1 }' | paste -sd+)
text=$(tesseract "$work" stdout -l "${langs:-eng}" | sed -e 's/[[:space:]]*$//' -e '/./,$!d')

if [[ -z ${text//[[:space:]]/} ]]; then
    echo "no text found" >&2
    notify 'No text found' 'The selected region has no readable text'
    exit 0
fi

if ! printf '%s' "$text" | wl-copy; then
    notify 'Text recognition failed' 'Could not copy the text to the clipboard'
    exit 1
fi
echo "copied ${#text} chars" >&2
notify 'Text copied' "$(printf '%s' "$text" | head -c 120)"
