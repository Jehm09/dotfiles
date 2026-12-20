#!/usr/bin/env bash
# Resize the active image viewer window ("Shell Image") to <width> <height> keeping its center,
# without leaving its monitor. Used when the image is rotated: the window is floating, so Hyprland
# decides its size. Does nothing if the active window is not a viewer.
#   viewer-refit.sh <width> <height>
set -euo pipefail
W=$1 H=$2

win=$(hyprctl activewindow -j)
[ "$(jq -r .title <<<"$win")" = "Shell Image" ] || exit 0
read -r addr x y w h mon < <(jq -r '"\(.address) \(.at[0]) \(.at[1]) \(.size[0]) \(.size[1]) \(.monitor)"' <<<"$win")
read -r mx my mw mh < <(hyprctl monitors -j | jq -r --argjson m "$mon" \
    '.[] | select(.id == $m) | "\(.x) \(.y) \((.width / .scale) | floor) \((.height / .scale) | floor)"')

clamp() { local v=$1 lo=$2 hi=$3; (( v < lo )) && v=$lo; (( v > hi )) && v=$hi; echo "$v"; }
nx=$(clamp $(( x + (w - W) / 2 )) "$mx" $(( mx + mw - W )))
ny=$(clamp $(( y + (h - H) / 2 )) "$my" $(( my + mh - H )))

hyprctl dispatch "hl.dsp.window.resize({ x = $W, y = $H, window = \"address:$addr\" })" >/dev/null
hyprctl dispatch "hl.dsp.window.move({ x = $nx, y = $ny, window = \"address:$addr\" })" >/dev/null
