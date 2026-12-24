#!/usr/bin/env bash
# Opens a file in the code editor without asking (xdg-open sometimes offered a chooser and picked Neovim).
# Zed first, in the window already open (-e), or a new one. Without Zed, the first available
# from the same list as Super+C (codeEditor in hypr/config/variables.lua).
file=$1
for zed in zeditor zed zedit; do
    command -v "$zed" >/dev/null && exec "$zed" -e "$file"
done
for editor in windsurf antigravity code codium cursor kate gnome-text-editor; do
    command -v "$editor" >/dev/null && exec "$editor" "$file"
done
command -v nvim >/dev/null && exec kitty -1 nvim "$file"
command -v micro >/dev/null && exec kitty -1 micro "$file"
exec xdg-open "$file"
