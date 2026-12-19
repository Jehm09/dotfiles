#!/usr/bin/env bash
# Distribución del teclado de ESTA máquina (Settings → Keybinds → Keyboard layout).
# Se guarda en ~/.config/hypr/keyboard.lua (por equipo: está en local.ignore, no viaja en el repo), en
# /etc/greetd/greeter-keyboard si es tuyo (la pantalla de login lo lee al arrancar) y se aplica al instante.
#   set_layout.sh LAYOUT [VARIANT]      p. ej. "es", "latam", "us intl"
set -euo pipefail

layout="${1:-}"
variant="${2:-}"
[[ "$layout" =~ ^[a-z]+(,[a-z]+)*$ && "$variant" =~ ^[a-z0-9_,-]*$ ]] || { echo "invalid layout: '$layout' '$variant'" >&2; exit 2; }

file="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/keyboard.lua"
lua="hl.config({ input = { kb_layout = \"$layout\", kb_variant = \"$variant\" } })"
printf '%s\n%s\n' "-- Generado por Settings → Keybinds → Keyboard layout (scripts/keyboard/set_layout.sh). Por equipo, no va al repo." "$lua" >"$file"

greeter=/etc/greetd/greeter-keyboard
if [[ -w "$greeter" ]]; then
    printf '# Teclado de la pantalla de login. Lo escribe Settings → Keybinds → Keyboard layout.\nlayout=%s\nvariant=%s\n' \
        "$layout" "$variant" >"$greeter"
fi

hyprctl eval "$lua" >/dev/null 2>&1 || hyprctl reload >/dev/null
