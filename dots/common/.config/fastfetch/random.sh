#!/usr/bin/env bash
images=("$HOME"/.config/fastfetch/files/*)
fastfetch --logo file --logo "${images[RANDOM % ${#images[@]}]}"
