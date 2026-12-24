#!/usr/bin/env bash
# Super+Shift+A when the shell isn't running: crops with slurp and searches it in Google Lens
# (same lens-search.sh as the shell's picker).
lens="$(dirname "$(readlink -f "$0")")/lens-search.sh"
img=$(mktemp --suffix=.png)
grim -g "$(slurp)" "$img" && bash "$lens" "$img"
rm -f "$img"
