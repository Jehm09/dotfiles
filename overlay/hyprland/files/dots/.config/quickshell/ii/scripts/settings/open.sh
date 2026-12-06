#!/usr/bin/env bash
# Abre Settings (una sola ventana): la del shell por IPC y, si ya estaba abierta en otro workspace o
# monitor, la trae al workspace actual y le da el foco, como si se acabara de abrir.
# $1 = página (nombre del archivo sin .qml, p. ej. SoundConfig); vacío = la que tenga abierta o la primera.
# Si el shell no corre, abre settings.qml como proceso aparte.
page=${1:-}
title="illogical-impulse Settings"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! qs -c ii ipc call settings open "$page" >/dev/null 2>&1; then
    QS_SETTINGS_PAGE=$page exec qs -p "$here/../../settings.qml"
fi

# Ventana recién creada: Hyprland ya la pone en el workspace actual. Ya existente: se trae.
read -r addr ws < <(hyprctl clients -j | jq -r --arg t "$title" \
    '[.[] | select(.title == $t)][0] | "\(.address) \(.workspace.id)"')
[[ -z "$addr" || "$addr" == "null" ]] && exit 0
active=$(hyprctl activeworkspace -j | jq -r '.id')
if [[ "$ws" != "$active" ]]; then
    hyprctl dispatch "hl.dsp.window.move({ workspace = \"$active\", follow = false, window = \"address:$addr\" })" >/dev/null
fi
hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null
