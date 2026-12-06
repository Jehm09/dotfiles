#!/usr/bin/env bash
# Abre un archivo en el editor de código, sin preguntar (xdg-open a veces ofrecía elegir y salía Neovim).
# Zed primero, en la ventana que ya esté abierta (-e); si no hay ninguna, abre una. Sin Zed, el primero
# disponible de la misma lista que Super+C (codeEditor en hypr/hyprland/variables.lua).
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
