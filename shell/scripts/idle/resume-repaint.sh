#!/usr/bin/env bash
# Al volver de suspender (NVIDIA), Hyprland deja los monitores sin repintar hasta que se mueve el mouse:
# el bloqueo queda congelado en la imagen de antes de dormir. Mover el cursor por cada monitor fuerza el repintado.

nudge_cursor() {
    local original x y
    original=$(hyprctl cursorpos) || return
    hyprctl monitors -j | jq -r '.[] | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"' |
        while read -r x y; do
            hyprctl dispatch "hl.dsp.cursor.move({ x = $x, y = $y })" >/dev/null
            hyprctl dispatch "hl.dsp.cursor.move({ x = $((x + 1)), y = $y })" >/dev/null
        done
    x=${original%,*}
    y=${original#*, }
    hyprctl dispatch "hl.dsp.cursor.move({ x = $x, y = $y })" >/dev/null
}

# Hyprland restaura las salidas DRM unos instantes después del resume; se repite por si el primero llega antes.
for delay in 1 2 4; do
    sleep "$delay"
    nudge_cursor
done
