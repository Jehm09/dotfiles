#!/usr/bin/env bash
# Abre la ventana de calendario, una sola instancia: si ya está abierta la enfoca y salta al día pedido.
# $1 = ruta de calendar.qml, $2 = día a mostrar (YYYY-MM-DD, opcional).
qml=$1
day=${2:-}
addr=$(hyprctl clients -j | jq -r '.[] | select(.title == "illogical-impulse Calendar") | .address' | head -n1)
if [[ -n $addr ]]; then
    [[ -n $day ]] && qs -p "$qml" ipc call calendarApp show "$day" >/dev/null 2>&1
    exec hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null
fi
QS_CALENDAR_DATE=$day exec qs -p "$qml"
